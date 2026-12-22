# Export scope and privacy record

Destination: public GitHub repository `ianbencher-hash/localai`, new directory `Projects/LocalAI_ArchiveAssistant/`.

## Included
- Complete standalone source package from the latest accessible release v0.4.2, public-safe repackaged.
- Current README, changelog, format notes, integration notes, current handoff, upgrade guide, upload checklist, tests, PowerShell scripts and Python source.
- Reproducible sanitized v0.4.2 ZIP and SHA-256 sidecar.
- Historical release ZIPs and their matching checksum files for v0.1.0, v0.1.2, v0.1.3, v0.2.0, v0.3.0, v0.3.1, v0.3.1 PDF hash hotfix, v0.4.0 and v0.4.1.
- Older v0.3.1, v0.4.0 and v0.4.1 handoffs, upgrade guides and upload checklists, marked as historical.
- Main-chat handoff and future module/dependency roadmap.

## Sanitisation
- Replaced hard-coded local Windows profile paths with generic placeholders in historical documentation.
- Set public `Config/assistant.json` `indexing.default_index_path` to an empty string.
- Removed user-specific default index path from the code fallback.
- Kept `api.api_key` blank.
- Added ignore rules for model files, indexes, local answers, logs, caches and private local config.
- Historical v0.1.3 package was repacked to remove incidental Python bytecode; v0.3.1 was repacked to remove a local profile path. Their checksums are regenerated. The current v0.4.2 package is also a sanitized public-safe repack.

## Explicitly excluded
- Original ChatGPT export ZIP and conversation JSON data.
- Actual conversation transcripts, Gemma screen reports, local index databases and exported conversations.
- API tokens, passwords, private credentials or other secrets.
- GGUFs, MTP drafter, mmproj projector, embedding models, vector indexes and runtime binaries. The user reports that the Gemma MTP and mmproj are downloaded locally; only metadata, source URLs and expected checksums are recorded.
- The user's entire `C:\LocalAI` workspace or unrelated project data.

This is a source-and-engineering handoff, not a copy of the user's personal archive or model library.
