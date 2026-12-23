# LocalAI Qwen35 Runtime Downloader Hotfix v0.1.4

## Why this update exists

The v0.1.3 installer diagnostic looked only for the original `.zip.partial` path. The previous downloader had already promoted the fully verified archive to its canonical `.zip` filename before the extracted-folder check failed. As a result, the diagnostic reported “Archive not found” even though the archive was retained.

The canonical archive path is:

`C:\LocalAI\Downloads\Qwen35InferenceRuntimes\PolyStrata-v0.2.20-poly.16-bb3381bda362.zip`

## Changes

- The diagnostic now locates the promoted canonical `.zip` first, then the `.partial`, and then a timestamp-preserved archive copy if neither canonical path exists.
- It still accepts only exact pinned Git blob content after narrowly normalising CRLF pairs to LF.
- The downloader now verifies an existing canonical `.zip` before trusting or extracting it. A ZIP that fails is preserved with a `.verification-failed-*` suffix.
- The extracted-folder verification retains the v0.1.3 CRLF-only normalisation fix.
- The apply script distinguishes “archive not found” from an actual content mismatch.

## Install and run

1. Extract this ZIP to a temporary folder.
2. Run `Apply_Qwen35_RuntimeDownloader_Fix_v0.1.4.bat`.
3. If the canonical ZIP passes, run `C:\LocalAI\Tools\Qwen35RuntimeKit\Download_Qwen35_InferenceRuntimes.bat` again.
4. The downloader will preserve the failed extracted folder, re-extract from the already verified ZIP and repeat all pinned source checks.

No model weights are downloaded. No files in `E:\RAG` are moved or modified. The PolyStrata setup/build is not started.

## Verification status

The ZIP structure and package contents are checked during assembly. PowerShell 5.1 execution on the target Windows machine remains the final runtime verification.
