# Qwen-family Executor Delta Handoff v0.2.5

> **Superseded:** use [QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md). v0.2.6 incorporates the 2026-12-25 RustingStrata 1.8.9 target preflight/load/smoke-controller failure, clean unload/stop, v0.2.9 package, Qwen4 4K PLE-disk pilot profile and four-scene three-set benchmark plan.

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Branch: uploaderworkaround

## Executive state

This handoff supersedes v0.2.4. The scope has moved from proving that the Qwen3.6 RustingStrata server can start and stop to preparing a reliable Qwen-family serving path and the later capability/role benchmark programme.

**Do not mistake the prior API smoke status for a generation pass.** The server lifecycle passed, but the first three smoke requests produced no visible assistant response. v0.2.8 corrects the classifier and stages RustingStrata 1.8.9 side-by-side. These changes have been committed to the repository but have not yet been run through the new Windows CI workflow or installed on the user's laptop.

## Target-side evidence reconciliation

Archive:
`C:\LocalAI\Launcher\State\Qwen36RustingStrataServer.json.stopped-20261225_014732.json`

Run ID: `20261225_014645_897_2cd7e39c`

Model:
- `Qwen3.6-35B-A3B-UD-Q2_K_XL`
- SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

Runtime:
- RustingStrata 1.8.8 Vulkan
- Runtime SHA-256: `7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a`
- API: `http://127.0.0.1:8081`
- PID: 16720

Confirmed:
1. Server became health-ready.
2. `/v1/models` returned the expected Qwen3.6 API model ID.
3. The three API requests reached the chat-completions endpoint.
4. The user successfully stopped the server through the LocalAI option 5 path.
5. The explicit unload response was `status=ok`, `success=true`, `unloaded=true`, `waiting=0`.
6. PID/executable/model path/port/start-time ownership was rechecked before stopping PID 16720.
7. Final stop phase was `Completed`, with no stop failure.

**The three smoke responses were not successful generations:**
- every response used `finish_reason=length`;
- each had 48 completion tokens;
- every visible `message.content` was empty;
- each exposed only a partial `reasoning_content` field.

The old controller counted non-empty `reasoning_content` as success even if the answer had not finished. Its `SmokeStatus=Passed` was therefore a false positive for visible generation. It demonstrates that the API accepted the request, not that the model completed the task.

The second startup resource sample showed about 1.57 GB working set, 7.43 GB private bytes and 9.27 GB free physical RAM. The after-smoke snapshot recorded about 6.35 GB free physical RAM. These are not peak measurements; CPU temperature and dedicated VRAM telemetry were not captured.

## v0.2.8 code changes committed

### Corrected visible-output smoke gate

File: `AutomatedUploads/Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1`

- Added a reusable `Test-Qwen36SmokeResponse` classifier.
- Technical smoke request disables thinking, uses temperature 0 and a 96-token cap. This is only an exact-marker transport/completion probe.
- Pass requires an assistant message, exact visible `message.content = QWEN36_RUNTIME_OK`, and `finish_reason=stop`.
- A reasoning-only response, empty content, wrong visible text, truncated output, abnormal finish reason or request failure is a failure.
- Per-repetition records are saved incrementally, including visible output, finish reason, reasoning length and failure reason.
- The semantic Qwen3.6 baseline remains thinking-enabled. This smoke does not score semantic quality or model-role suitability.

### RustingStrata 1.8.9 side-by-side path

Official release: `v1.8.9`, published 2026-12-24.

Windows x64 asset:
- Size: 40,129,024 bytes
- SHA-256: `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`
- URL: https://github.com/RustingStudio/RustingStrata/releases/download/v1.8.9/rustingstrata-windows-x86_64.exe

Install path:
`Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe`

v1.8.8 is not overwritten. Both versions use separate qualification gate files and server-state files.

The runtime downloader accepts the isolated `-RustingStrata189Only` switch, exposed by Qwen module option 17. It verifies expected byte length and SHA-256 before extraction. The downloader changes no model weights, Qwen4 PLE, KoboldCpp, Open WebUI, global PATH, power plan or OMEN settings.

### Module menu options

- **17:** download and verify RustingStrata 1.8.9 only.
- **18:** exact runtime/model SHA-256 and RX 6600M Vulkan capability preflight; no model load.
- **19:** start Qwen3.6 on 1.8.9, check API model ID and run three exact visible-output smoke repetitions.
- **20:** explicit API unload, owner revalidation and stop of the exact owned 1.8.9 process.
- **21:** optional short technical CLI benchmark. It is not a quality test and is not a required success criterion.

The target user should not run option 19 unless option 18 passes. If the smoke fails after a healthy server start, use option 20 to unload and stop it before retrying. Preserve the state JSON and stdout/stderr logs.

### Registry changes

File: `AutomatedUploads/Config/InferenceRuntimes/Qwen35RuntimeRegistry.json`

- Added RustingStrata 1.8.9 as the preferred Qwen-family candidate, still `UnqualifiedOnTarget`.
- Preserved RustingStrata 1.8.8 and all existing fallback/experimental candidates.
- Qwen3.6 technical smoke metadata now requires normal stop and exact visible text.
- Qwen4 now lists RustingStrata 1.8.9 as a feasibility candidate with its external PLE disk-mode arguments. This is registry documentation only; no Qwen4 runnable lifecycle has been added to the module menu.
- PolyStrata v0.2.20-poly.16 stays separately staged and unqualified.

### Tests and package

- Added synthetic tests for exact visible marker success, reasoning-only/truncated response failure, wrong marker failure and request-error failure.
- Added checks for RustingStrata 1.8.9 release pin, side-by-side path and menu actions 17-21.
- Added transactional v0.2.8 installer and batch launcher.
- Added Windows packaging workflow `.github/workflows/package-qwen-inference-v0.2.8.yml`.
- The old v0.2.7 workflow is now a valid manual-only retirement stub.
- **Windows CI passed** in run 51707364108: https://github.com/ianbencher-hash/localai/actions/runs/51707364108
- Job `validate-and-package`: PowerShell parser/regression suite SUCCESS, exact package assembly SUCCESS, artifact upload SUCCESS.
- Artifact ID: 17816718960; name `LocalAI_Qwen35Inference_v0.2.8`; retention expires 2027-01-08.
- Extracted installer ZIP: 71,853 bytes; SHA-256 `fa57505160b3512ebf392d0ad3a75d58f4cdcdd5053a4b4791868f2b18c6be30`.
- The downloadable package contains all 13 expected payload files and was independently inspected after extraction from the Actions artifact.
- CI uses a hosted Windows runner and synthetic smoke responses. It does not load Qwen weights or qualify RustingStrata 1.8.9 on the target RX 6600M.

Important source commits on `uploaderworkaround`:
- visible smoke classifier: `513b1abd9aa99ccf871c4abaf101d7ce0b18a6ca`
- v1.8.9 module integration: `d508437671cee00ab21fb5706355a7d4d6940bde`
- runtime registry: `117b83f8db06861b6808d2d6c6861a2615f9d97b`
- isolated v1.8.9 downloader: `f02b53d3715332ec7c452749111df4ebbbb13a23`
- smoke regression suite: `69b3f13da24c4e77b40ab17e0a2c3f306350ca59`
- module manifest: `d2b7143cee5ad79ce1a39a486008d6dbd1f783bd`
- v0.2.8 installer and batch: `115840700098afe32e60d4fa4b4739e054ba7cae`, `03d92028f932fc57bf9b5e7f5f513354c80d6288`
- v0.2.8 packaging workflow and retirement of v0.2.7 push workflow: `831f63783b78b7dff6554b1702803a02f1649de0`, `3719f93ada2ecf55539d55d88145387599553435`
- Qwen coding scene: `5c1d605154770c81e4a32ca2e2122d508c0a9546`
- Qwen capability/preset plan: `1fb5d1e6131b78e13d9b819f7dccd2d64e75aa6e`

## Runtime and model strategy

- **RustingStrata:** preferred Qwen-family inference engine, pending target version qualification.
- **KoboldCpp:** retain as the established general-purpose runtime/launcher. Do not uninstall, reconfigure or replace it. It remains the normal interface for current models and pipelines.
- **llama.cpp:** independent comparison/fallback only if it adds practical value. Existing `llama-bench` measurements are not API-server lifecycle qualification.
- **PolyStrata:** remains experimental. Current Windows package family documentation does not establish support for the laptop's gfx1032.
- **Gemma 4 26B-A4B:** consider a RustingStrata test only after the Qwen path is stable. Existing role hypothesis is evidence adjudication/synthesis; no general or pipeline role is promoted without local evidence.

RustingStrata is an inference engine executable, not a separate GUI program. The LocalAI Qwen module provides its lifecycle and qualification controls. A front end can use its API once the exact runtime and model pass.

## Qwen4 PLE pilot

Exact staged pair:
- Swift first shard: `Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf`
- External PLE: `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file`
- PLE size: 21,760,487,616 bytes
- PLE SHA-256: `537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e`

Keep the PLE strictly read-only. No copy/move/rename/rewrite/hash recheck on each benchmark run.

RustingStrata 1.8.9's `--ple-rows disk` is the preferred feasibility direction because the PLE is larger than system RAM. First use a low context and Q8 KV, one slot and four threads. The exact Swift fine-tune + PLE pairing has not been verified. Qwen4 has no runnable module option yet; a separate lifecycle with exact path/hash/device checks, API smoke and unload/stop must be implemented before it is exposed.

## Benchmark objective and established methodology

The target is a capable configuration and pipeline, not speed competition. Correct and complete answers are worth long run times. Speed and token rate are operational observations only. Measure semantic task success, completeness, obligation coverage, source provenance, factuality, reasoning validity, schema/tool compliance, truncation, repeatability, long-context behaviour, recovery and whole-pipeline improvement.

The authoritative existing queue remains [EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md). Its approved three-scene Qwen entry battery is unchanged: chronology, synthesis and constrained writing, with the specified per-model thinking baselines.

The user reiterated the established multi-parameter design rule. Suitable campaigns must include the unchanged baseline plus a notable group of deliberately speculative compound presets. Change several related sampler/reasoning/context/output/runtime/offload settings together when testing a stated bundle hypothesis; compare bundles first and refine only repeatably promising candidates. One-factor testing helps diagnose promising bundles but does not replace the compound exploration. Unsupported or ignored fields must be labelled, not silently accepted.

Companion plan:
[QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.1.md](QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.1.md)

A new standalone scene `BM-CODE-001` tests a bounded Python implementation and edge cases. It is staged for later Qwen coding-role comparison and is not added to the existing first-wave queue. Additional later capability comparisons cover RPG continuity, tools/structured outputs, RAG/source research and long-context/output work.

Pipeline comparison comes after individual role qualification. Potential Qwen3.6/Qwen4 writing/reasoning role splits and existing Gemma/Phi/Nemotron/DeepSeek specialist stages should be tested as actual full pipelines against matched single-model tasks. No global model winner is presumed.

## What is still outstanding

1. Windows CI success for v0.2.8 parser, regression and ZIP packaging.
2. Download/install the v0.2.8 module on the user's machine.
3. Use option 17 to download RustingStrata 1.8.9, then 18/19/20 in order.
4. Confirm three actual visible API completions and a clean unload/stop.
5. Implement the separate Qwen4 RustingStrata PLE-disk lifecycle; no Qwen4 generation yet.
6. Only then begin the approved Qwen semantic entry battery and later speculative role/pipeline waves.

No RustingStrata 1.8.9 binary has been installed on the user's machine by this GitHub documentation/source update. No local machine action or model generation is claimed by this handoff.
