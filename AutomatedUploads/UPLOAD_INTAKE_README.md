# LocalAI automated upload intake

**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Observed upload root:** `AutomatedUploads/`

This directory contains the automated uploader's broad workspace scan. The uploader does not reliably support selecting individual file paths, so the dedicated `uploaderworkaround` branch is used to inspect new benchmark results, preflight reports, configuration snapshots and source/runtime snapshots without changing the maintained `main` branch.

## Evidence locations

- `Logs/Diagnostics/`: preflight reports and per-cell evidence.
- `Logs/Benchmarks/`: standalone benchmark runs and queue archives.
- `Launcher/State/`: latest state snapshot from this upload, including the current queue copy.
- `Launcher/`: uploaded launcher/runtime source snapshot.

The user-uploaded scan may also include a top-level `LocalAI/` tree. Treat both trees as snapshot data. The root `AutomatedUploads/` tree is the observed location of the first successful full upload on 2026-12-23; the separately created `LocalAI/Incoming/AutomatedUploads/` folder remains a README-only placeholder. Do not assume the uploader has been configured to write into that nested folder.

## Handling

- Treat all incoming files as raw, unreviewed evidence, not approved source or proof of the live installed state.
- Check exact report IDs, PlanHash, queue status, model/runtime/profile identities, input hashes, timestamps and provenance.
- Distinguish fresh results from carried-forward evidence, warnings, truncation and semantic success.
- Preserve uploaded files. Do not automatically move, overwrite or delete them.
- Promote only concise reconciled findings to maintained documentation on `main`; make actual source changes through deliberate reviewed patches.
- Do not merge the whole upload branch into `main` merely to inspect new files.
- Never include model weights, credentials, private corpora, RAG indices, personal data or unrelated large runtime assets.
