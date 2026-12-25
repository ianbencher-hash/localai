# Qwen-family Executor Delta Handoff v0.2.7

Date: 2026-12-25  
Repository: `ianbencher-hash/localai`  
Branch: `uploaderworkaround`  
Supersedes: `QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md`

## Read this handoff first

**Current state:** Qwen3.6-35B-A3B-UD-Q2_K_XL has passed the RustingStrata 1.8.9 Vulkan technical API smoke (three exact visible completions), explicit model unload and exact server-process stop. Its short CLI technical benchmark also completed. This establishes an exact target-side runtime path, not semantic task quality or a model-role qualification.

**Next semantic action:** run the four-scene, one-repetition baseline pilot for Qwen3.6, with context selected per scene by exact prompt/output fit. Review the four outputs before approving the full queue. Do not start the 48-job matrix directly.

Authoritative current campaign:  
`AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md`

Historical detail is retained in v0.2.6, the v0.1 context capture and the append-only runtime evidence file. This compact handoff supersedes their current-state and next-action statements where they are stale.

## 1. Target identity and constraints

**Model:** Qwen3.6-35B-A3B-UD-Q2_K_XL  
**Model path:** `C:\LocalAI\Models\GGUF\Qwen3.6-35B-A3B-UD-Q2_K_XL\Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`  
**Model SHA-256:** `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

**Runtime:** RustingStrata 1.8.9 Windows x64 / Vulkan  
**Executable:** `C:\LocalAI\Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe`  
**Runtime SHA-256:** `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`  
**API:** `http://127.0.0.1:8081`

Target: HP OMEN 16-n0033dx, Ryzen 7 5800H, 16 GB RAM, AMD RX 6600M 8 GB / gfx1032, Windows 11 Home, Windows PowerShell 5.1.

Keep all inference jobs serial. Preserve KoboldCpp and its Runtime Manager unchanged. Do not modify OMEN Gaming Hub, global PATH, drivers, unrelated services or global power plan. Do not write to, copy, move, rename or rewrite anything under `E:\RAG`; the Qwen4 PLE is read-only. Long benchmark batches use the recovery-safe temporary 80% Windows processor maximum-performance ceiling, restore exact prior AC/DC settings, use four CPU threads and BelowNormal priority. Track thermal cycling as well as peak temperature; do not substitute arbitrary long cooldowns for workload-aware pacing.

## 2. Exact RustingStrata 1.8.9 target evidence

### API smoke — PASS

**RunId:** `20261225_064253_897_debbbe0a`  
**Server PID:** 1224  
**Model/API identity:** matched expected Qwen3.6 ID.

Three consecutive requests each returned:
- exact visible assistant content: `QWEN36_RUNTIME_OK`;
- `finish_reason=stop`;
- no reasoning content required (thinking deliberately disabled for this transport/completion probe only).

All three repetitions passed. The request used `max_tokens=96`, temperature0 and reasoning_effort=off. This is an API/visible-completion transport smoke, not a semantic quality test. Later repetitions showed prompt caching (18 cached tokens); do not use the tiny smoke throughput as a general speed result.

### Unload and stop — PASS

The same server record reports:
- GET /health ready, waiting=0 before unload;
- POST /api/unload acknowledged `success=true`, `unloaded=true`;
- final health state `unloaded`;
- exact PID/executable/model path/port/process start time revalidated;
- PID1224 stopped; `StopPhase=Completed`, `UnloadStatus=Confirmed`;
- no stop failure.

The model was unloaded and the exact owned server process was stopped. This verifies the current fixed-model server lifecycle.

### CLI technical benchmark — PASS, not calibrated

**RunId:** `20261225_064539_363_be43aee3`  
**ExitCode:** 0; EvidenceStatus Complete  
**Elapsed external phase:** 116.83 seconds  
**Arguments:** `bench --model <Qwen3.6 GGUF> --gpu --backend vulkan --ctx 4096 --pp 512,2048 --tg 128 --reps 2 --threads 4`

| Prompt | Prefill | Decode |
|---|---:|---:|
| 512 tokens | 44.4 tok/s | 38.6 tok/s (31.5–45.8) |
| 2,048 tokens | 71.0 tok/s | 45.6 tok/s (43.4–47.8) |

Runtime defaults were used; calibration was not performed. This is a single short two-repetition CLI benchmark, not a calibrated performance result or semantic comparison.

Runtime diagnostics:
- context4096, KV f16, four CPU threads, default chunk4096 and MTP0;
- 2,057 MB weights/state, including reported 80 MB KV and 512 MB prefill allocation;
- 4,760 of 10,240 experts resident on GPU, reported as 4,667 MB;
- expert traffic 313.8 MB/token across 40 MoE layers;
- expert-cache hit rate91.0%, 14,704 misses, 2,201 swaps;
- worker stalls0; fast path off.

Resource samples during server load recorded working set from about1.14GB to1.63GB, with peak working set about7.0GB and private bytes about7.42GB in the second sample. Free physical memory in that sample was about9.29GB. The smoke's separate system snapshot showed about6.77GB free physical memory. After the CLI benchmark, the system snapshot showed about11.37GB free physical memory. These are recorded snapshots, not a complete peak RAM/VRAM profile. CPU temperature and dedicated GPU memory were not measured. Do not claim a thermal or dedicated-VRAM result.

The technical server and CLI evidence is append-only in:
`AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`

## 3. Browser chat observation

The browser chat page was **not automatically opened** by the LocalAI server-start or benchmark flow. The user navigated to `http://127.0.0.1:8081/` manually after the model had been unloaded / automatically unloaded following the run. The runtime may serve its built-in page while the server process remains alive even when no model is loaded; this distinction still needs a direct check. Do not describe the page as a separate desktop app or claim that it was automatically launched.

Current UX requirement for a future coherent patch: add an explicit, owner-aware **Open Chat Window** action that checks the exact server/port state and then opens the browser URL. Do not unexpectedly launch a browser as a side effect of every technical smoke or unattended benchmark. The UI action must state clearly when the server is alive but no model is loaded. The built-in page/API and the OpenAI-compatible API used by Open WebUI are separate surfaces.

## 4. Critical benchmark-design correction

The first 48-job approach exposed a high-cost failure mode: keeping one context size for every scene/preset can multiply a bad context choice into 48 failed tests. Do not repeat it.

For every new model without a usable baseline for the exact model/runtime/task envelope:

1. Run a small entry pilot first, using the model's own role-appropriate scenes.
2. For the Qwen comparison, pilot the four unchanged scenes `BM-CHRON-001`, `BM-SYNTH-001`, `BM-WRITE-001` and `BM-SEMANTIC-001`, one thinking-baseline generation each.
3. Select context **per scene**, not once globally. Measure the rendered prompt with the exact model tokenizer/chat template, include the unchanged scene output allowance and runtime reserve, and choose the smallest supported context tier that safely fits and is hardware-feasible.
4. Keep that scene's context and output cap fixed across its sampler-only presets. Different scenes may use different contexts. If context is set only at server startup, group by context and unload/reload at a safe stage boundary.
5. Do not silently shrink the output allowance. If the scene cannot fit, stop and report it before the long queue.
6. Review the pilot outputs before releasing the full queue. Approval is explicit and saved with RunIds/configuration.
7. Add a circuit breaker: context overflow, truncation, model-identity mismatch, required parameter not applied or repeatable runtime failure pauses the affected group before the same failure is repeated across more presets.

If exact tokenization is unavailable, mark the pilot fit estimate provisional and use a conservative margin. Do not release the long queue until the pilot confirms no context or output truncation and actual usage is consistent with the estimate.

A technical smoke at context4096 and the separate CLI benchmark using `--ctx 4096` do not prove that all semantic scenes fit at context4096.

### Pilot reuse

A pilot sample can be baseline repetition1 in the 48-job matrix only if model/runtime hashes, API identity, prompt/scene hashes, template, context, output cap, thinking settings, sampler payload and runner version match exactly. Otherwise retain it as pilot-only and generate the missing baseline repetition.

The full Qwen battery remains 48 semantic generations per model: four scenes × four profiles (baseline plus three compound presets) × three repetitions. Four reusable pilot outputs therefore leave 44 further generations after approval. Do not count an inexact match as Rep1.

### Same-patch rule

The implementation release must include the pilot runner, context planner, review/approval gate, pilot reuse, full long-queue runner, per-scene context grouping/reload, queue failure circuit breaker, append-only evidence and BAT user interface **together in one patch**. Include tests for the pilot and full queue in that same release. Do not release a pilot-only mini-version and bolt the long queue on later.

Authoritative source: `EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md`.

## 5. Qwen4 status

Swift Qwen4-35B-A3B-GSQ-RCO IQ3_XXS remains a separate, not-yet-qualified model/runtime track. Exact external PLE:
`E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file`
is read-only. First candidate remains RustingStrata1.8.9 with `--ple` and `--ple-rows disk`, initially at technical context4096, Q8 KV, four CPU threads and one slot. This technical starting context does not force semantic scenes to use 4096. Implement a separate model/PLE lifecycle, memory and paging gates, API identity/smoke, unload, exact-owner stop and recovery before semantic pilot.

## 6. Later benchmark programme

After model-specific pilots are reviewed and standalone qualification batches completed, keep three benchmark sets separate:
1. standalone model capabilities and presets;
2. multi-model pipelines, including handoff/provenance and full end-to-end quality;
3. controller/orchestrator selection, decomposition, stream observation, failure diagnosis, recovery and runtime adapters.

Do not promote model/preset winners from token rate alone. Assess quality, completeness, evidence fidelity, role fit and repeatability separately from runtime performance, latency and resources. Do not label a global model winner.

## 7. Relevant repository files and next actions

- **Current campaign authority:** `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md`
- **Current context snapshot:** `AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0700_v0.2.md`
- **Central reconciliation:** `AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md`
- Historical handoff: `AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md`
- Historical context capture: `AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md`
- Append-only target runtime evidence: `AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`
- Capability/runtime notes: `AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md`
- Runtime kit README: `AutomatedUploads/Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt`

Next:
1. Implement pilot + context-fit planner + review gate + 48-job runner as one patch.
2. Run Qwen3.6's four-scene baseline pilot and review it; do not start the 48-job long queue until approved.
3. Implement and target-qualify the separate Qwen4 GGUF/PLE lifecycle, then its four-scene pilot.
4. Only after pilot approval, execute remaining baseline/compound preset repetitions.
5. Build the three broader benchmark sets as separate versioned workstreams.
