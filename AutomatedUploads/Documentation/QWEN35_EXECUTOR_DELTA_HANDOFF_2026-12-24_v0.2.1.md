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
