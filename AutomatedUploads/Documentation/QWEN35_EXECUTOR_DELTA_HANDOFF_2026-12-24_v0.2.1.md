# Qwen 3.6 executor handoff - v0.2.1

Date: 2026-12-24
Repository: `ianbencher-hash/localai`
Branch: `uploaderworkaround`
Package source commit: `d1e47a9fda77b9531665b858d806454e5ecea60d`
Windows package workflow run: `51615800793` (run #14, completed successfully)
Workflow artifact: `LocalAI_Qwen35Inference_v0.2.1` (artifact ID `17779809670`)

## User objective and target

First target is Qwen3.6-35B-A3B using the existing model file:
- `Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`
- pinned SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

Target machine:
- HP OMEN 16-n0033dx
- Ryzen 7 5800H
- 16 GB system RAM
- mobile AMD Radeon RX 6600M 8 GB, gfx1032, roughly 110-115 W
- Windows / Vulkan

Do not substitute desktop RX 6600 assumptions for the mobile GPU. Do not move or copy the Swift Qwen4 PLE under `E:\RAG`.

## v0.2.1 package

File: `LocalAI_Qwen35Inference_v0.2.1.zip`
Size: 48,124 bytes
SHA-256: `f69659f47db7214e1669db58d231759411c90335629b3a884b98003d52cb1a55`

The ZIP contains 12 payload files:
1. Qwen module manifest
2. Qwen module launcher
3. RustingStrata lifecycle adapter
4. runtime registry
5. runtime downloader PowerShell
6. runtime downloader BAT
7. experimental RustingStrata source builder PowerShell
8. experimental RustingStrata source builder BAT
9. v0.2.1 transactional installer PowerShell
10. v0.2.1 installer BAT
11. runtime kit README
12. Windows PowerShell regression test

The package ZIP was downloaded from the successful GitHub Actions artifact, then tested locally with `unzip -t`. All entries passed. GitHub Actions validated 12 non-directory file entries, verified the expected path list, decompressed each file entry and checked expanded byte lengths.

### Validation performed

The successful Windows Actions run:
- ran the regression test using Windows PowerShell 5.1 on a Windows Server 2025 runner;
- parsed the shipped Qwen launcher, lifecycle adapter, downloader, experimental builder, installer and regression test;
- checked model/runtime SHA pins, experimental source commit/build-manifest requirements, process-scoped Vulkan flag, separate experimental state files, exact RX6600M/coherent-memory gate, safe unload ownership, llama.cpp b13689 pins, and the unchanged Swift Qwen4 PLE/PolyStrata registry pins;
- assembled and uploaded the 12-file ZIP.

This validates the package source and PowerShell syntax on the CI runner. It is not a live test on the HP laptop.

## Runtime architecture

### Stable baseline

RustingStrata v1.8.8 remains unchanged:
- path: `Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe`
- SHA-256: `7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a`

Do not set `STRATA_VK_GEMMI_SINGLE=1` for v1.8.8. The opt-in kernel flag is not part of that released executable.

### Experimental RustingStrata candidate

Pinned source:
- repository: `RustingStudio/RustingStrata`
- commit: `1b0149cd6fa264df2d0ae3a5901c792becca262a`
- expected source: `Downloads\Qwen35InferenceRuntimes\RustingStrata-main-1b0149cd-source`
- executable: `Applications\Other\RustingStrata\Experimental\main-1b0149cd\rustingstrata.exe`
- build manifest: `Applications\Other\RustingStrata\Experimental\main-1b0149cd\localai-build-manifest.json`

The pinned source includes the opt-in single-buffered Vulkan GEMMI path selected by `STRATA_VK_GEMMI_SINGLE=1`. This is an experimental candidate for RDNA2, not proof of RX6600M/gfx1032 support or speed.

Menu option 10 explicitly asks the user to type `BUILD` before fetching source/Cargo dependencies and compiling. It requires preinstalled:
- Git for Windows
- Rust 1.95+ (`rustc` and `cargo`)
- Visual Studio 2022 C++ x64/x86 Build Tools

The builder installs none of these, does not modify global PATH, does not start inference, checks for competing runtime processes, checks free RAM/disk, uses four Cargo jobs and best-effort below-normal priority, and saves build logs plus a manifest. The exact source commit and executable SHA-256 are verified before recording the manifest. Dependency download size is not known in advance and may be substantial.

The experimental environment flag is passed only to that executable's preflight/server process. The parent process's environment is restored immediately after spawning the child. Stable v1.8.8 does not inherit the flag.

Both stable and experimental candidates require the same target gate:
- exact selected device must identify AMD Radeon RX 6600M;
- diagnostic must report `device-coherent memory yes`;
- preflight exit code must pass;
- model SHA-256 and executable SHA-256 must match;
- experimental source commit and executable hash must match its build manifest.

Do not bypass this gate. A successful preflight is not a guarantee that a roughly 12 GB GGUF will load comfortably with 16 GB host RAM and 8 GB VRAM.

### Lifecycle isolation

Stable gate/state:
- `Launcher\State\Qwen36RustingStrataGate.json`
- `Launcher\State\Qwen36RustingStrataServer.json`

Experimental gate/state:
- `Launcher\State\Qwen36RustingStrataExperimentalGate.json`
- `Launcher\State\Qwen36RustingStrataExperimentalServer.json`

Both use loopback `127.0.0.1:8081`; the module refuses to start a second runtime while the port is occupied. The lifecycle checks PID, executable path, model path, port and process start time; checks API health and model identity; runs three technical smoke repetitions; and unloads/stops only the exact owned process. No auto-restart is added.

## Menu additions

Existing stable options remain:
- 1 status
- 2 download stable RustingStrata v1.8.8 only
- 3 qualify stable
- 4 start stable Qwen3.6
- 5 stop stable
- 6 stable technical benchmark
- 7 download pinned llama.cpp b13515 only
- 8 benchmark b13515
- 9 open logs

New options:
- 10 build pinned experimental RustingStrata source (no inference)
- 11 qualify experimental runtime
- 12 start experimental Qwen3.6 and perform three API smoke repetitions
- 13 unload and stop experimental runtime
- 14 download llama.cpp b13689 only
- 15 benchmark b13689
- 16 experimental RustingStrata technical benchmark

llama.cpp b13689 Windows Vulkan x64 asset:
- bytes: 31,168,276
- SHA-256: `3511cbf8e60bcaa85bc11d5ad52ac5f1524992f76ff96f260975c1d8215c00f5`
- role: optional b-series pre-release comparison; no Qwen/AMD-specific speed improvement is claimed.

The Swift Qwen4/PolyStrata track remains staged and unchanged. Its PLE path, size and SHA remain pinned in the registry; no PLE is copied or moved.

## Install and target next steps

1. Extract `LocalAI_Qwen35Inference_v0.2.1.zip`.
2. Run `Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.1.bat` from the extracted package.
3. Confirm `C:\LocalAI` and type `INSTALL`.
4. The installer transactionally backs up replaced files, copies/verifies package files and runs the static regression suite. It rolls back the changed files if copy or tests fail.
5. Restart `Start_LocalAI.bat`, open Qwen 35B Inference and Runtime Benchmarks, and inspect Status before choosing a runtime action.

The installer does not download runtime binaries, build RustingStrata, download model weights, edit Launcher.json, touch `E:\RAG`, alter power plans/OMEN Gaming Hub, or start inference.

No target laptop actions have yet been executed:
- v0.2.1 has not been installed on the HP OMEN;
- no runtime has been downloaded or compiled on the target;
- no model file SHA scan has been initiated on the target;
- no Vulkan preflight, model load, API generation, unload or speed benchmark has run on the target;
- no semantic benchmark or model-role result has been earned.

## Branch discipline

All v0.2.1 implementation files are on `uploaderworkaround`. No merge to `main` was performed. v0.2.0 remains intact as the previous package baseline.


## Target-side pre-LocalAI state reported by user (2026-12-24)

The user has installed the v0.2.1 BAT installer and has not yet opened LocalAI. The following pre-existing paths are reported on the target; they are user-reported filesystem state, not independently inspected by this executor:

- `C:\LocalAI\Data\Staging\Downloads\llama-b13515-bin-win-vulkan-x64.zip`
- `C:\LocalAI\Downloads\Qwen35InferenceRuntimes\llama-b13515-win-vulkan-x64` (reported without a `.zip` suffix; confirm whether this is an extracted directory or a differently named file before any reuse/cleanup)
- `C:\LocalAI\Downloads\Qwen35InferenceRuntimes\llama-b13604-win-vulkan-x64.zip`
- `C:\LocalAI\Downloads\Qwen35InferenceRuntimes\PolyStrata-v0.2.20-poly.16-bb3381bda362.zip`

These locations were not consolidated in the v0.2.1 README. Related historical downloader destinations were documented in separate generations:

1. The 2026-12-19 downloader used:
   - llama.cpp archive: `C:\LocalAI\Data\Staging\Downloads\llama-b13515-bin-win-vulkan-x64.zip`
   - llama.cpp extraction: `C:\LocalAI\Applications\Other\llama.cpp\b13515`
   - unversioned RustingStrata binary: `C:\LocalAI\Applications\Strata\rustingstrata.exe`
   - That script downloaded the upstream `releases/latest` RustingStrata executable, so its exact version was not pinned by the script.

2. The 2026-12-22 Qwen runtime downloader used:
   - downloads: `C:\LocalAI\Downloads\Qwen35InferenceRuntimes\`
   - llama.cpp b13515 archive: `llama-b13515-win-vulkan-x64.zip`
   - llama.cpp b13515 extraction: `C:\LocalAI\Applications\Other\llama.cpp\b13515-vulkan`
   - llama.cpp b13604 archive: `llama-b13604-win-vulkan-x64.zip`
   - llama.cpp b13604 extraction: `C:\LocalAI\Applications\Other\llama.cpp\b13604-vulkan`
   - pinned RustingStrata v1.8.8 executable: `C:\LocalAI\Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe`
   - PolyStrata v0.2.20-poly.16 source archive: `PolyStrata-v0.2.20-poly.16-bb3381bda362.zip`
   - PolyStrata extracted source: `C:\LocalAI\Applications\Other\PolyStrata\v0.2.20-poly.16`

### Interpreting the remembered “two Strata versions”

There may indeed be two RustingStrata executables on disk from the two generations above:
- the old unversioned `Applications\Strata\rustingstrata.exe` (actual version must be read with `--version`);
- the later pinned v1.8.8 `Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe`.

This is a likely explanation, not confirmed present-day filesystem inventory. A third distinct name, PolyStrata v0.2.20-poly.16, is a fork/project and should not be counted as a second RustingStrata release.

The new experimental RustingStrata source build at `Applications\Other\RustingStrata\Experimental\main-1b0149cd\rustingstrata.exe` is **not expected to exist yet**: it is created only by module menu option 10 after explicit BUILD approval and prerequisite checks.

### Before re-downloading anything

Do not run broad runtime downloads yet. The b13515 archive is already reported at the older staging path; current v0.2.1's isolated b13515 downloader expects the canonical archive under `Downloads\Qwen35InferenceRuntimes\` and does not yet automatically adopt the older `Data\Staging\Downloads\` copy. Check that existing archive's size/hash before deciding whether to reuse it. The reported b13604 and PolyStrata archives are already in the current download root; the 2026-12-22 downloader already expected those exact names.

The module's runtime benchmarks look for extracted executables under `Applications\Other\llama.cpp\b13515-vulkan` and `Applications\Other\llama.cpp\b13604-vulkan`, not in the download/staging folders. An archive being present is not the same thing as the runtime being extracted and ready to execute.

## Project-wide progress feedback standard (2026-12-24)

The project-wide standard is recorded in:
- `AutomatedUploads/Documentation/SOFTWARE_ENGINEERING_AND_UX_STANDARD.md`
- mirrored at `LocalAI/Documentation/SOFTWARE_ENGINEERING_AND_UX_STANDARD.md`

It requires visible progress for non-trivial work: a determinate bar/percentage only where a real total is known; otherwise a changing spinner/dots with a phase label and elapsed time where practical. It also requires visible distinction between active work, external waits, user-input waits, completion, failure and cancellation.

### Known progress-visibility gap in Qwen v0.2.1

The current v0.2.1 implementation does not yet fully meet this standard:
- `Invoke-Qwen36Preflight` calls `Get-FileHash` for the complete Qwen3.6 GGUF. It prints a message before hashing but does not show bytes read or a changing heartbeat while the hash is running.
- `Invoke-Qwen36Cli` redirects the preflight process output to temporary files and calls `WaitForExit()`. The user does not see live subprocess output or periodic status while Vulkan/model preflight is running.

Consequently, option 3 can appear idle while reading the full approximately 11.45 GiB model file and while waiting for the Vulkan check. This is not a whole-drive content scan. Option 1 separately performs recursive filename discovery for the two expected model filenames under the configured model root; it does not hash every discovered file.

The next material Qwen module revision should add:
1. Streaming/progress-capable SHA-256 calculation that reports bytes processed and percentage against the actual file length, without changing the pinned hash or weakening verification.
2. A phase-labelled heartbeat and elapsed-time display while waiting for the RustingStrata `check` process. Surface live output when it can be captured safely.
3. Clear final reporting of the current phase, success/failure reason and evidence-log path.

Do not change the model/runtime qualification gate, device-coherent-memory requirement, process ownership rules, or no-weight-upload scope as part of this UX improvement.

## GitHub Actions validation history for v0.2.1

The Qwen workflow ran 14 v0.2.1 package attempts on `uploaderworkaround` on 2026-12-24, plus one earlier successful lifecycle-validation run. Eight of the 14 package attempts failed:
- Five failed in the Windows PowerShell parser/regression step.
- Two passed that step but failed during ZIP payload assembly/validation.
- One failed a regression assertion after the isolated b13515 downloader change.

The subsequent run #14 completed successfully and produced the v0.2.1 artifact. These failures were workflow/test/package defects corrected on the branch. They did not pause for user approval, request a response, or indicate missing account access.

## Target-side failure observed after v0.2.1 install (2026-12-24)

User ran stable qualification, menu option 3, confirmed READY, and received:
\`System.OutOfMemoryException\` immediately after the message announcing full Qwen3.6 GGUF SHA-256 verification. A background YouTube tab in Firefox also crashed shortly before the user noticed the LocalAI result. The browser crash is temporally associated but does not establish causation.

Code-path diagnosis:
- The exception occurred before \`Get-Qwen36Sha256\` returned and before \`Invoke-Qwen36Cli\` started RustingStrata's Vulkan \`check\` command.
- Therefore no Vulkan compatibility result exists. No inference/model load occurred.
- v0.2.1 uses PowerShell \`Get-FileHash\` for the model. This cmdlet hashes a stream; the source does not explicitly read the whole GGUF into one byte array. The exception alone does not prove the hash implementation allocated the entire model in RAM.
- v0.2.1 did not record PowerShell process bitness, free physical/virtual memory, pagefile usage, or PowerShell process memory before hashing. The exact source of the allocation failure is therefore unconfirmed. Host memory/commit pressure and 32-bit process address-space limits are hypotheses, not established facts.

## v0.2.2 progress/memory-diagnostic update

The v0.2.2 successor replaces the opaque hash call with explicit asynchronous sequential SHA-256 reads using a fixed 1 MiB buffer. The user sees a real percentage and processed/total size, with throughput, elapsed time and an ETA only after a measured rate exists. A changing activity indicator remains visible while a storage read is pending.

Before the hash, v0.2.2 records:
- Windows and PowerShell process bitness;
- free/total physical memory;
- OS-reported free/total virtual memory;
- PowerShell working set, private bytes and virtual memory;
- pagefile usage where available.

It refuses to begin the large-file hash if a 32-bit PowerShell process is detected on 64-bit Windows. It writes a per-attempt diagnostic record under \`Logs\\Benchmarks\\InferenceRuntimes\\YYYY-MM-DD\\\`, including failure type and post-failure memory snapshot where possible.

This remains a full SHA-256 verification and does not read the complete file into RAM. It does not change the model/runtime pins, Vulkan requirements, exact RX 6600M/coherent-memory gate, process ownership, or no-weight-upload scope. Windows CI/static tests must pass before issuing the v0.2.2 package; no target laptop hash or Vulkan result is claimed yet.

## v0.2.2 package build and validation (2026-12-24)

Successor package:
- File: \`LocalAI_Qwen35Inference_v0.2.2.zip\`
- Package payload size: 52,230 bytes
- Package SHA-256: \`3919775dec32639ac36cf308b4ff7d60f6a8fa6921853f30ff58ac839e262e79\`
- Repository branch: \`uploaderworkaround\`
- Source commit: \`67f9a9c2aafc067536fac8323292aa6b3bc5570a\`
- Workflow run #4: \`51645911582\` (completed successfully)
- Actions artifact ID: \`17792068064\`
- Actions artifact outer ZIP size: 51,096 bytes; inner payload ZIP size: 52,230 bytes.

Validation:
- Windows PowerShell 5.1 parser and regression suite passed.
- Exact 12-file payload list checked.
- All ZIP file entries decompressed and expanded byte lengths verified by CI.
- Downloaded the Actions artifact and extracted the inner installer ZIP in the executor container.
- Local SHA-256 matched the workflow's package hash exactly.
- \`unzip -t\` passed for all package entries.
- This is package validation only. No target hash, Vulkan check, runtime load, API smoke, or inference has run on the HP OMEN.

The first three v0.2.2 workflow attempts did not produce artifacts: two caught validation issues in the new regression assertions/code sequencing, and one caught a malformed artifact upload path. These were repaired on the branch. Run #4 passed. None required user input.

## Target-side next step

The user has v0.2.1 installed and must install the v0.2.2 package before retrying option 3. The v0.2.2 BAT installer is transactional and backs up replaced Qwen module files. It does not download runtimes, compile RustingStrata, move model files, touch \`E:\\RAG\`, or start inference.

After install and launcher restart, option 3 should display:
- PowerShell process and OS bitness;
- free/total physical memory;
- OS-reported free/total virtual memory;
- PowerShell process working set/private/virtual memory;
- pagefile usage, if Windows exposes it;
- one-file model SHA-256 progress with a fixed 1 MiB buffer, byte/percentage progress, rate, elapsed time, conditional ETA, and a heartbeat while a read is pending;
- a phase-labelled indeterminate heartbeat and elapsed time while waiting for RustingStrata's external Vulkan/model check.

The attempt writes a \`.preflight.json\` record under \`Logs\\Benchmarks\\InferenceRuntimes\\YYYY-MM-DD\\\`, including before/after memory snapshots on a failed model hash where possible.

Do not interpret a v0.2.2 hash completion as a Vulkan pass. The preflight still needs to complete its separate runtime hash and RustingStrata check, and the RX 6600M plus device-coherent-memory gate remains unchanged. Root cause of the v0.2.1 OutOfMemoryException is not established until the new target-side diagnostics are available.

## Additional browser failures reported after v0.2.1 OutOfMemoryException (2026-12-24)

The user added the following timeline:
- During option 3, the original v0.2.1 LocalAI PowerShell process reported \`System.OutOfMemoryException\` during the full model SHA-256 step.
- A background YouTube tab in Firefox crashed shortly before the user noticed the LocalAI error.
- The ChatGPT browser tab in the same Firefox session also crashed some minutes after the LocalAI error was displayed.
- The user closed LocalAI only after the later browser crash.
- At most two tabs were open at once. The session had included YouTube, ChatGPT, and animated weather/radar maps. Firefox was configured to use RAM rather than SSD for browser caching.

Interpretation:
- Multiple renderer/tab failures plus the PowerShell OOM increase the plausibility of broader physical-memory/commit pressure, but do not prove it. A browser content-process crash can also have an independent browser/GPU-driver cause.
- Tab count alone is not a reliable memory budget: Firefox can have multiple content/GPU/network processes, video decode surfaces, animated map textures and in-memory cache allocations.
- The prior v0.2.1 hash used PowerShell Get-FileHash, which streams the file. It did not prove an 11.45 GiB RAM allocation. The exact cause remains unconfirmed because v0.2.1 had no process/memory/commit telemetry.
- The user downloaded v0.2.2 but explicitly had not installed it, preserving this additional crash datapoint. Do not instruct them to install v0.2.2; the v0.2.3 successor supersedes it.

## Project-wide scoped resource-recovery policy

The project-wide \`SOFTWARE_ENGINEERING_AND_UX_STANDARD.md\` now states:
- Use short-lived workers for large/uncertain/failure-prone operations when isolation improves recovery.
- Keep the controller usable when its owned worker fails.
- Dispose the failing operation's own streams, hash objects, buffers, handles and temporary resources.
- Never stop unrelated healthy inference processes or purge system-wide Windows standby/file caches as generic cleanup.
- Distinguish failure origin (controller, helper worker, inference runtime/server, device/backend, external service or cancellation) and match recovery scope to the origin.
- Verify process ownership before any termination.

## Qwen v0.2.3 isolated hash-worker successor

Package:
- \`LocalAI_Qwen35Inference_v0.2.3_PACKAGE.zip\`
- Inner package size: 56,877 bytes
- Inner package SHA-256: \`6f39b6c07b67f561ba0af94ac006d03517b76695f066e27e0d029fea1b3b1ac1\`
- Source commit: \`415a48eee02fb658d7044c3af7c15c96896acf83\`
- Branch: \`uploaderworkaround\`
- Successful Windows CI workflow run #3: \`51648123082\`
- Actions artifact ID: \`17793258821\`
- Outer Actions artifact archive size: 55,642 bytes; inner installer ZIP size: 56,877 bytes.

New design:
- New helper: \`Launcher\\Modules\\Qwen35Inference\\Hash_Qwen36Model.ps1\`.
- The Qwen3.6 full model SHA-256 runs in a separate hidden 64-bit Windows PowerShell process. The LocalAI module stays in the parent controller process and supervises the child.
- The worker uses the explicit asynchronous sequential SHA-256 implementation and a fixed 1 MiB buffer. It publishes a small atomic JSON progress record once per second and at completion.
- The parent shows actual bytes/percentage, rate, elapsed time, ETA when measured, and a heartbeat while waiting. It records its own before/after memory snapshots, worker PID and exit code, plus paths to worker and supervisor records.
- The worker separately records process bitness, process memory, system memory and pagefile snapshots, hash result, and failure details where the process can still write the result.
- On hash success or failure, the worker exits; Windows releases that worker's process-local managed heap, native allocations, streams, crypto object and handles. The parent stays available.
- Hash-worker failure does not terminate a RustingStrata inference process, an unrelated process, or the LocalAI controller. No system-wide standby/file cache purge is performed.
- The separate Vulkan/model preflight still happens only after the full model hash and runtime executable hash pass. The existing RX 6600M/coherent-memory gate and no-weight-upload scope remain unchanged.

CI validation:
- Windows PowerShell 5.1 parsing and regression suite passed.
- CI launched the real hash worker in a separate Windows process against a 4 MiB temporary fixture, checked that the resulting SHA-256 matched Get-FileHash, verified worker and supervisor completion JSON, confirmed final 100% progress, and confirmed the worker PID had exited while the controller remained running.
- The exact 13-file installer payload was assembled and validated; the ZIP entries decompressed correctly.
- Artifact was downloaded and the inner installer ZIP SHA-256 independently matched the CI-reported hash; \`unzip -t\` passed all entries.
- This is Windows CI evidence only. No target-laptop hash, Vulkan qualification, model load or inference has been performed.

Target-side recommendation:
- Install v0.2.3, not v0.2.2, before another option 3 attempt.
- For the first controlled target run, exit Firefox completely (not merely close one tab) and close other memory-heavy applications. This is a diagnostic control, not a permanent requirement. Confirm no background \`firefox.exe\` remains before launching the preflight.
- Capture the v0.2.3 process/host memory and pagefile evidence. Compare the parent controller's after snapshot to the worker's before/after snapshots.
- Do not clear Windows standby/file cache manually. If the worker fails, the controller should remain open and preserve the worker/supervisor JSON.
- A completed worker hash is not yet a Vulkan pass; continue only if the later RustingStrata check also passes the existing RX 6600M and device-coherent-memory requirements.


## Target-side v0.2.3 result and controller defect (2026-12-24 evening)

The user rebooted Windows after an earlier attempt in which the installer CMD window and Task Manager were inaccessible in the foreground. After reboot, Windows behaved normally. The first installer attempt had left no trace of an installed v0.2.3 module. The user then successfully installed v0.2.3 from an extracted directory named `neuer ordner (2)`. The successful retry from that same parent path demonstrates that the parentheses/spaces in that directory name were not, by themselves, a blocker for this installer.

Before the controlled option 3 run, the user fully closed Firefox and shut down FxSound. They reported that Firefox browser processes across several products appear memory-heavy, often exceeding 1 GiB for a single tab/instance with many helper processes. This is the user's observed experience and should not be generalized into a measured benchmark across browsers. FxSound was also found to have stopped silently; restarting it immediately restored YouTube audio. The cause of FxSound's exit is unknown.

### v0.2.3 option 3 output

The target reported:
- 64-bit PowerShell on 64-bit Windows.
- Free physical memory before hash: 10.59 GiB / 15.35 GiB total.
- OS-reported free virtual memory: 18.91 GiB.
- PowerShell private memory: 89.74 MiB.
- One-file scan scope: the 11.45 GiB Qwen3.6 GGUF at `C:\LocalAI\Models\GGUF\Qwen3.6-35B-A3B-UD-Q2_K_XL\Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`.
- Isolated worker completed the full hash in approximately 15 seconds and exited.
- Worker evidence: `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_204041_974_7a41fcf7.hash-worker.json`.
- Supervisor evidence: `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_204041_974_7a41fcf7.hash-supervisor.json`.

The hash completion is a successful target-side full-file SHA-256 worker run. It is not a Vulkan check or runtime qualification.

### Confirmed v0.2.3 controller bug

Source inspection established the cause of the subsequent PowerShell property error:
- `Invoke-Qwen36Preflight` created a `[pscustomobject]` preflight record without declaring fields that later code assigns.
- Immediately after the isolated worker returned successfully, the first assignment to `$preflightRecord.HashWorkerProcessId` attempted to write a property that did not exist.
- That exception entered the hash failure handler. The handler then attempted to assign another undeclared property, `FailureType`, which caused the visible German error and masked the original missing-property failure.
- Therefore the hash worker itself succeeded; the controller failed while recording the worker result. The RustingStrata executable hash and Vulkan no-weight-upload check were not reached. No Vulkan/GPU compatibility result exists, no weights were uploaded, no model was loaded, and no inference was run.

The old v0.2.3 package should not be used for another option 3 attempt.

## Qwen module v0.2.4 repair and package validation

Source commit: `f599b1560f1d1622f16473a14acd68fb411428ab`
Final package workflow correction commit / branch head: `ba9283a97353ac2ec39df961b133ae7c9c62b097`
Branch: `uploaderworkaround`
Workflow: `Package Qwen Inference v0.2.4`
Successful workflow run #2: `51656351385`
Actions artifact ID: `17796871996`
Outer Actions artifact size: 56,252 bytes
Outer artifact digest: `sha256:c237604abec5a6d950105d5389aa809423ccf32063d405db2141ebd0d7c4b0a8`
Inner installer ZIP: `LocalAI_Qwen35Inference_v0.2.4.zip`
Inner ZIP size: 57,487 bytes
Inner ZIP SHA-256: `f6bbe7f895f873c9e5badc453c9056365d9ca022c270ef8463ac29845f945d8a`

v0.2.4 repairs the controller record schema:
- All mutable preflight fields are declared at record creation, including worker result references, before/after snapshots, actual model/runtime hashes, gate result fields, failure fields and completion timestamps.
- A `Set-Qwen36RecordProperty` helper safely adds or updates a diagnostic property.
- Regression checks assert that required fields are predeclared and test the helper's add/update behaviour.
- The v0.2.4 manifest, installer PowerShell/BAT, README and dedicated workflow are versioned separately. v0.2.3 remains historically intact.

The first v0.2.4 workflow attempt passed PowerShell parser/regression tests but failed ZIP validation because I had accidentally duplicated the two new installer entries in the package manifest. That packaging-only defect was corrected in commit `ba9283a...`; workflow run #2 passed all steps.

Validation evidence:
- Windows PowerShell parser and regression suite passed on a Windows Server 2025 GitHub Actions runner.
- Functional isolated-worker CI test passed using a 4 MiB sample, with the worker in a separate process, correct SHA-256, completed 100% progress record, worker/supervisor completion records, and worker process exit while the controller remained available.
- The corrected workflow assembled 13 non-directory payload files, validated expected paths, decompressed entries and checked expanded lengths.
- The downloaded Actions artifact was independently checked in the executor container. The outer artifact digest matched GitHub's reported SHA-256. The inner 57,487-byte installer ZIP hash matched the workflow log, and `unzip -t` passed every entry.

This is package/CI validation only. v0.2.4 has not yet been installed or run on the target laptop. The CI worker test is still only a 4 MiB fixture; the user's v0.2.3 run is the actual target-side full-model hash evidence.

### Target next step

Install v0.2.4, not v0.2.3:
1. Extract `LocalAI_Qwen35Inference_v0.2.4.zip`.
2. Run `Tools\Qwen35RuntimeKit\Install_Qwen35Inference_v0.2.4.bat` from the extracted package root.
3. Confirm workspace `C:\LocalAI` and type `INSTALL`.
4. Restart LocalAI.
5. Run option 3 only after unloading the other model/runtime as before.

The v0.2.4 installer is transactional, backs up replaced files under `C:\LocalAI\Backups\Qwen35Inference_v0.2.4\`, runs the Windows PowerShell static regression checks and writes an install report under `C:\LocalAI\Logs\Installers\`. It does not download runtime binaries or model weights, load the model, or start inference.

A successful v0.2.4 option 3 must still complete the separate RustingStrata executable SHA-256 and Vulkan/model check. The target gate still requires the exact RX 6600M device evidence and device-coherent-memory requirement. Do not equate the model hash alone with a passed GPU gate.

## Thermal management design note (received 2026-12-24)

The user added a general requirement for future benchmarking and pipeline implementation: thermal pacing must consider repeated heating/cooling cycles as well as peak temperature. Workloads on the target can move the CPU from the 40s °C into the 80s °C and back. Long fixed idle cooldowns are not automatically beneficial; many tested tasks do not justify them. Future schedulers should compare workload duration, heat/load profile, thermal trends, fan response and transition behaviour, and choose measured/justified pacing rather than inserting long waits by default. Do not assume that extra idle time is always safer. This does not alter the current v0.2.4 option 3 flow.


## v0.2.4 target-side option 3 result (2026-12-24 late evening)

The user installed v0.2.4 successfully. Before the controlled option 3 attempt, the user
closed Firefox completely and shut FxSound down normally.

Observed target output:
- 64-bit PowerShell on 64-bit Windows.
- Model hash worker completed the 11.45 GiB Qwen3.6 GGUF in 00:00:16.
- RustingStrata executable SHA-256 phase was reached.
- External RustingStrata no-weight-upload Vulkan/model check returned exit code 0.
- The external process timer printed 00:00:00.
- The controller then failed with the German PowerShell error:
  "Der Wert kann nicht in den Typ System.String konvertiert werden."

Interpretation:
- The model hash worker succeeded on the target.
- RustingStrata's child process returned zero, but the controller failed before
  confirming RX 6600M identity, device-coherent-memory evidence and the gate record.
- No weight upload, model load or inference occurred. The target GPU remains unqualified.
- The user reports the executable-related stage appeared to take about an hour. v0.2.4
  did not separately report executable-hash duration, whereas the external child timer
  printed zero seconds. The exact location of the reported delay remains unconfirmed.

## Qwen module v0.2.5 implementation changes

- Retain raw child stdout/stderr in permanent log files if JSON/TXT finalization fails.
- Isolate post-process evidence finalization and report exact failing stage, exception,
  type and stack. A zero child exit code is no longer confused with completed evidence.
- Record runtime executable byte size, hash start/end, elapsed seconds and average MiB/s.
- Record child PID, exit code, evidence status and raw stdout/stderr paths in preflight.
- Invalidate any prior Passed gate at the start of a new attempt. A failure writes a
  PreflightFailed gate so an older pass cannot be accidentally reused.
- Show exception type, source location and PowerShell stack trace in the module menu.
- Add a CI synthetic cmd.exe child-process test for launch, stdout capture, evidence
  serialization and raw-output retention, without Vulkan or model inference.
- Remove the fixed 30-second idle delay from the no-weight-upload option 3 preflight.
  Existing cooldowns for real model/runtime benchmark loads remain separate and intact.

Target v0.2.5 test is pending. CI results, package SHA-256 and artifact details must be
appended only after successful workflow completion and independent ZIP verification.


## v0.2.5 CI and package verification (2026-12-24)

Final v0.2.5 source commit on `uploaderworkaround`:
`52821ac360509cac33bd53d7839e5ce73c176d0e`

GitHub Actions workflow:
- Run ID: `51669428063`
- Workflow: `Package Qwen Inference v0.2.5`
- Conclusion: `success`
- Completed: `2026-12-24T21:23:56Z`
- Windows Server 2025 runner, Windows PowerShell 5.1.
- Parser/regression suite: PASS.
- Functional 4 MiB isolated hash-worker sample: PASS, independent hash matched, worker exit/release evidence verified.
- Synthetic external child-process test using `cmd.exe`: PASS. It verified exit code 0, captured stdout marker, persistent raw stdout log, JSON record parsing, and matching `EvidenceStatus=Complete`.
- Exact package payload assembled: PASS.
- GitHub Actions artifact upload: PASS.

Artifact:
- GitHub artifact ID: `17802556619`
- Artifact name: `LocalAI_Qwen35Inference_v0.2.5`
- Outer Actions artifact: 57,980 bytes.
- Inner installer ZIP: 59,219 bytes.
- Inner package SHA-256:
  `9c51f76f3860efe92361a30b0a58d0f951ea0cc24c0dd7e7356bec4209eb80dc`
- Independent `unzip -t`: PASS, all 14 entries validated.
- Package contains module, lifecycle, hash worker, registry, test suite, v0.2.5 installer BAT/PS1, runtime download/build helpers and README.

The two earlier v0.2.5 CI revisions failed due to defects in the patch itself (duplicated function tail, then a missing EvidenceStatus field in the serialized record). Both defects were corrected. The final CI result above is for the final source commit and final package artifact.

Important qualification boundary:
- CI did not run on the user's HP OMEN and did not initialize AMD Vulkan, upload model weights, load Qwen3.6 or generate inference.
- User must install v0.2.5 and run option 3 on target hardware. Only a recorded RX 6600M match plus device-coherent-memory evidence can set the technical gate to Passed.
- The exact v0.2.4 PowerShell statement that raised the System.String conversion exception has not been proven. v0.2.5 removes the environment-summary enumerator/string-concatenation path and adds exception type/source/stack diagnostics, so any remaining failure can be localized instead of guessed.

Thermal-cycle requirement remains active for later benchmark work. Option 3's no-weight-upload check now has no fixed 30-second post-process cooldown. Actual workload cooldown policy for benchmarks remains to be reviewed separately.
