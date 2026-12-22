# LocalAI Archive & File Assistant

Standalone Windows assistant, currently at source release **v0.4.2**. This folder preserves the assistant as an independent project and provides a handoff for possible future integration into the main LocalAI launcher.

## Start here
- [Main LocalAI integration handoff](HANDOFF_FOR_LOCALAI_MAIN_CHAT.md)
- [Module roadmap](MODULE_ROADMAP.md)
- [Gemma model-side dependencies](MODEL_DEPENDENCIES.md)
- [Export scope and privacy decisions](EXPORT_SCOPE.md)
- [Current v0.4.2 source release package](Releases/LocalAI_ArchiveAssistant_v0.4.2_SOURCE_PUBLIC.zip)
- [Historical releases and documentation](Releases/SUPPORT_ARCHIVE.zip)

## Current v0.4.2 capabilities
- Windows right-click entry for accessing the assistant on supported files and directories.
- Text extraction/indexing for ChatGPT exports, JSON/JSONL, TXT/Markdown, CSV/TSV, HTML/XML, DOCX/PPTX/XLSX, EPUB and selectable-text PDF.
- SQLite FTS5 lexical search and source-grounded questions through an already-running OpenAI-compatible local model API (default loopback KoboldCpp endpoint).
- ChatGPT conversation discovery/screening with model output validation and explicit human approval.
- Deterministic source-based export by approved ID, title or catalogue position; preserves conversation mapping nodes, message records and branch relationships in JSONL.
- Structure-preserving JSON to JSONL and JSONL to JSON conversion from Explorer.

## Known limitations
- Retrieval is lexical FTS5, not semantic vector retrieval. It can miss conversations whose summaries or wording differ from the search query.
- Cross-chat continuity-chain reconstruction is not implemented. Each continuation chat remains a separate conversation record with its own ID.
- No native image/audio/video analysis, OCR, web research adapter, Firefox extension, local MCP server or Launcher integration is included in v0.4.2.
- The application uses whichever model is already loaded in KoboldCpp. It does not start, stop or switch models.
- The 44 passing tests are synthetic build-environment tests. Actual Windows PowerShell 5.1 registry behaviour and live user-machine model/API validation remain separate checks.

## Public-repository hygiene
The public package deliberately leaves `indexing.default_index_path` unset and contains no user archive, SQLite database, API key, GGUF, projector or other model weights. Configure the local index path in `Config/assistant.json` after extracting the package.

Large model assets are excluded by `.gitignore`. See [MODEL_DEPENDENCIES.md](MODEL_DEPENDENCIES.md) for the two user-reported Gemma sidecar downloads and their expected checksums.
