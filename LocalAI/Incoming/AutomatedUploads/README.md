# Automated upload intake

Branch: `uploaderworkaround`

Destination for automated LocalAI diagnostic and benchmark evidence bundles that are uploaded as a complete scan rather than selected file paths.

## Handling

- Treat files here as an incoming evidence drop, not as authoritative source code or approved project documentation.
- Preserve original filenames and bundle contents. Do not overwrite or delete prior uploads automatically.
- Review JSON reports before TXT summaries when both exist. Keep exact report IDs, PlanHash, model/runtime/profile identity, hashes, timestamps and execution status.
- Distinguish fresh PASS results from carried-forward evidence, normalized-format warnings, truncation, and actual task success.
- After review, promote only concise, reconciled findings into the maintained documentation on `main`. Keep raw evidence in this intake branch unless the user explicitly requests another destination.
- Do not upload model weights, private corpora, API keys, credentials, personal data, or unrelated large runtime assets.

The uploader must target this existing branch and directory. Git cannot store an empty directory; this README is the placeholder that makes the path exist.
