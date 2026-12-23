# LocalAI Qwen 35B Inference Runtime + Benchmark Patch v0.1.1

This is a Windows PowerShell 5.1-compatible add-on for the existing `C:\LocalAI` workspace.

## Install

1. Extract the ZIP to a temporary folder.
2. Run `Apply_Qwen35_InferenceBenchmarks_v0.1.0.bat`.
3. Restart the LocalAI launcher.
4. Run `Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.bat`.
5. Open **Qwen 35B Inference and Runtime Benchmarks** in LocalAI.

The patch writes only a new module, one runtime registry, documentation, tests and a downloader. It does not overwrite KoboldCpp, Open WebUI, the existing Qwen pending profile, OMEN Gaming Hub or the RAG library. Existing overwritten files are backed up under `Backups\Qwen35InferenceRuntimeBenchmarks_v0.1.0\`.

## Packages

- llama.cpp b13515 Windows x64 Vulkan: pinned historical baseline.
- llama.cpp b13604 Windows x64 Vulkan: separate newer pre-release comparison.
- RustingStrata v1.8.8 Windows x64.
- PolyStrata v0.2.20-poly.16 source snapshot, pinned to commit `bb3381bda362cfac82dd15ae5ff791f95672f9ce`.

All binary release downloads are size- and SHA-256-verified. GitHub does not publish a checksum for the PolyStrata source archive; the script pins the immutable commit URL and verifies the required source files, then records the downloaded archive SHA-256.

## Qwen4 layout

The setup menu stages the existing Swift Qwen4 IQ3_XXS first shard and links the already-existing `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file` into the expected second-shard filename. It checks exact sizes first. It never copies or downloads the 21.76 GB PLE and never moves the original model files. PolyStrata's setup then verifies both supplied files against its pinned SHA-256 values, which entails one full read of about 37.3 GB. A Windows file symlink may require Developer Mode or an elevated shell; if link creation fails, the setup stops rather than copying the PLE.

PolyStrata's AMD Windows `strata-poly` path compiles locally. The menu asks before setup because the process may install several GB of AMD TheRock wheels and requires Visual Studio 2022 C++ Build Tools, Python, Git and a compatible GPU driver.

## First performance suite

- RustingStrata Qwen3.6: model/device check, then a short Vulkan bench.
- llama.cpp Qwen3.6: `ngl=0,4,8`, with 4 CPU threads; it stops increasing offload after the first failed GPU-layer test.
- PolyStrata Swift Qwen4: built-in runtime benchmark after setup, using a first-run 8K context profile, 128-token replies and 1,024/4,096-token prompts. It refuses to run if port 8082 is occupied, rather than switching an existing server.

Every run gets raw stdout/stderr and a JSON record with runtime, version, exact arguments, model path and byte size, timing, exit code, OS/hardware snapshot and cooldown. The PolyStrata record also captures the exact model config, including MTP state and runtime arguments, plus the external PLE source/link path and expected hash. Model SHA-256 is not recomputed on every benchmark because re-reading 15–22 GB assets would add unnecessary external-drive I/O; PolyStrata setup performs the one-time pinned validation during installation. The Qwen3.6 checksum remains recorded but is not recalculated automatically.

The 30/45-second waits are fixed idle periods, not temperature monitoring. The module does not claim thermal control or change Windows power plans.


## Fix for PolyStrata source-snapshot verification (v0.1.1)

If the earlier downloader failed with the generic PolyStrata commit-pinned verification message, this update keeps the already-downloaded `.partial` archive and verifies it directly through .NET ZipArchive. It prints each pinned file result and the precise failing entry or exception. No source archive download is required when the retained partial is complete and valid. Run `Apply_Qwen35_RuntimeDownloader_Fix_v0.1.1.bat`, review its diagnostic output, then rerun the existing runtime downloader.
