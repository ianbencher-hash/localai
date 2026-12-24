# Qwen3.6 Executor Delta — v0.2.0 — 2026-12-24

Repository: `ianbencher-hash/localai`  
Branch: `uploaderworkaround`  
Observed branch base at this executor's first inspection: `a6909b437b37f25a761a5204f3cc8de6082e76d5`. The incoming handoff named `f79d2417c8b42792b62cde91a05da5ba8d412031`; the live branch had already advanced beyond that SHA.  
Current branch head after this handoff document: recorded in the commit result.

## Result and boundary

A Qwen3.6-first install package is staged and published at:

`AutomatedUploads/Artifacts/LocalAI_Qwen35Inference_v0.2.0.zip`

The package is an installable launcher-module update, not a runtime/model download. It does not modify `main`, the installed `C:\LocalAI` workspace, KoboldCpp Runtime Manager, `Launcher.json`, power settings, OMEN Gaming Hub, or any file under `E:\RAG`.

**No target installation, runtime download, model hash check, Vulkan check, model load, inference, or semantic benchmark has been performed in this executor session.** Qwen3.6 and RustingStrata remain unqualified on the RX 6600M until the target Windows gates are run.

## Exact model/runtime track

First target:
- Model: `Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`
- Expected model SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`
- Runtime: RustingStrata v1.8.8 Windows x64
- Expected executable SHA-256: `7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a`
- Install path: `Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe`
- Initial server: Vulkan, context 4096, four CPU threads, below-normal process priority where supported, localhost-only port 8081.

The separate llama.cpp b13515 candidate remains pinned as a later fallback/comparison. Swift Qwen4 / PolyStrata HIP remains a separate, unqualified track. Its PLE remains at the exact existing `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file` path and is never copied or moved by this package.

## Implemented source

Changed/added paths and current Git blob IDs:

| Path | Blob ID |
|---|---|
| `AutomatedUploads/Launcher/Modules/Qwen35Inference/module.json` | `0ed51a0345253e0cfa8e2d83a2b5642a2aafdd0b` |
| `AutomatedUploads/Launcher/Modules/Qwen35Inference/run.ps1` | `cfffbbad9ff56e708b3b0e749f5a2c90c949bcb3` |
| `AutomatedUploads/Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1` | `7715d9dd7815d276a6794f1870b30baa3b36987b` |
| `AutomatedUploads/Config/InferenceRuntimes/Qwen35RuntimeRegistry.json` | `a960368fb88538d8a9551ba07d699d3c2e392a94` |
| `AutomatedUploads/Tools/Qwen35RuntimeKit/Download_Qwen35_InferenceRuntimes.ps1` | `e9a5092df99b11d67b7b3aeac454b288f2b90746` |
| `AutomatedUploads/Tools/Qwen35RuntimeKit/Download_Qwen35_InferenceRuntimes.bat` | `ac346b19e8a50b9058804fb5e3fc270fff76e8cb` |
| `AutomatedUploads/Tools/Qwen35RuntimeKit/Install_Qwen35Inference_v0.2.0.ps1` | `c1962e204b124eb38ee09599aba5a4b74776115c` |
| `AutomatedUploads/Tools/Qwen35RuntimeKit/Install_Qwen35Inference_v0.2.0.bat` | `de5056192f2faefd7b3b6a5d4a2422a0647d9385` |
| `AutomatedUploads/Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt` | `ed32b1aed40dcbe769a43d3f47d27115d45ca58d` |
| `AutomatedUploads/Tests/Test_Qwen35InferencePatch.ps1` | `6ddff82714097994ef8cc9345c7716487e7aed90` |
| `AutomatedUploads/Artifacts/LocalAI_Qwen35Inference_v0.2.0.zip` | `b4e511f513c1816a27f9acfb1207ab6f21663157` |

Git blob IDs above are Git object SHA-1 identifiers, not file SHA-256 checksums.

Relevant source commits:
- `14f0c82ca323f492e58995d51b68ec2af1d3c3e7`: pinned Qwen runtime/model registry.
- `508dbaf8767ea56eb32dfd3c5ec049c2a4528b9e` and `246d0e4328549eed1466ec9305db705e02471e9b`: Rusting-only download mode and scope repair.
- `62685a9d11baf8d7d89de0eb479c1c9c04466771`: module lifecycle/menu integration.
- `fecc6fe145fb8c669849c43aa7e8cf5385bd7bc2`: clean, single-definition lifecycle helper.
- `46aa333f4f1b0c09f12d62d839b6601f048ead95`: exact RX 6600M/coherent-memory gate and three smoke requests.
- `19f3912416b7dd44ddf994896913e337f60054a5`: explicit failed-load stop and state archival.
- `324e4e2a7de52c13f179cec7fab463488e55f5c7`: failed-load recovery static assertions.
- `f009fe4c79175fd626dfeec1b06c1402298be6a3`: installer copies itself so the target parser test can parse the installed installer.
- `1eed5afb2e82bca5064be2b6ce5ff2135cec5f41`: corrected and integrity-verified package artifact.

## Runtime lifecycle gates

1. Installer is an explicit BAT-first transaction. It targets `C:\LocalAI`, asks for `INSTALL`, backs up replaced files, SHA-verifies copied files and rolls back on failed copy or static regression. It does not start any runtime or inference.
2. Menu option 2 downloads RustingStrata v1.8.8 only. The new `-Qwen36Only` mode skips llama.cpp and PolyStrata.
3. Menu option 3 verifies full Qwen3.6 model SHA-256 and RustingStrata executable SHA-256, then runs `rustingstrata check --model <exact path> --backend vulkan`.
4. RustingStrata v1.8.8 `check` initializes the Vulkan backend and checks model SPIR-V/shared-memory requirements, but does **not** upload model weights or run inference. The technical gate remains closed unless the captured selected-device line identifies RX 6600M and the diagnostic explicitly reports `device-coherent memory yes`. Backend initialization enforces Vulkan 1.3 and required subgroup/compute features. Desktop RX 6600 compatibility is not treated as proof for RX 6600M/gfx1032.
5. Only after the gate passes does menu option 4 start the real API server on `127.0.0.1:8081`. It waits up to ten minutes for health, verifies `/v1/models` model identity and runs three repeated small chat-completion smoke requests. Smoke is technical responsiveness evidence, not semantic quality.
6. Menu option 5 stops only a process whose PID, executable path, command line, exact model path, loopback port and process start time match the saved ownership record. Normal stop requires `waiting=0`, `/api/unload`, and health `unloaded=true`. Failed-load recovery allows an explicit user stop only after rechecking the exact PID identity and confirming the API is not healthy. It records the stopped/absent state and never auto-restarts.
7. Menu option 6 runs a short separate technical speed test only after the server has been stopped.

## Static and artifact checks performed here

- Source-level integration guards passed for the current module manifest, menu gate, downloader-only switch, single Stop function definition, three smoke repetitions, unload route, recovery strings, and installer self-copy.
- Installer file list and the target regression script's PowerShell parser inputs were cross-checked.
- Published ZIP was fetched back from GitHub as base64 and structurally re-read: 12 local entries, 12 central-directory entries, valid end-of-central-directory marker, every entry CRC-32 matched, and names/order matched. Archive size: 142,847 bytes.
- The regression script is designed to run the built-in Windows PowerShell 5.1 parser over the module, helper, downloader, installer and itself during installation.

**Not performed:** this executor environment did not have Windows PowerShell or pwsh, so the PowerShell parser/regression suite has not yet actually executed. No Windows CI result is claimed. The target installer must report PASS before continuing.

## Unresolved target risks

- Local Qwen3.6 path, existence, size and hash have not been inspected in this session.
- RustingStrata v1.8.8 has not been downloaded or hash-verified on the target.
- RX 6600M / gfx1032 Vulkan 1.3, subgroup and device-coherent-memory support remains unknown until option 3 runs.
- A 12.3 GB-class GGUF on a 16 GB RAM / 8 GB VRAM laptop may exert significant memory pressure. Do not start option 4 while another model server or sustained indexing job is active. Watch paging/free RAM. The adapter records process working set/private memory and free host RAM; it does not read CPU temperature or dedicated VRAM telemetry.
- A preflight pass is not a full model-load pass. Option 4 is the first real load, and it should be stopped if sustained paging or system instability begins.

## Next target sequence

1. Extract the ZIP and run `Install_Qwen35Inference_v0.2.0.bat`. Confirm the displayed workspace is `C:\LocalAI`, type `INSTALL`, and let the target parser/regression run complete. Restart the LocalAI launcher afterward.
2. Open **Qwen 35B Inference and Runtime Benchmarks**. Use status, then option 2 to download RustingStrata v1.8.8 only.
3. Run option 3 and return its full report. Do not run option 4 unless option 3 reports PASS on the actual RX 6600M with device-coherent memory yes.
4. After a passing gate, start option 4 with other model servers closed and no indexing task running. Capture its server logs, resource snapshots, model identity and three smoke results. Use option 5 for the explicit unload/stop.
5. Only after this runtime/model pair is technically qualified should the Qwen semantic battery (BM-CHRON, BM-SYNTH, BM-WRITE; three repetitions each) be installed/activated. The new BM-TRACK/BM-DISTILL/BM-ROUTE scenes remain staged. No pipeline topology is qualified by this runtime patch.
