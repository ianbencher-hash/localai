LOCALAI QWEN INFERENCE RUNTIME KIT v0.2.0
======================================

SCOPE
-----
This update makes Qwen3.6 the first runtime track. Swift Qwen4 / PolyStrata remains a separate staged track and is not exposed by this module menu. Runtime compatibility is a technical gate; it does not qualify a model for any semantic role.

INSTALL THE MODULE
------------------
1. Extract the complete package ZIP.
2. Run Install_Qwen35Inference_v0.2.0.bat from the extracted package root.
3. Confirm the displayed workspace is C:\LocalAI and type INSTALL when prompted.
4. The installer backs up files it replaces, verifies copied SHA-256 values, then runs the Windows PowerShell parser and static regression tests. It rolls back the changed files if installation or those tests fail.
5. Restart Start_LocalAI.bat. Open the Qwen 35B Inference and Runtime Benchmarks module.

The installer does NOT download any runtime or model weights, edit Config\Launcher.json, move/copy/rename/hash-scan files under E:\RAG, start inference, change power plans, modify OMEN Gaming Hub, or stop/switch KoboldCpp.

FIRST TRACK: QWEN3.6 + RUSTINGSTRATA
------------------------------------
Model: Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf
Pinned model SHA-256: 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7
Runtime: RustingStrata v1.8.8 Windows x64
Pinned executable SHA-256: 7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a

Use the module menu in this order:
1. Status: shows whether the gate passed and whether an owned server is active.
2. Download RustingStrata v1.8.8 only. This downloads approximately 38.6 MB, verifies the official executable SHA-256, and installs under Applications\Other\RustingStrata\v1.8.8. It does not download llama.cpp or PolyStrata in this mode.
3. Qualify Qwen3.6 + RX 6600M. This reads the full GGUF once for SHA-256, verifies the runtime executable hash, then runs RustingStrata's no-weight-upload Vulkan/model preflight. The preflight initializes the Vulkan backend and checks model shared-memory requirements, but does NOT load weights or run inference. A pass requires the selected device line to identify RX 6600M and the diagnostic line to report device-coherent memory yes. The backend enforces its Vulkan 1.3 and subgroup/compute-feature requirements; the check does not report the actual API/subgroup values as separate measurements.
4. Start Qwen3.6. This is the first actual model load. The server binds only to 127.0.0.1:8081, uses Vulkan, context 4096 and four CPU threads, and runs below normal priority where possible. The launcher waits up to ten minutes for /health, records process/host-memory samples, checks /v1/models against the expected GGUF filename, then performs three small /v1/chat/completions smoke requests. Those three requests verify that the model responds; they are NOT semantic quality tests.
5. Stop Qwen3.6. The module verifies process PID, executable path, command line, model path, loopback port and process start time. It requires zero waiting requests, calls /api/unload, waits for health unloaded=true, then stops only the exact owned process. If identity or health checks fail, it refuses to terminate anything. A process that crashed is recorded; it is not automatically restarted.
6. Run the short RustingStrata technical benchmark after the server is stopped. It uses context 4096, prompt lengths 512/2048, 128 generated tokens, two repetitions, four CPU threads and a 60-second fixed cooldown. Cooldown is not temperature control.

IMPORTANT TARGET LIMITS
-----------------------
The test machine is an HP OMEN 16-n0033dx with Ryzen 7 5800H, 16 GB RAM and mobile Radeon RX 6600M 8 GB (gfx1032). Desktop RX 6600 compatibility is not proof for this mobile GPU. RustingStrata's AMD Vulkan support for gfx1032 is not assumed. Do not bypass the exact-GPU/device-coherent-memory gate.

The Qwen3.6 GGUF is about 12 GB. The machine has only 16 GB system RAM and an 8 GB GPU. A successful preflight does not guarantee the full model can load without memory pressure. Close other model servers and memory-heavy work before option 4. The launcher records host memory and RustingStrata process memory during startup, but does not measure GPU temperature or dedicated VRAM usage. Do not start an index/build job concurrently. On a failed load, preserve the state and logs and inspect them before any retry.

FALLBACK: LLAMA.CPP B13515
--------------------------
Menu option 7 downloads the pinned llama.cpp b13515 Vulkan Windows x64 package as a separate runtime. Option 8 runs its benchmark. It does not replace the RustingStrata gate or prove compatibility in advance. The module never runs two engines concurrently.

SECOND TRACK: SWIFT QWEN4 / POLYSTRATA
-------------------------------------
Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS is separate and remains staged pending a distinct HIP runtime lifecycle, exact process/health/stop/recovery checks and target hardware qualification. Its external PLE dependency remains:
E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file
Expected size: 21,760,487,616 bytes
Expected SHA-256: 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e

The PLE must not be moved or copied. No Qwen4/PolyStrata build or model load occurs through this Qwen3.6-first menu. Existing Qwen4 configuration/pins remain in the registry for the separate later track.

EVIDENCE
--------
Runtime check, server stdout/stderr, API smoke and benchmark JSON/TXT files are written under:
Logs\Benchmarks\InferenceRuntimes\YYYY-MM-DD\

Lifecycle qualification and active server state are under:
Launcher\State\Qwen36RustingStrataGate.json
Launcher\State\Qwen36RustingStrataServer.json

Installer backups and static-test report are under:
Backups\Qwen35Inference_v0.2.0\
Logs\Installers\

The static test executed during installation parses the shipped PowerShell sources using the target machine's built-in Windows PowerShell parser. Static tests are not evidence that the runtime or model has run successfully. The target laptop's live Vulkan driver, memory behavior, model load, generation and unload still require actual execution.
