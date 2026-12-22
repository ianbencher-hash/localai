# Release and verification index

## Repository status

The current GitHub folder contains the individually committed engineering documents: README, main-chat handoff, module roadmap, model dependency notes, export/privacy scope, release history and this verification index.

The release ZIPs and complete bundle have been assembled and validated locally in the current working session, but their binary assets have **not yet been committed to this GitHub folder**. Do not treat their filenames below as existing repository download links until the binary upload is completed.

## Locally prepared packages

- `LocalAI_ArchiveAssistant_v0.4.2_SOURCE_PUBLIC.zip`: sanitised current v0.4.2 source package, including Python source, Windows launchers, HKCU context-menu scripts, tests, config examples, documentation and third-party notices.
- `SUPPORT_ARCHIVE.zip`: historical release ZIPs, checksums, old handoffs/upgrade guides/upload checklists and synthetic test logs.
- `COMPLETE_PROJECT_EXPORT.zip`: complete prepared project folder, including the current source package, historical materials, README, handoff, module roadmap, model-side dependency notes, export scope and checksums.

The complete package is available as a separate attachment in the ChatGPT conversation where this export was prepared. It is not yet a GitHub release asset or committed ZIP.

## Validation

The sanitised v0.4.2 source ZIP was freshly extracted and tested in the build environment:

- Python compilation: PASS.
- `python -m unittest discover -s Tests -v`: 34 tests, PASS.
- `python Tests/test_assistant.py`: 10/10 integration checks, PASS.
- ZIP integrity checks: PASS.

The documented 44-test historical v0.4.2 suite counts 18 archive, 11 path/export UX, 5 converter and 10 assistant integration tests. In the current test files, unittest discovery counts 34 tests; the separate assistant harness runs another 10 checks. Actual Windows PowerShell 5.1 registry installation, the user's live KoboldCpp/Gemma endpoint and full real archive remain target-machine checks.

## Privacy

The prepared packages exclude the user's ChatGPT account export, conversation transcripts, local SQLite indexes, API secrets and GGUF/mmproj weights. The user reports that the MTP and projector files are already downloaded locally; their expected hashes and compatibility caveats are documented in `MODEL_DEPENDENCIES.md`.