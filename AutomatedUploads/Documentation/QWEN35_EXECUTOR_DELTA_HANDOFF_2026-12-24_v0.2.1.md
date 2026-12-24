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
