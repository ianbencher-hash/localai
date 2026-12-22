# Release and verification index

## Current source

- `LocalAI_ArchiveAssistant_v0.4.2_SOURCE_PUBLIC.zip`: complete sanitised v0.4.2 source package, including Python source, Windows launchers, HKCU context-menu scripts, tests, config examples, documentation and third-party notices.
- `LocalAI_ArchiveAssistant_v0.4.2_SOURCE_PUBLIC.sha256.txt`: SHA-256 sidecar.

## Historical packages

- `ArchiveAssistant_History_v0.1-v0.2.zip`: ArchiveAdapter v0.1.0, v0.1.2, v0.1.3 and Archive Assistant v0.2.0.
- `ArchiveAssistant_History_v0.3.zip`: Archive Assistant v0.3.0, v0.3.1 and the v0.3.1 PDF hash hotfix.
- `ArchiveAssistant_History_v0.4.0-v0.4.1.zip`: Archive Assistant v0.4.0 and v0.4.1.
- Each archive has a matching SHA-256 sidecar.
- `ArchiveAssistant_Historical_Documentation.zip`: older handoffs, upgrade guides, upload checklists and synthetic test logs.

## Validation

The sanitised v0.4.2 source ZIP was freshly extracted and tested in the build environment:

- Python compilation: PASS.
- `python -m unittest discover -s Tests -v`: 34 tests, PASS.
- `python Tests/test_assistant.py`: 10/10 integration checks, PASS.
- ZIP integrity checks: PASS.

The documented 44-test historical v0.4.2 suite counts 18 archive, 11 path/export UX, 5 converter and 10 assistant integration tests. In the current test files, unittest discovery counts 34 tests; the separate assistant harness runs another 10 checks. Actual Windows PowerShell 5.1 registry installation, the user's live KoboldCpp/Gemma endpoint and full real archive remain target-machine checks.

## Privacy

The packages exclude the user's ChatGPT account export, conversation transcripts, local SQLite indexes, API secrets and GGUF/mmproj weights. See `EXPORT_SCOPE.md` and `MODEL_DEPENDENCIES.md`.
