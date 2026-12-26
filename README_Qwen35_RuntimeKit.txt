LOCALAI QWEN INFERENCE RUNTIME KIT v0.2.9
======================================

API UNLOAD AND SERVER STOP FIX v0.2.7
------------------------------------
This release fixes the v0.2.6 shutdown sequence. RustingStrata v1.8.8 confirms an
explicit model unload in the response from POST /api/unload:
  status=ok, success=true, unloaded=true

After an explicit unload, /health reports that no model is loaded (HTTP 503). The
separate health response field unloaded=true belongs to the --auto-unload state.
The previous controller incorrectly waited for that auto-unload health state after
an explicit unload. It could therefore report a failed stop after the model had already
been freed, leaving the server process running.

v0.2.7 now:
- checks /health and requires waiting=0 before asking for unload;
- sends POST /api/unload and validates status=ok, success=true and unloaded=true;
- records the unload acknowledgement and each stop phase in the server-state JSON;
- revalidates the exact PID, executable, command line/model path, port and process
  start time before stopping the owned server process;
- preserves the state file with the exact failed phase and error if any step fails;
- reports an absent PID as "exit cause unknown", not automatically as a crash;
- identifies the PID/executable occupying port 8081 when Windows exposes that owner.
  An unknown or unrelated listener is never stopped.

RustingStrata v1.8.8 exposes model unload but no separate HTTP server-shutdown route.
Once the unload endpoint has returned its positive acknowledgement, active requests
have drained and model memory has been released. The controller then stops only the
exact process it previously started and revalidates. This is a targeted process stop,
not a broad process-name kill. The runtime's Windows Ctrl+C path is not used because it
does not drain active requests.

The older v0.2.5 state-schema recovery fix is retained. The v0.2.7 state normalizer
adds stop-phase/error fields while preserving existing values in older saved records.

RECOVERY OF THE CURRENT ATTEMPT
-------------------------------
After installing v0.2.7 and restarting the LocalAI launcher, select Qwen module option 5
first. It prints and persists its current phase. A healthy API must complete the explicit
unload acknowledgement before the owned server process is stopped. If the failed-load API
is not healthy and no API smoke test passed, recovery stops only the exact process whose
ownership checks match. It preserves an evidence record either way.

Do not choose option 4 again until option 5 reports that the server is stopped or that the
recorded process had already exited. If ownership validation refuses to stop, leave the
PID untouched. Do not use Ctrl+C or kill the process manually; preserve the current state,
server stdout/stderr logs and the exact option 5 error for diagnosis.

This update does not alter model/runtime hashes, Vulkan/device gates, inference settings,
model weights, or another inference engine. CI covers state normalization, the API unload
contract using a synthetic API response, refusal while requests are queued, rejection of
a negative unload acknowledgement, owner-aware port diagnostics, parser checks and
package assembly. It does not load Qwen weights or prove live API/model operation on the
target laptop.


SCOPE
-----
This update keeps Qwen3.6 as the first runtime track and adds a separately built experimental RustingStrata candidate for the RDNA2 Vulkan path. Stable RustingStrata v1.8.8 remains intact as a baseline. The experimental candidate, stable release, and llama.cpp candidates are separate executables with separate qualification records. Only one model server may use port 8081 at a time.

Swift Qwen4 / PolyStrata remains a separate staged track and is not exposed by this module menu. Runtime compatibility is a technical gate; it does not qualify a model for any semantic role.

INSTALL THE MODULE
------------------
1. Extract the complete LocalAI_Qwen35Inference_v0.2.7.zip package.
2. Run Install_Qwen35Inference_v0.2.7.bat from the extracted package root.
3. Confirm the displayed workspace is C:\LocalAI and type INSTALL when prompted.
4. The installer backs up files it replaces, verifies copied SHA-256 values, then runs the Windows PowerShell parser and static regression tests. It rolls back changed files if installation or those tests fail.
5. Restart Start_LocalAI.bat. Open Qwen 35B Inference and Runtime Benchmarks.

The installer does NOT download model weights, compile RustingStrata, download runtime binaries, edit Config\Launcher.json, move/copy/rename/hash-scan files under E:\RAG, start inference, change power plans, modify OMEN Gaming Hub, or stop/switch KoboldCpp.

FIRST MODEL
-----------
Model: Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf
Pinned model SHA-256: 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7

STABLE RUSTINGSTRATA BASELINE
-----------------------------
Runtime: RustingStrata v1.8.8 Windows x64
Pinned executable SHA-256: 7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a
Path: Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe

Menu options 2, 3, 4, 5 and 6 download, qualify, start, stop and benchmark this released baseline. It does not contain the new opt-in RDNA2 GEMMI code discussed for the source build. Do not set STRATA_VK_GEMMI_SINGLE for the stable release.

EXPERIMENTAL RUSTINGSTRATA SOURCE BUILD
---------------------------------------
Pinned repository: https://github.com/RustingStudio/RustingStrata
Pinned commit: 1b0149cd6fa264df2d0ae3a5901c792becca262a
Expected source tree path:
Downloads\Qwen35InferenceRuntimes\RustingStrata-main-1b0149cd-source
Separate executable:
Applications\Other\RustingStrata\Experimental\main-1b0149cd\rustingstrata.exe
Build manifest:
Applications\Other\RustingStrata\Experimental\main-1b0149cd\localai-build-manifest.json

This pinned source contains the opt-in STRATA_VK_GEMMI_SINGLE=1 single-buffered Vulkan GEMMI DP path. It is a candidate for the RX 6600M RDNA2 family, not proof that this exact gfx1032 laptop GPU/driver is supported or will be fast.

Menu option 10 builds this candidate only after explicit BUILD approval. It fetches the pinned source and Cargo dependencies, then runs cargo build --release --locked with four Cargo jobs and best-effort below-normal process priority. It can use a non-trivial amount of network data and disk space; exact dependency download size is not known in advance. No download/build happens during installation or module startup.

Prerequisites must already be installed:
- Git for Windows.
- Rust 1.95 or later (rustc and cargo).
- Visual Studio 2022 C++ Build Tools with x64/x86 C++ tools and VsDevCmd.bat.

The builder checks these prerequisites, available memory/disk and competing inference processes. It does not install Rust, Visual Studio, C++ Build Tools, Windows SDKs, or edit global PATH. If a prerequisite is missing, it stops and leaves the system unchanged. It does not modify the stable v1.8.8 directory.

The executable hash, exact source commit, tool versions and build settings are written to the build manifest. The STRATA_VK_GEMMI_SINGLE=1 flag is applied only to the experimental runtime's preflight/server child process. The previous PowerShell process environment is restored immediately after child-process creation. The flag is never set globally and is never applied to v1.8.8.

Menu option 11 qualifies the experimental build. It rechecks the Qwen GGUF SHA-256, exact executable hash, build-manifest/source-commit identity, selected Vulkan device and device-coherent-memory diagnostic. A pass still requires the actual RX 6600M device line and device-coherent memory yes. Do not bypass this gate. A failed or incomplete gate means no server start.

Menu options 12 and 13 start and stop the experimental server with the same API health, model identity, three smoke repetitions, exact PID/executable/command-line/model/port/start-time ownership checks, unload route and failed-load recovery as the stable candidate. Both stable and experimental runtimes use 127.0.0.1:8081; the module refuses to start a second server while that port is occupied. Each candidate has its own gate and server state files.

Menu option 16 runs the short experimental technical speed benchmark only after that candidate's gate has passed and the server is stopped. It is technical runtime evidence, not a semantic quality test.

LLAMA.CPP COMPARISONS
---------------------
- Menu option 7 downloads only the pinned b13515 historical baseline. Option 8 runs its benchmark.
- Menu option 14 downloads only llama.cpp b13689 Windows Vulkan x64. Package size: 31,168,276 bytes. Package SHA-256: 3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5.
- Menu option 15 benchmarks the b13689 candidate.

b13689 was the latest b-series pre-release checked on 2026-12-24. Its release change was not a Qwen- or AMD-specific performance improvement. This is an optional comparison candidate, not a presumed upgrade. The module does not automatically replace b13515 or select a winner.


PROGRESS AND MEMORY DIAGNOSTICS
-------------------------------
The Qwen3.6 model hash worker uses asynchronous sequential reads with a fixed 1 MiB
buffer. It displays a real percentage and processed/total byte count, plus read rate,
elapsed time and an ETA only after a usable rate has been measured. A changing activity
indicator remains visible while a storage read is pending.

Before hashing, the preflight records Windows PowerShell process bitness, OS bitness,
free physical memory, OS-reported free virtual memory, PowerShell process memory, and
pagefile usage where Windows exposes those counters. A 32-bit PowerShell process on
64-bit Windows is rejected before the large model hash starts.

The hash remains a full SHA-256 integrity check; this update does not skip, sample, or
weaken it. The hash runs in an isolated worker so a worker-level allocation failure does not
have to terminate the LocalAI controller. The model is streamed through a fixed-size buffer and is not loaded in full
into system RAM. A per-attempt diagnostic record is written under:
Logs\Benchmarks\InferenceRuntimes\YYYY-MM-DD\

The RustingStrata Vulkan/model check also displays a phase-labelled heartbeat and
elapsed time while the external process is running. This is an indeterminate wait:
the module does not invent a percentage for a child process that exposes no reliable
completion count. It records the final stdout/stderr and exit code when the process ends.

These UI changes do not alter the model/runtime hash pins, RX 6600M device gate,
device-coherent-memory requirement, process ownership policy, or no-weight-upload scope.


ISOLATED HASH WORKER AND SCOPED RECOVERY
----------------------------------------
The large Qwen3.6 model SHA-256 scan runs in a separate hidden 64-bit Windows PowerShell
worker process. The LocalAI module remains the controller and supervises that exact worker.
The worker reports progress through a small atomic JSON status file; the controller displays
the real byte/percentage progress and a heartbeat while waiting.

The worker records its own before/after memory snapshot, process bitness, process memory,
pagefile data where available, hash result, and failure details. The controller independently
records its before/after memory snapshot, worker PID, exit code, worker result path, and
supervisor record. These records are saved under:
Logs\Benchmarks\InferenceRuntimes\YYYY-MM-DD\

When the hash worker exits, its process-local managed heap, native allocations, streams,
hash object and handles are released by Windows. A worker failure is reported to the
controller; it does not close the LocalAI launcher or stop a healthy/unrelated inference
server. The Vulkan check runs only after the model hash passes and remains a separate
phase with its own process and diagnostics.

The module does not purge the Windows file cache or standby list. These are OS-managed,
normally reclaimable caches. Recovery is scoped to the failing worker and its owned
resources; no global cache purge or broad process-name termination is used.

TARGET HARDWARE AND MEMORY LIMITS
---------------------------------
Target: HP OMEN 16-n0033dx, Ryzen 7 5800H, 16 GB system RAM and mobile AMD Radeon RX 6600M 8 GB (gfx1032). A desktop RX 6600 result is not proof for the laptop GPU.

The Qwen3.6 GGUF is approximately 12 GB. The machine has only 16 GB system RAM and an 8 GB GPU. A no-weight-upload preflight pass does not guarantee the full model can load without memory pressure. Close other model servers and memory-heavy work before starting either RustingStrata server. Do not run indexing/build tasks concurrently with model load. Monitor free RAM and paging. The current lifecycle records host/process memory samples but does not read CPU temperature or dedicated VRAM telemetry.

The preflight checks Vulkan backend/model requirements and parses the selected device and device-coherent-memory evidence. Backend requirements include Vulkan 1.3 and the configured subgroup/compute features; the diagnostic does not separately print the API/subgroup measurements in the existing check output. A successful smoke test confirms API response only, not answer quality or model-role suitability.

QWEN4 / RUSTINGSTRATA FEASIBILITY TRACK (SEPARATE)
-------------------------------------------------
Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS is not exposed by the Qwen3.6 module menu.
The first GGUF shard and its external PLE are an exact paired model input. The PLE dependency remains at:
E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file
Expected PLE size: 21,760,487,616 bytes
Expected PLE SHA-256: 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e

The PLE must not be moved, copied, renamed, rewritten or replaced. The preferred first feasibility candidate is RustingStrata 1.8.9 using `--ple` and `--ple-rows disk`, at context4096, Q8 KV, four CPU threads and one request slot. This technical pilot must verify both GGUF shards, exact PLE identity, API model ID, visible response smoke, unload and stop before Qwen4 semantic work.

The LocalAI Qwen3.6 menu does not yet expose a Qwen4 start option. A separate Qwen4 lifecycle/state adapter with exact file checks, memory gates, API smoke, unload/stop and recovery is still required before the model can be loaded through an automated Qwen4 menu. PolyStrata v0.2.20-poly.16 remains a separate comparison candidate; do not infer Windows gfx1032 compatibility from an RDNA2 label.

EVIDENCE AND STATE
------------------
Runtime check, server stdout/stderr, API smoke and benchmark JSON/TXT files:
Logs\Benchmarks\InferenceRuntimes\YYYY-MM-DD\

Stable lifecycle:
Launcher\State\Qwen36RustingStrataGate.json
Launcher\State\Qwen36RustingStrataServer.json

Experimental lifecycle:
Launcher\State\Qwen36RustingStrataExperimentalGate.json
Launcher\State\Qwen36RustingStrataExperimentalServer.json

Build evidence:
Logs\Builds\
Applications\Other\RustingStrata\Experimental\main-1b0149cd\localai-build-manifest.json

Installer backups:
Backups\Qwen35Inference_v0.2.6\
Static installer reports:
Logs\Installers\

Static tests do not prove runtime compatibility. No local model load, inference, unload, speed result or semantic score is claimed until it has actually been run and recorded on the target laptop.


v0.2.7 POST-PROCESS DIAGNOSTICS
-------------------------------
The RustingStrata executable SHA-256 phase records executable size, start/end timestamps,
elapsed time and measured average throughput. This separates executable hashing from
the external RustingStrata check duration.

Raw external-process stdout/stderr files are retained if controller evidence finalization
fails. The failure record identifies the failed qualification phase and includes PowerShell exception details and stack trace.
An external process exit code of 0 alone does not qualify the GPU; device identity and
device-coherent-memory evidence must still be parsed and recorded.

Each new option 3 attempt invalidates any older Passed gate before starting. The preflight
record stores child PID, exit code, evidence status and retained output paths. Failed
phases persist PreflightFailed state and PowerShell diagnostics.

CI includes a harmless cmd.exe child-process test of launch, stdout capture and evidence
writing. It performs no model load or Vulkan initialization.


SECOND TARGET-SIDE BENCHMARK AND SERVER-STOP OBSERVATION (2026-12-25)
=====================================================================

Second option 6 run:
  Run ID: 20261225_004126_376_b89b261c
  Evidence JSON:
  C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_004126_376_b89b261c.json
  stdout:
  C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_004126_376_b89b261c.stdout.log
  stderr:
  C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_004126_376_b89b261c.stderr.log
  Process ID: 9000
  Exit code: 0
  EvidenceStatus: Complete
  External phase: 115.8049336 seconds (00:01:55)
  Post-run fixed cooldown: 60 seconds

Same model/runtime identities and workload as the 2026-12-24 run:
  Qwen3.6-35B-A3B-UD-Q2_K_XL; model SHA-256:
  96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7
  RustingStrata v1.8.8 / Vulkan; runtime SHA-256:
  7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a
  --ctx 4096 --pp 512,2048 --tg 128 --reps 2 --threads 4
  AMD Radeon RX 6600M; device-coherent memory yes

Second-run results:
  Prompt 512:  prefill 44.3 tok/s; decode 42.3 tok/s (38.3-46.4)
  Prompt 2048: prefill 71.0 tok/s; decode 46.4 tok/s (44.3-48.4)
  Experts resident on GPU: 4,760/10,240 (4,667 MB)
  Weights/state: 2,057 MB
  Expert hit rate: 92.8%; misses 11,846; swaps 1,721
  Worker stalls: 0; worker busy: 8,600.9 microseconds/token
  Runtime defaults used; calibration not performed.

First/second comparison:
  Total phase: 111.825 s -> 115.805 s
  512 prefill: 44.3 -> 44.3 tok/s
  512 decode: 38.2 -> 42.3 tok/s
  2048 prefill: 70.9 -> 71.0 tok/s
  2048 decode: 46.3 -> 46.4 tok/s
  Expert hit rate: 91.8% -> 92.8%
  Expert misses: 13,387 -> 11,846
  Cache swaps: 3,081 -> 1,721

Interpretation:
- This independently reconfirms that the CLI technical benchmark works on the target
  RX 6600M/Vulkan path. Prefill and the 2048-token decode are effectively unchanged.
- The shorter-prompt decode result is higher on this repeat, but the second range
  (38.3-46.4) touches run one's range (38.1-38.3) only at the 38.3 tok/s boundary.
  Two runs do not establish a stable improvement.
- Cache hit/miss/swap counts changed, but the cause is not established.
- The 115.8-second total includes setup and repetitions; it is not a pure startup time.
- Neither run scores semantic quality or establishes API-server lifecycle reliability.

Post-run system snapshot:
  Total physical memory: 16,477,032,448 bytes
  Free physical memory: 11,277,369,344 bytes
  Total virtual memory: 27,751,321,600 bytes
  Free virtual memory: 20,228,128,768 bytes
  Pagefile current use: 31,457,280 bytes; peak: 54,525,952 bytes
  PowerShell working set: 146,796,544 bytes
  PowerShell private bytes: 125,165,568 bytes
  CPU temperature: not measured
  Dedicated GPU memory telemetry: not measured

RustingStrata reported 2,057 MB weights/state plus 4,667 MB experts resident on
GPU. The host snapshot is after the process completed, not a peak measurement; it
does not provide per-process CPU utilisation. User observation: the run appeared to
require little system resource. Treat this as an observation, not peak telemetry.


SERVER PORT COLLISION AND MANUAL INTERRUPTION (2026-12-25)
-----------------------------------------------------------
The user selected option 6 while port 8081 was still occupied by the running Qwen3.6
RustingStrata server. The benchmark's preflight detected a listener and refused to
launch a second process. This single-server guard worked as intended. The exact
message was: "Port 8081 is occupied. Stop Qwen3.6 first."

The user reports option 5 would not complete, so they switched to the RustingStrata
console and pressed Ctrl+C. On returning to LocalAI, the saved server state was reported
as exited/crashed. The exact option 5 error and saved exit record were not supplied;
the failed stop gate cannot be identified from the available evidence. Do not infer an
internal RustingStrata crash from the missing PID alone: manual Ctrl+C also makes the
recorded process disappear.

The second option 6 attempt then passed:
  Run ID: 20261225_004126_376_b89b261c
  Exit code: 0; EvidenceStatus Complete; duration 115.805 seconds.

The v0.2.6 healthy-server option 5 path was found to wait for the wrong
post-unload health state. v0.2.7 instead consumes the explicit /api/unload response.
The /health endpoint reports 503/no model after explicit unload; unloaded=true is used
for the separate --auto-unload state. The updated stop flow records each phase, saves
the exact error phase on failure and does not remove the current state until the stop
has completed.

The failed-load recovery branch can also force-stop only the exact owned process after
rechecking ownership. If the process has already exited, v0.2.7 archives the record as
ExitedUnknownCause because a missing PID does not establish why it exited.

These v0.2.7 changes are covered by synthetic CI tests but still require
target-side verification. The port diagnostic identifies a listener's PID/executable
where Windows exposes it; it never terminates an unknown listener. A missing server PID
is reported neutrally as "exit cause unknown".

The user described the unload/stop experience as slightly wobbly. The exact option 5
error was not supplied, so no single failed health/ownership/unload condition is claimed.


QWEN MODULE v0.2.8: VISIBLE SMOKE FIX AND RUSTINGSTRATA 1.8.9
============================================================

The matching 2026-12-25 target-side evidence established two different results:

- The RustingStrata v1.8.8 server lifecycle worked: /health returned ok, /v1/models
  reported the expected Qwen3.6 ID, explicit POST /api/unload returned
  success=true, unloaded=true and waiting=0, and the controller stopped the exact
  revalidated server PID.
- The old API smoke was incorrectly marked Passed. All three calls reached the API,
  but each stopped at the 48-token limit, returned an empty visible message.content,
  and supplied only partial reasoning_content. That is not successful generation.

The old smoke implementation accepted non-empty reasoning_content even when
finish_reason=length. v0.2.8 fixes this defect. A technical smoke now passes only
when all three requests:
- finish normally with finish_reason=stop;
- return the exact expected visible assistant text QWEN36_RUNTIME_OK;
- do not rely on hidden reasoning_content as a substitute for visible output.

The technical marker check disables thinking and uses a 96-token cap only to test
the API request/visible completion path. It does NOT change the semantic Qwen3.6
baseline, which remains thinking-enabled. Each smoke repetition is saved as evidence,
including visible output, finish reason, reasoning length and failure reason.

RUSTINGSTRATA 1.8.9 IS SIDE-BY-SIDE
-----------------------------------
The isolated downloader adds RustingStrata v1.8.9 at:
  Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe

Pinned Windows x64 asset:
  Size: 40,129,024 bytes
  SHA-256: a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6

It does not replace or modify v1.8.8. Both executables have separate qualification
and server-state records. The new option sequence is:
  17. Download and verify RustingStrata 1.8.9 only.
  18. Qualify v1.8.9 against the RX 6600M/Vulkan device without loading model weights.
  19. Start Qwen3.6 on v1.8.9 and run three exact visible API smoke repetitions.
  20. Confirm API unload, revalidate ownership and stop the exact owned server PID.
  21. Run the short technical CLI benchmark, if needed.

Do not run option 19 unless option 18 passes. If the smoke fails after a healthy
server start, use option 20 to unload and stop that exact process before attempting
another start. Preserve all JSON, stdout and stderr evidence.

THE RUNTIME IS AN ENGINE WITH A BROWSER UI
-------------------------------------------
RustingStrata is a command-line inference engine/server, not a separate Windows
desktop application. Its `serve` mode also hosts a browser-based chat page by
default; `--no-webui` disables that page. The current LocalAI Qwen start command
does not pass `--no-webui`, so after Qwen3.6 passes its corrected visible-output
smoke test, check:
  http://127.0.0.1:8081/

This built-in page is served by RustingStrata itself. The LocalAI Qwen module still
owns lifecycle/qualification. The same server's OpenAI-compatible API can also be
used by Open WebUI or a future multi-model controller. The browser page is not
proof that model identity or generation is qualified; use the API smoke and saved
state records for that.

KoboldCpp remains the general-purpose launcher/runtime for the established models
and workflows. Do not uninstall or replace it. Do not change its Runtime Manager
during this Qwen qualification. RustingStrata is being evaluated as the preferred
Qwen-family engine, not as a universal replacement for KoboldCpp.

QWEN4 AND GEMMA STATUS
----------------------
RustingStrata 1.8.9 is now the preferred first feasibility candidate for the staged
Swift Qwen4 model because it supports Qwen4 and has --ple-rows disk for the external
PLE table. The Qwen4 first-shard + PLE pairing is not yet qualified on this Windows
RX 6600M. The PLE remains read-only at the exact E:\RAG path in the runtime registry.
No Qwen4 start menu action is exposed until its own model/PLE checks, API smoke,
unload and recovery path have been implemented and validated.

Gemma 4 26B-A4B is a later optional role test, particularly for evidence synthesis
and adjudication. It is not promoted to a production role merely because the new
runtime lists Gemma support. Exact local GGUF compatibility and output quality must
be tested first.

BENCHMARK OBJECTIVE AND SPECULATIVE PRESETS
-------------------------------------------
LocalAI is not a tokens-per-second competition. The user's objective is correct,
complete and reliable task completion, including long RPG turns, research/RAG,
writing, coding and long multi-stage pipelines. Slow output is acceptable when the
work is good. Token rate and time are operational measurements, not the quality
score. More inference-time computation, verification and independent review may
help; a slower token stream by itself does not.

The existing EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2 remains authoritative for its
already-defined waves and baseline presets. The Qwen-family supplement
QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md adds role comparisons
and compound exploratory presets. Every suitable campaign must include both the
approved baseline and a notable group of deliberately speculative multi-parameter
presets. Test those bundles together first; refine promising bundles afterwards.
Do not silently replace this with one-factor-only testing, and do not promote any
speculative preset until repeated task-quality evidence supports it.

The standalone scene library now includes BM-CODE-001 as a future coding-role test.
It is not yet assigned to the Qwen runtime queue. Qwen3.6 and Qwen4 should first
complete their own technical gates and approved base entry battery. Pipeline tests
come after the individual model roles are demonstrated.

WINDOWS CI AND PACKAGE (2026-12-25)
--------------------------------------
The v0.2.8 Windows workflow passed:
  Workflow run: 51707364108
  Run URL: https://github.com/ianbencher-hash/localai/actions/runs/51707364108
  Artifact ID: 17816718960
  Artifact name: LocalAI_Qwen35Inference_v0.2.8
  Extracted installer ZIP: 71,853 bytes
  Installer ZIP SHA-256: fa57505160b3512ebf392d0ad3a75d58f4cdcdd5053a4b4791868f2b18c6be30
  Artifact retention expiry: 2027-01-08

The GitHub Actions run passed the Windows PowerShell parser/regression step,
exact payload assembly, and artifact upload. The synthetic smoke tests verify that
exact visible text passes while reasoning-only, truncated, wrong-marker and
request-error responses fail.

This is not target-hardware qualification. The corrected smoke must still be run on
the laptop after v0.2.8 is installed and RustingStrata 1.8.9 is downloaded/preflighted.

V0.2.9: OPTIONAL API RESPONSE FIELDS
===================================

The 2026-12-25 RustingStrata 1.8.9 target test established:
- RustingStrata v1.8.9 executable and Qwen3.6 model hashes passed.
- Vulkan and device-coherent-memory preflight passed on the AMD RX 6600M/gfx1032.
- Qwen3.6 loaded into the server and remained healthy long enough to enter the API smoke test.
- The smoke controller then raised a PowerShell PropertyNotFoundException because the response message did not expose an optional reasoning_content property.
- The server was cleanly unloaded through POST /api/unload and the exact verified server PID was stopped by option 20.

This was a controller bug, not a GPU/runtime gate failure. The smoke code now reads optional JSON fields through a safe property helper. It treats a missing reasoning_content as normal and still requires exact visible content plus finish_reason=stop. Missing content, wrong content, request errors and truncated output remain failures.

The v0.2.9 synthetic regression adds:
- valid content-only responses without reasoning_content;
- dictionary-shaped JSON response objects;
- missing visible content;
- existing reasoning-only, truncated, wrong-marker and request-error cases.

The target smoke has NOT yet been rerun with this fix. Do not count the 1.8.9 API as generation-qualified until three exact visible responses pass.

Run the Qwen module installer:
  Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.9.bat

The v0.2.9 package supersedes v0.2.8. The RustingStrata v1.8.9 executable remains installed and verified at:
  Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe
It does not need to be downloaded again unless its size/hash check fails.

RUNTIME-SWITCHING DESIGN NOTE
-----------------------------
Current runtime switching must remain stage-boundary and serial. LocalAI must not
switch engines while a generation is active. The orchestrator/controller should
have a runtime-adapter interface that records the exact runtime/model/profile,
checks API model identity, streams/checkpoints outputs, drains requests, unloads,
and restores a known state before another model or runtime is selected.

RustingStrata's current upstream API documentation describes POST /api/load,
POST /api/unload, model discovery, and model-specific prompt-cache files under a
single server. This may allow switching models within one long-lived RustingStrata
process without restarting the engine. It is a promising future design path, not
yet implemented or target-qualified in LocalAI. The existing Qwen lifecycle still
owns one Qwen3.6 model path per server-state record. Do not modify that controller
into a generic live router until the 1.8.9 Qwen3.6 lifecycle is proven.

RustingStrata supports several smaller Qwen architectures (including Qwen3 4B,
Qwen3.5 2B and 9B) in addition to Qwen3.6/Qwen4. It does not thereby support every
existing small GGUF model. Compatibility must be checked by architecture and exact
GGUF. The current upstream model table lists Gemma 4 separately and documents it
as greedy-only with CPU attention; several usual runtime tuning flags do not apply.
Keep KoboldCpp as the established general-purpose engine for unsupported existing
models. Do not move every small model to RustingStrata by assumption.
RUSTINGSTRATA 1.8.9 TARGET RESULT AND V0.2.9 NEXT ACTION
=======================================================

The user has now downloaded and SHA-256-verified RustingStrata v1.8.9:
  C:\LocalAI\Applications\Other\RustingStrata\v1.8.9\rustingstrata.exe
The download manifest is:
  C:\LocalAI\Applications\Other\Qwen35RuntimeDownloads.json

Target option 18 passed on 2026-12-25:
- Qwen3.6 model SHA-256 passed via isolated bounded-memory hash worker.
- RustingStrata v1.8.9 executable SHA-256 passed.
- Runtime Vulkan/model capability check exited 0.
- RX 6600M / gfx1032 and device-coherent memory reported yes.
- Gate path: Launcher\State\Qwen36RustingStrata189Gate.json.
No model weights were uploaded by the preflight; the next option did load the model.

Target option 19:
- Server started at 127.0.0.1:8081, PID9056.
- Qwen3.6 loaded far enough to enter the API smoke response handler.
- LocalAI then raised PropertyNotFoundException because the RustingStrata response message omitted optional reasoning_content.
- The error was in the LocalAI PowerShell smoke classifier, not the Vulkan/model preflight.
- No exact visible completion was saved; this is not a smoke pass.
- The server state was preserved as InProgress and option20 recovered it cleanly.

Target option 20:
- /health reported waiting=0.
- POST /api/unload confirmed success=true and unloaded=true.
- PID/executable/model path/port/start time were rechecked.
- Exact owned PID9056 was stopped; stop phase Completed.
- Archive: Launcher\State\Qwen36RustingStrata189Server.json.stopped-20261225_053519.json.

MODULE V0.2.9 FIX
-----------------
v0.2.9 adds safe optional-field reads for the API message, including responses that contain message.content but omit reasoning_content. It also supports dictionary-shaped JSON objects. The smoke still requires three exact visible QWEN36_RUNTIME_OK responses with finish_reason=stop. Reasoning-only, truncated, empty/missing visible content, wrong marker and API request errors fail.

Windows CI validation for v0.2.9 passed:
- Windows PowerShell parser and synthetic regression suite passed.
- Exact package assembly and artifact upload passed.
- CI synthetic tests cover optional response fields and reject missing/truncated visible output.
- This CI result is source/package validation only; it does not load Qwen on the target or prove target generation.
- The exact current workflow run, artifact ID and installer ZIP SHA-256 are maintained in the current Qwen executor handoff v0.2.6. This installed README deliberately does not embed its own artifact fingerprint because each package rebuild receives a new Actions artifact.

INSTALL V0.2.9
--------------
1. Extract the v0.2.9 package.
2. Run Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.9.bat.
3. Confirm workspace C:\LocalAI and type INSTALL.
4. Restart Start_LocalAI.bat.
5. Confirm the old Qwen3.6 server is no longer running (option20 already stopped the v1.8.9 PID; option5 may confirm state/port cleanly).
6. Use option19 to retry the corrected visible API smoke. Option18 need not be repeated unless its gate record is invalid, the model/runtime hashes change, or the device/environment changes.
7. If option19 passes three visible completions, use option20 once more to verify unload and exact server stop.
8. If option19 fails, use option20, then preserve the new state JSON, API smoke JSON and server stdout/stderr. Do not start semantic batches.

Do not run option21 or a semantic queue before the three visible API completions pass.

QWEN BENCHMARK ORDER
--------------------
The current campaign spec is:
  AutomatedUploads\NextBenchmarkBatch\EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md

Qwen3.6 runs first, then Qwen4 after its own independent RustingStrata 1.8.9 + exact Swift GGUF/PLE path passes. Both use the same four unchanged scenes:
  BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001, BM-SEMANTIC-001

Each model gets its thinking baseline plus three compound speculative sampler presets, with three fresh repetitions per scene/preset. Context4096 and existing scene output caps stay fixed within the initial sampler comparison. This is 48 semantic jobs per qualified Qwen model. The old standalone models keep their own evidence-backed scene assignments in the later all-model batch.

The broader programme is split into three independent benchmark sets:
1. Standalone model capabilities and presets.
2. Multi-model pipelines.
3. Controller/orchestrator selection, stage feedback, recovery and runtime switching.

Do not promote new launcher defaults until repeated role-specific task-quality evidence and human review support the change. Preserve old preset IDs and rollback.


TARGET-SIDE RUSTINGSTRATA 1.8.9 RESULT (2026-12-25)
==================================================

The earlier v0.2.9 next-action note above is historical. The corrected v0.2.9 smoke
was subsequently run on the target laptop and passed:
- RunId: 20261225_064253_897_debbbe0a
- Qwen3.6 model/API identity matched.
- Three repetitions returned exact visible QWEN36_RUNTIME_OK and finish_reason=stop.
- POST /api/unload returned success=true and unloaded=true.
- Exact owned server PID1224 was revalidated and stopped; StopPhase=Completed.

A separate RustingStrata 1.8.9 CLI benchmark then completed (RunId
20261225_064539_363_be43aee3, exit0, 116.8 seconds, context4096, prompt512/2048,
decode128, two repetitions, four threads). Results: prefill44.4/71.0 tok/s;
decode38.6/45.6 tok/s. Runtime defaults were used; calibration was not run.
This is runtime evidence, not semantic or thermal qualification. CPU temperature
and dedicated GPU memory telemetry were not measured. See the append-only runtime
benchmark evidence file and current Qwen executor handoff for complete details.

BROWSER CHAT WAS NOT AUTO-LAUNCHED
----------------------------------

The built-in RustingStrata browser chat page did not open automatically during the
server, smoke or benchmark flow. The user opened it manually after a manual model
unload, and opened it manually again after a benchmark had automatically unloaded
the model. Do not say LocalAI automatically launches the browser page.

The browser page is served by the RustingStrata server; model-loaded state and
server-process state are distinct. The available observations do not establish that
the page remains usable in every unloaded/stopped state. A future integrated UX
patch should add an explicit owner-aware "Open Chat Window" action, validate the
exact server state and report when no model is loaded. It must not open a browser
as an unwanted side effect of smoke tests or unattended benchmark jobs.

CURRENT BENCHMARK AUTHORITY AND NEXT ACTION
------------------------------------------

Current campaign authority:
  AutomatedUploads\NextBenchmarkBatch\EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md

A new model without usable baseline evidence must first receive a small, role-appropriate
baseline pilot and human review before the long preset queue is released. Select and
validate context per scene using the exact rendered prompt/tokenizer, unchanged output
cap and runtime reserve. Keep each scene's validated context constant across its
sampler presets. A context overflow, truncation, model-identity mismatch or unapplied
required field pauses the affected queue group.

For Qwen3.6, the next semantic action is one thinking-baseline generation on each
of BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001 and BM-SEMANTIC-001, using per-scene
context fit. Review the four outputs before the 48-job full queue. The same code patch
must include the pilot, review gate, per-scene context planner, strict pilot-reuse
logic, full long queue and failure circuit breaker; do not split these into mini releases.


CURRENT INTEGRATED BENCHMARK PROGRAMME v0.5
===========================================

The current campaign authority is:
  AutomatedUploads\NextBenchmarkBatch\EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md

The earlier four-baseline-only pilot note above is superseded by the v0.5 seven-request Qwen viability pilot:
- Four thinking-enabled baseline generations on BM-CHRON-001, BM-SYNTH-001,
  BM-WRITE-001 and BM-SEMANTIC-001.
- One compound preset A probe on BM-SYNTH-001.
- One compound preset B probe on BM-WRITE-001.
- One compound preset C probe on BM-SEMANTIC-001.

Use per-scene context fit based on exact rendered prompt/tokenizer/template, unchanged
output allowance and runtime reserve. Review the pilot before full queue release.
Strict identity matching determines whether a pilot result can count as full-queue
repetition1. The full comparison remains 48 semantic generations per Qwen model.

The long queue uses independent core, preset, scene/context and conditional lanes.
A failed preset does not block other approved presets; a failed scene/context cell
does not block other scenes. Shared model/runtime/API identity failure stops all
dependent lanes. Unattended execution continues with approved lanes while preserving
failed/held lane records. One semantically weak sample is held for human review,
not automatically rejected; deterministic failures can hold a lane immediately.
The fallback mechanism is part of the same integrated patch as the full queue.

The same programme includes a targeted legacy-model batch (42 core, up to48 with
conditional Nemotron follow-up) and three initial matched support-model pipeline
scenarios. These do not cause KoboldCpp to be replaced or modified by this Qwen kit.
The first pipeline tests compare the validated Gemma Kestrel control to the Phi/Phi
specialist candidate, a Gemma causal direct route to DeepSeek-trace-assisted Gemma,
and direct Gemma semantic verification to Phi-audit-assisted Gemma.

The current single-model launcher presets will be audited after the new standalone
evidence is scored. Existing preset IDs and numeric values are immutable for backward
compatibility. Add versioned role presets only when three independent results and
human review justify them. The Qwen smoke and CLI token rates are not semantic
evidence and do not justify a KoboldCpp or RustingStrata sampler promotion by
themselves.

BM-TRACE-001 SCENE STATUS
-------------------------

The DeepSeek trace scene is staged at:
  AutomatedUploads\NextBenchmarkBatch\LocalAI\Config\Benchmarks\Standalone\Scenes\BM-TRACE-001.json
SHA-256:
  3a8c446d36d94f86f2a334a6e5ab1adc88230d55

It is staged-only and is not yet in the active LocalAI standalone registry.
The integrated benchmark package must include/register the scene with its exact
hash and provenance, plus the DeepSeek trace-only role queue. The evaluator scores
only API `message.reasoning_content`, records ReasoningSource explicitly, and must
never substitute or forward ordinary assistant `message.content`.
