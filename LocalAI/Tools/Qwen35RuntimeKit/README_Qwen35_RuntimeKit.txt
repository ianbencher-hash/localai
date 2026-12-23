LOCALAI QWEN 35B INFERENCE RUNTIME KIT v0.1.0
============================================

INSTALL
-------
1. Apply the patch from the archive root with Apply_Qwen35_InferenceBenchmarks_v0.1.0.bat.
   It backs up overwritten files and copies the module, registry and downloader into C:\LocalAI.
2. Restart Start_LocalAI.bat so the new module is discovered.
3. Run Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.bat.

The downloader installs into Applications\Other and verifies official release SHA-256 hashes:
- llama.cpp b13515 Windows x64 Vulkan (pinned historical baseline; upstream marks the tag pre-release)
- llama.cpp b13604 Windows x64 Vulkan (separate newer pre-release comparison)
- RustingStrata 1.8.8 Windows x64
- PolyStrata v0.2.20-poly.16 source snapshot pinned to immutable commit bb3381bda362cfac82dd15ae5ff791f95672f9ce

No model weights are downloaded. The downloader does not move, rename, hash-scan or modify the user's model files or E:\RAG.
It does not install drivers, update PATH, modify registry settings, change Windows power plans, touch OMEN Gaming Hub,
or start/stop KoboldCpp/Open WebUI.

RUNTIME ROUTING
---------------
- Qwen3.6-35B-A3B-UD-Q2_K_XL: RustingStrata Vulkan candidate plus llama.cpp b13515 baseline and b13604 optional comparison.
- Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS: PolyStrata strata-poly on AMD HIP. Do not route this model through the Qwen3.6 profile or assume RustingStrata supports this exact GSQ-RCO fine-tune.

AMD COMPATIBILITY
-----------------
The laptop GPU is RX 6600M / gfx1032. RustingStrata's AMD Vulkan path is not validated for this card. PolyStrata documents gfx1032 as unvalidated for its Windows HIP path, but its issue #583 contains a closely related community measurement: desktop RX 6600 8GB, 16GB RAM, Windows 11, Qwen4 GSQ-RCO IQ3_XXS and PolyStrata v0.2.20-poly.12. The reported short decode ranged roughly 20.5-26.4 tok/s in its faster repeat. Treat that as a promising lead, not a performance promise for this laptop or the later v0.2.20-poly.16 build.

PolyStrata's Windows HIP engine for its own models is built locally by START-HERE.bat --backend hip --build. It requires Visual Studio 2022 Build Tools (Desktop development with C++), Python, Git and the AMD driver; setup downloads TheRock build wheels. The module asks before starting this potentially large download/build.

QWEN4 PLE
---------
The Qwen4 Q8_0 n-gram table is a required second-shard dependency. The registry defaults to:
E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file
Expected size: 21,760,487,616 bytes.
Expected SHA-256: 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e

The model's expected second-shard name is Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf. The setup helper creates a symbolic link to the existing E:\RAG file under that name. It never moves or copies the 21.76 GB PLE. If Windows blocks file symlinks, the helper stops and reports the requirement; it does not silently make a huge duplicate. PolyStrata then validates the first shard and PLE against its pinned SHA-256 values, which requires one complete read of approximately 37.3 GB. The module avoids a second redundant hash pass.

MEMORY / FIRST PROFILE
----------------------
PolyStrata's own docs estimate an approximately 24 GB RAM floor for Swift Qwen4 IQ3_XXS. A community RX 6600 8GB / 16GB RAM system nevertheless ran this family with a carefully configured memory-mapped / offloaded profile. That does not guarantee success on the RX 6600M. The first generated config uses a conservative 8K context, Q8_0 KV, 4 CPU threads, 1 GiB VRAM reserve, 4 GiB host expert-cache cap, no conversation cache, and a modest prompt batch. It is an initial test profile, not a tuned winner.

BENCHMARKS
----------
The module produces raw text logs and JSON run records under:
Logs\Benchmarks\InferenceRuntimes\

It runs one engine/model at a time, records exact command arguments and file sizes, captures the saved PolyStrata configuration (including whether embedded MTP drafting is enabled) and the linked PLE source/path, lowers process priority where possible, and waits 30 seconds between completed jobs. Fresh PolyStrata setup defaults to the embedded MTP draft layer on unless a saved configuration explicitly disabled it; LocalAI does not silently toggle MTP. It does not measure GPU temperature directly. A fixed idle interval is not thermal control.

The first performance comparisons are deliberately short: Qwen3.6 uses prompt lengths 512 and 2,048 with 128 generated tokens and two repetitions where supported; Swift Qwen4 uses a 128-token reply and 1,024/4,096-token prompt targets against its 8K context profile. Its benchmark refuses to reuse an already-listening port 8082 server. Quality / reasoning / tool-call benchmarking is a later stage after the runtime and model launch parameters are stable.

TARGET-SYSTEM VALIDATION
------------------------
The build environment cannot prove that the target laptop's Vulkan/HIP drivers, 8GB VRAM allocation, Windows pagefile, C: storage and E: external SSD behave correctly. The package is source/config prepared and statically validated; live inference and the full Windows setup must be tested on the laptop.
