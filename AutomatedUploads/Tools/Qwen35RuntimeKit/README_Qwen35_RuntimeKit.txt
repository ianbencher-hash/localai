LOCALAI QWEN INFERENCE RUNTIME KIT v0.2.6
======================================

LIFECYCLE STATE RECOVERY HOTFIX v0.2.6
---------------------------------------
This release fixes the v0.2.5 server-state schema defect. The v0.2.5 startup record
did not predeclare LastHealthStatus and other optional lifecycle fields later assigned
during health polling, model identity checks, API smoke recording and unload/stop.
Windows PowerShell 5.1 correctly rejected assignment to those absent PSCustomObject
properties.

v0.2.6 predeclares the complete mutable server-state fields and normalizes older saved
state records before the stop/recovery path reads them. This specifically permits a
v0.2.5 Loading record to be handled by the repaired option 5 recovery flow.

RECOVERY OF THE CURRENT ATTEMPT
-------------------------------
After installing v0.2.6 and restarting the LocalAI launcher, select Qwen module option 5
first. It checks the recorded PID, executable, model path, port and process start time.
If the owned API is healthy, it uses the unload route and verifies unload before stopping
the owned server. If the failed-load API is not healthy, it stops only the exact process
whose ownership checks match. It preserves an evidence record either way.

Do not choose option 4 again until option 5 reports that the server was unloaded/stopped
or that the recorded process had already exited. If ownership validation refuses to stop,
leave the PID untouched and preserve the state/logs for diagnosis.

This fix does not alter the model or runtime hashes, Vulkan/device gate, runtime executable,
inference settings, model weights, or another inference engine. CI exercises the new schema
and legacy-state normalization synthetically; it does not load Qwen weights or prove model
fit/performance on the target laptop.


SCOPE
-----
This update keeps Qwen3.6 as the first runtime track and adds a separately built experimental RustingStrata candidate for the RDNA2 Vulkan path. Stable RustingStrata v1.8.8 remains intact as a baseline. The experimental candidate, stable release, and llama.cpp candidates are separate executables with separate qualification records. Only one model server may use port 8081 at a time.

Swift Qwen4 / PolyStrata remains a separate staged track and is not exposed by this module menu. Runtime compatibility is a technical gate; it does not qualify a model for any semantic role.

INSTALL THE MODULE
------------------
1. Extract the complete LocalAI_Qwen35Inference_v0.2.6.zip package.
2. Run Install_Qwen35Inference_v0.2.6.bat from the extracted package root.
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

SWIFT QWEN4 / POLYSTRATA REMAINS SEPARATE
----------------------------------------
Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS is not exposed by this Qwen3.6 module path. Its external PLE dependency remains at:
E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file
Expected size: 21,760,487,616 bytes
Expected SHA-256: 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e

The PLE must not be moved or copied. No Qwen4/PolyStrata build or model load occurs through this Qwen3.6-first menu.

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


v0.2.6 POST-PROCESS DIAGNOSTICS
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
