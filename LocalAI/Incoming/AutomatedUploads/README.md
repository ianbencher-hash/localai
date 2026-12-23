# Automated upload intake

**Branch:** `uploaderworkaround`  
**Destination:** `LocalAI/Incoming/AutomatedUploads/`  
**Repository:** `ianbencher-hash/localai`

## Why this branch and folder exist

This is an isolated staging area for the LocalAI automated uploader. The uploader performs a broad standard scan and does not reliably let the user select individual file paths. Directing that bulk upload to `main` would mix raw benchmark evidence and configuration snapshots into the maintained source/documentation branch.

The `uploaderworkaround` branch was created from `main` for the specific purpose of receiving and inspecting new benchmark result files, JSON reports, configuration snapshots and related diagnostic evidence while keeping `main` intact. It is a branch in the same repository, not a separate repository and not proof of the contents of the live Windows installation.

## Handling rules

- Treat files here as unreviewed incoming evidence, not authoritative source code, approved configuration or proof of installation.
- Preserve original filenames and bundle contents. Do not overwrite or delete prior uploads automatically.
- Review JSON reports before TXT summaries when both exist. Record report IDs, PlanHash, model/runtime/profile identity, hashes, timestamps and execution status.
- Distinguish fresh PASS results from carried-forward evidence, normalized-format warnings, truncation, and actual task success.
- Compare configuration snapshots with the maintained source and with user-confirmed live state; do not assume any one of those represents the others.
- After review, promote only concise, reconciled findings into maintained documentation on `main`. Apply specific code/configuration changes through deliberate reviewed patches.
- Do not merge the entire intake branch into `main` just to make incoming files visible. Keep raw evidence in this branch unless the user explicitly requests another destination.
- Do not upload model weights, private corpora, RAG databases/indexes, ChatGPT exports, API keys, credentials, personal data, or unrelated large runtime assets.

## Uploader target

Configure the uploader with:
- Repository: `ianbencher-hash/localai`
- Branch: `uploaderworkaround`
- Destination path: `LocalAI/Incoming/AutomatedUploads/`

Git cannot store an empty directory; this README establishes the destination path. The user reported that an upload to this directory succeeded on 2026-12-23. The uploaded contents still need review before their findings are considered validated.
