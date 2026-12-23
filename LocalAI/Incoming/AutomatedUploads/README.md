# Intended nested upload-intake placeholder

**Branch:** `uploaderworkaround`  
**Repository:** `ianbencher-hash/localai`

This folder was created as the intended dedicated destination for automated LocalAI benchmark and diagnostic uploads. Git needs a committed file to represent a directory, so this README establishes the path.

**Observed routing correction (2026-12-23):** the first successful bulk upload did not land here. The uploader placed the workspace snapshot at the repository root under `AutomatedUploads/` and `LocalAI/`. This nested folder currently contains only this README. Do not assume that future uploads land here until the uploader's destination setting has been corrected and verified.

For the uploaded evidence currently available, inspect:
- `AutomatedUploads/Logs/Diagnostics/`
- `AutomatedUploads/Logs/Benchmarks/`
- `AutomatedUploads/Launcher/State/StandaloneBenchmarkQueue.json`

Keep all raw uploads on `uploaderworkaround`; review them before promoting concise findings or deliberate source/config changes to `main`. Do not merge the full workspace snapshot into `main`, and do not automatically delete or overwrite prior upload data.
