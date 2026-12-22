# Gemma 4 26B-A4B model-side dependencies

**Status date:** 2026-12-22. The user reports that both assets below have been downloaded locally. Their actual local file paths and byte-level hashes have not been inspected from this session. The assets are intentionally not stored in Git.

These are runtime sidecars for the Gemma model/KoboldCpp, not dependencies of the Archive Assistant Python package. The assistant only calls an already-running OpenAI-compatible model endpoint.

## 1. MTP drafter

- Expected filename: `mtp-gemma-4-26B-A4B-it.gguf`
- Approximate size: 252 MB
- Source repository: `unsloth/gemma-4-26B-A4B-it-qat-GGUF`
- Direct source URL: https://huggingface.co/unsloth/gemma-4-26B-A4B-it-qat-GGUF/resolve/main/mtp-gemma-4-26B-A4B-it.gguf
- Expected SHA-256: `7272d97595f0d4c74bd7b623492b7dbdaafd8b7c72f329a8270ba4eca68f768a`

**Compatibility warning:** the drafter was documented for the Unsloth Gemma 4 26B-A4B instruction-tuned QAT GGUF family. The user's recorded main text model is `gemma-4-26B-A4B-it.i1-IQ4_XS`, which is not the exact Unsloth QAT release/quantisation identified above. Do not assume it is a compatible pair. Verify model card/revision, quantisation, KoboldCpp version and the exact draft-model invocation before use. MTP is an optional speculative/draft-generation speed mechanism; it does not add reasoning capability or vision.

## 2. Multimodal projector

- Expected filename: `mmproj-F16.gguf`
- Approximate size: 1.19 GB
- Source repository: `unsloth/gemma-4-26B-A4B-it-GGUF`
- Direct source URL: https://huggingface.co/unsloth/gemma-4-26B-A4B-it-GGUF/resolve/main/mmproj-F16.gguf
- Expected SHA-256: `418a6d8723067cd712235facbbc5cba6c8fbbd413fc1292d2aace5a027d5a42f`

The projector is used to process visual input with a compatible Gemma text GGUF/runtime. It does not create images. Confirm the exact projector/text-model pairing and runtime support before loading; same model family alone is not proof of revision compatibility. The user already has a Qwen3-VL-4B model/projector as a separate visual route, so the Gemma projector is optional rather than required for this assistant.

## 3. Local verification

In Windows PowerShell, substitute the actual downloaded paths:

```powershell
Get-FileHash -Algorithm SHA256 "C:\path\to\mtp-gemma-4-26B-A4B-it.gguf"
Get-FileHash -Algorithm SHA256 "C:\path\to\mmproj-F16.gguf"
```

Compare results to the hashes above. Then test each asset separately against the exact main GGUF and installed KoboldCpp version. Record exact model and sidecar filenames, hashes, KoboldCpp version/build and startup arguments, whether MTP is accepted/used, whether the projector loads, and RAM/VRAM usage. Do not infer success from a process launching.

Keep model-side sidecars outside the repository; `.gitignore` excludes `.gguf`, `.mmproj` and other large weights.
