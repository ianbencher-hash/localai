# Qwen-family Capability and Speculative Preset Plan v0.1

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Branch: uploaderworkaround

## Purpose and project objective

LocalAI is being built to provide a highly capable, reliable local assistant system for long-form RPG sessions, writing, research/RAG, structured reasoning, coding and multi-stage tasks. The objective is not to maximize tokens per second or make a small model appear useful in isolation.

The user accepts long generation and long pipeline execution when the resulting work is correct, complete and usable. A five-minute ordinary RPG turn or a multi-hour difficult synthesis job is acceptable. A fast, incomplete or confidently incorrect result is not.

The Qwen3.6 and Qwen4 35B-A3B candidates are therefore the primary broad-capability comparison. They may earn different roles. The project does not need a single global winner. Earlier 8B/9B models are not expected to provide the required general-assistant capability alone; retain them only when they demonstrate a narrow, useful specialist role inside a larger pipeline.

Gemma 4 26B-A4B remains a candidate for evidence adjudication/synthesis and possibly other roles only if it proves an advantage on the actual hardware and workload. Existing specialist candidates such as Phi, Nemotron and DeepSeek retain their evidence-based narrow dispositions from the authoritative execution campaign. Do not promote or retire a model merely by parameter count.

## Governing documents

- Exact current campaign decisions, existing role assignments and already-approved baseline presets remain in [EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md).
- This file is a Qwen-family supplement, not a replacement or competing campaign.
- Existing scene JSON is authoritative and remains unchanged unless a new, separately versioned scene is added.
- The compound preset methodology is reaffirmed in [PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md](../NextBenchmarkBatch/PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md).
- Pipeline tasks must continue to preserve the original prompt, atomic obligations, evidence provenance, unresolved claims, output contracts and final obligation coverage. See [PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt](PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt) and [PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt](PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt).

## Current runtime disposition

### Qwen3.6

- Target model: `Qwen3.6-35B-A3B-UD-Q2_K_XL`, model SHA-256 `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`.
- RustingStrata 1.8.8 Vulkan: target API startup reached `/health = ok`, `/v1/models` reported the expected model ID, and the user successfully unloaded it through `POST /api/unload` with `success=true`, `unloaded=true`, `waiting=0`, then stopped the exact owned PID.
- The associated 3-request smoke did **not** produce visible assistant output. Every repetition ended with `finish_reason=length`, 48 completion tokens, empty `message.content`, and partial `reasoning_content`. Earlier controller code incorrectly counted reasoning-only text as a pass. Therefore the prior `SmokeStatus=Passed` is invalid as a generation-success claim. The server lifecycle is proven; visible completion is not.
- v0.2.8 changes the smoke gate to require the exact visible marker, a normal `finish_reason=stop`, and three successful repetitions. Thinking is disabled only for this tiny technical transport/completion probe. Semantic benchmarks retain their thinking-enabled baseline.
- RustingStrata 1.8.9 is added side-by-side as a preferred candidate, not a replacement. The official Windows executable is pinned by size and SHA-256 in the runtime registry and downloader. It remains `UnqualifiedOnTarget` until the RX 6600M/gfx1032 preflight and actual visible smoke pass.

### Qwen4

- Exact model: `Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS`, first shard and external PLE are already staged.
- PLE path remains exactly `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file`, 21,760,487,616 bytes, SHA-256 `537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e`.
- Never move, copy, rename, rewrite, re-download or modify the PLE or any other file under `E:\RAG`.
- RustingStrata 1.8.9 is the preferred *first feasibility candidate* because its current Qwen4 support exposes `--ple` and `--ple-rows disk`. The disk-row option is necessary to investigate this 21.76 GB sidecar on a 16 GB system. This is a candidate, not a proven Swift GGUF/PLE match or target-side success.
- The first Qwen4 pilot must be conservative: one server, one request slot, four CPU threads, short context and Q8 KV, with explicit PLE disk mode. Do not begin with speculative performance settings.
- PolyStrata v0.2.20-poly.16 remains a separate experimental candidate. The current Windows RDNA2 package documentation names gfx1030/gfx1031, not the laptop's gfx1032. Do not install a newer package or claim hardware compatibility from the RDNA2 label alone.

### Runtime roles

- RustingStrata is the preferred Qwen-family inference engine candidate.
- KoboldCpp remains the familiar, proven general-purpose runtime/launcher and continues to serve its existing LocalAI models and workflows. Do not uninstall, replace, reconfigure or stop it as part of Qwen runtime installation.
- llama.cpp stays an independent comparison/fallback. Existing `llama-bench` runs are CLI measurements, not API-server qualification.
- RustingStrata is an inference engine executable, not a separate GUI application. LocalAI's Qwen module controls its lifecycle; its API can later be consumed by a supported front end. Do not create a duplicate interface just to make the engine look like a conventional desktop application.

## What must be measured

Tokens per second is an operational observation, not a quality score. A slower token stream does not itself improve the model's answer. Additional inference-time computation can improve task success when it is usefully spent on reasoning, tool calls, search/retrieval, alternative solutions, verification, critique, revision or independent review. Its value must be measured by task and role; more reasoning can also waste context or make an answer worse.

For each semantic run, separately record:

1. **Task success:** did the answer solve the stated task?
2. **Completeness:** were all requested questions, deliverables, constraints and caveats addressed?
3. **Factual/evidence quality:** are claims supported by the supplied sources or verified facts? Are uncertainty and contradictions preserved?
4. **Instruction compliance:** were prohibitions, requested style, format, scope and user-agency rules respected?
5. **Reasoning quality:** are conclusions sound, assumptions explicit, calculations/verifications correct, and failure conditions recognized?
6. **Output integrity:** visible assistant content, finish reason, truncation, schema/JSON validity, tool-call correctness and complete delivery.
7. **Role utility:** is the result actually useful for the proposed specialist role, and does another model improve or degrade it?
8. **Repeatability:** does it reproduce acceptable results across fresh requests rather than one lucky sample?

Record time-to-first-token, total time, generated tokens, prefill/decode rates, peak and sampled RAM/VRAM, CPU/GPU load, temperature, pagefile activity, disk activity and failure/recovery behaviour when observable. These describe feasibility, bottlenecks, thermal burden and unattended runtime; they do not make a lower-quality answer win.

For long work, measure whether the model and controller preserve the full task through continuation, checkpoints, recovery and synthesis. A multi-hour job that finishes with correct, complete work can pass. A quick answer that omits obligations fails.

## Quality waves

### Wave A: existing base entry battery

Run only after the exact model/runtime pair has passed the technical preflight and three exact visible API smoke repetitions.

Reuse the approved scenes and profiles from the execution specification unchanged:

- `BM-CHRON-001`: chronology and uncertainty.
- `BM-SYNTH-001`: evidence hierarchy and synthesis.
- `BM-WRITE-001`: constrained writing.

Use the specified Qwen3.6 and Swift Qwen4 baseline presets exactly. Keep each model/runtime identity distinct. Three fresh repetitions per scene is the existing entry battery, not a final model qualification.

### Wave B: capability differentiation

After Wave A, compare Qwen3.6 and Qwen4 on the roles where the entry results or credible external evaluations suggest different strengths. The aim is to discover complementary strengths, not crown one overall winner.

- **Writing:** use `BM-WRITE-001` and later add a longer-form scene/revision test if the entry test reveals a meaningful difference.
- **Reasoning / research synthesis:** use `BM-SYNTH-001`, `BM-SEMANTIC-001`, and source-bounded RAG tasks. Preserve citations and claim provenance.
- **Coding:** a new scene `BM-CODE-001` has been added to the standalone scene library. It tests implementation, edge cases, deterministic behaviour and test construction using a bounded Python task. Add it to Qwen's comparative queue only after validating the scene and a safe offline test procedure.
- **RPG continuity:** extend the existing dialogue/chronology/consistency scenes into a multi-turn continuity qualification. Preserve chronology, location, inventory, credits, payer, relationship states, character knowledge and player agency. Do not let the model author the player character's choices.
- **Tools and structured outputs:** test exact JSON schemas, function arguments, successful/failed tool calls and recovery. A response that only describes a tool call is not a successful tool execution.
- **Long context / output:** test progressively longer source packs and output obligations only after the short profile is reliable. Record effective context, output cap, thinking settings, truncation and continuation behaviour. Do not mistake a context limit increase for improved reasoning.

Three fresh repetitions remain the minimum for initial comparison. Increase repetitions for close or high-variance conditions and use human review for semantic scoring. Do not infer a role from one attractive sample.

### Wave C: compound speculative generation presets

Every suitable model/role campaign must include:
- the exact approved baseline;
- a **notable set of deliberately speculative compound presets** that vary several related parameters together;
- a refinement stage only for compound candidates that show repeatable promise.

This is an established project decision, not an optional alternative to one-factor testing. One-factor tests remain useful for diagnosing *why* a promising bundle works or fails, but a campaign consisting only of one-factor sweeps is incomplete.

The following are proposed hypotheses, not recommendations or known winners. Confirm every field is actually supported and applied by the selected API/runtime. Preserve the actual serialized request and mark unsupported/ignored fields. Use the same scene, model, runtime, context and task across the compared conditions.

| Preset ID | Model | Compound hypothesis | Parameters to vary together | Intended question |
|---|---|---|---|---|
| `Q36-SPEC-A-REASONING` | Qwen3.6 | Balanced deep reasoning | temp 0.7; top_p 0.95; top_k 40; min_p 0.02; presence 0.8; repetition 1.05; thinking on/high where supported; context 8192; output cap 4096 | Does a less exploratory sampler plus a larger reasoning/output budget improve hard multi-constraint tasks? |
| `Q36-SPEC-B-WRITING` | Qwen3.6 | Broader prose exploration | temp 1.05; top_p 0.97; top_k 40; min_p 0.03; presence 0.2; repetition 1.05; thinking on; context 8192; output cap 6144 | Does a more varied sampler improve voice and prose without losing facts or constraints? |
| `Q36-SPEC-C-FOCUSED` | Qwen3.6 | Focused synthesis/coding | temp 0.45; top_p 0.90; top_k 30; min_p 0; presence 0.2; repetition 1.02; thinking on; context 8192; output cap 4096 | Does a more focused sampler improve exactness and reduce omissions? |
| `Q4-SPEC-A-REASONING` | Qwen4 | Deeper multi-step reasoning | temp 0.7; top_p 0.95; top_k 40; min_p 0.02; presence 0; repetition 1.05; reasoning_effort high; context 8192; output cap 4096 | Does Qwen4 retain its efficiency advantage while improving difficult constraint satisfaction? |
| `Q4-SPEC-B-WRITING` | Qwen4 | Expansive writing | temp 1.05; top_p 0.97; top_k 40; min_p 0.03; presence 0; repetition 1.05; reasoning_effort high; context 8192; output cap 6144 | Does a more exploratory setting improve long prose and voice without inventing facts? |
| `Q4-SPEC-C-FOCUSED` | Qwen4 | Focused planning/coding | temp 0.45; top_p 0.90; top_k 30; min_p 0; presence 0; repetition 1.02; reasoning_effort high; context 8192; output cap 4096 | Does a more constrained sampler improve exact code, schemas and plans? |

These bundles deliberately change multiple sampler and inference-budget variables at once. They should be run as bundles first, not silently decomposed before the comparison. If a bundle repeatedly wins on its target role, use one-factor follow-ups or a small fractional design to identify which changes matter. If it loses, preserve the failure and do not run a large refinement tree.

### Wave D: compound speculative runtime/offload presets

Runtime flags and generation parameters are separate experimental dimensions. Do not mix an unqualified engine configuration with semantic comparisons and then attribute a result to the model.

RustingStrata candidate bundles, after the v1.8.9 Qwen3.6 API smoke and baseline are reliable:

- `RS-VK-BASE`: current qualified baseline; four CPU threads, context 4096, Vulkan and current model/runtime defaults. Record effective KV, chunk, MTP and expert placement from the runtime.
- `RS-VK-SPEC-A-CTX`: context 8192, Q8 KV, `--chunk dynamic`, four threads and a documented explicit VRAM margin. Hypothesis: sharing prefill-buffer/VRAM allocation with expert slots permits a longer context without destabilizing memory.
- `RS-VK-SPEC-B-CHUNK`: context 8192, Q8 KV, fixed `--chunk 2048`, four threads and the same VRAM margin. Compare with SPEC-A as a compound profile; record prefill/decode, peak memory and output quality.
- `RS-VK-SPEC-C-MTP`: matched context/KV/chunk with MTP disabled versus the runtime's supported MTP setting. MTP can change the sampled path or be ineffective when CPU experts dominate; validate model support and exact applied state before interpreting.
- `RS-VK-SPEC-D-EXPERT-POOL`: test a more generous versus more conservative expert/VRAM budget, in combination with chunk size where appropriate. Record resident experts, swaps, cache hit rate, stalls and system memory. Do not maximize cache blindly if it causes Windows memory pressure.

For Qwen4, `--ple-rows disk` is the initial feasibility choice because the external PLE is larger than installed system RAM. Do not test an impossible full-RAM PLE profile. Only after the first working Qwen4 baseline should its context/KV/chunk/MTP bundles be attempted.

llama.cpp Reddit-derived flags are retained as a hypothesis library, not a copy/paste recipe. Before using any flag, probe the exact installed `llama-server.exe --help` and record whether the flag exists in that build. Candidate families include `--fit`, `-fitt/--fit-target`, `-fitc/--fit-ctx`, `--moe-cache-fit`, `--moe-cache-mib`, `--load-mode mmap`, `--lazy-mode on`, Q8 KV and maximum layer-offload requests. The `--moe-cache-cpu-share 0.95` in one Reddit bundle is documented for a CUDA/pinned-host path and is not accepted as an AMD Vulkan recipe. Do not use `--mlock` or `--no-mmap` as defaults on this 16 GB Windows system. Never use `--tail-skip` in a quality baseline: it deliberately omits routed expert computations.

PolyStrata community flags such as `--expert-swaps`, `--ram-experts-mib`, `--prompt-batch`, `--stage-mib`, `--stage-ahead` and `--vram-reserve-mib` remain reference hypotheses. A commenter's six-thread setting conflicts with the project's four-thread cap; their RAM budget and NVIDIA-specific `--no-graphs` option are not transferred to this laptop. PolyStrata's current Windows gfx target list does not include gfx1032, so no PolyStrata tuning campaign starts until a target-supported build exists.

## Pipeline comparison after standalone role qualification

Only test a multi-model route after its individual stages have passed the role task they are assigned. Compare:
- each promising single-model result;
- a matched pipeline using the proposed role division;
- an alternative order/role swap where evidence suggests complementarity.

Possible hypotheses include Qwen4 for writing and Qwen3.6 for reasoning/review, or the reverse if local evidence supports it. Add Gemma only for the role it earns. Retain narrow specialist roles for older models where their measured contribution justifies the added handoff and runtime-switch overhead.

Every pipeline run must preserve the original prompt and obligation ledger. Each stage receives only documented inputs and provenance. The pipeline must explicitly validate schema, facts, calculations, task obligations and final output completeness. Measure the result of the *whole pipeline*, not just the number of requests or the quality of an intermediate draft. Include pipeline failure recovery and successful fallback behaviour.

## Execution gate and immediate next steps

1. Install the Qwen module v0.2.8 package and run its static regression checks.
2. Download RustingStrata 1.8.9 with the isolated, size/SHA-verified downloader. v1.8.8 remains untouched.
3. Run option 18 preflight, option 19 exact visible smoke, then option 20 unload/stop. Do not proceed to semantic queues unless all three smoke completions visibly return the exact marker with `finish_reason=stop`.
4. Run the first actual Qwen3.6 API workload and preserve a complete request/response record. The short exact-marker smoke is not a semantic test.
5. Implement the Qwen4 RustingStrata 1.8.9 PLE-disk pilot as a separate lifecycle state on its own guarded model identity. Do not expose a runnable menu option until that path and the matching external PLE have their own read-only checks and stop/recovery gates.
6. Once both Qwen candidates work, execute the approved base battery, then capability differentiation and the compound speculative sets in this supplement.
7. Only then revisit Gemma and multi-model pipeline pairings.

No broad benchmark queue should be launched to work around a technical lifecycle defect. Long-duration, unattended batches are appropriate after the exact request path, completion detection, checkpoint/recovery and shutdown contracts are reliable.
