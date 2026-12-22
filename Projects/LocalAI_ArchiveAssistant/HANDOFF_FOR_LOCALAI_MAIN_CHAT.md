# Handoff: LocalAI Archive & File Assistant -> Main LocalAI project

**Snapshot date:** 2026-12-22  
**Current standalone release:** v0.4.2  
**Repository location:** `Projects/LocalAI_ArchiveAssistant/` in `ianbencher-hash/localai`  
**Current deployment model:** standalone Windows utility; not yet integrated into `C:\LocalAI`.

## 1. Purpose and status

The Archive Assistant started as a ChatGPT archive inspection/export adapter and became a local file/archive assistant. It is intentionally kept separate from the main LocalAI launcher while its Windows behaviour and model/API interactions are validated.

The user starts the desired GGUF model manually in KoboldCpp. The assistant calls the existing OpenAI-compatible endpoint, default `http://127.0.0.1:5001/v1`. It must not silently start, stop, unload or switch models. It does not replace Open WebUI or the main LocalAI RAG system.

The current source package and complete historical file export are available in `COMPLETE_PROJECT_EXPORT.zip`. The package includes the public-safe current v0.4.2 source ZIP, prior releases, older handoffs/checklists, test logs, checksums, model-side dependency notes and this handoff.

## 2. Current data flow

```
Selected file / folder / ChatGPT export ZIP
    -> format-specific local extraction
    -> bounded chunks with source locators
    -> SQLite FTS5 index (standalone assistant index)
    -> evidence excerpts + source metadata
    -> local OpenAI-compatible chat-completions API
    -> Markdown answer + JSONL provenance record
```

The assistant's standalone index is lexical FTS5 only. It does not call BGE-M3, dense vectors, hybrid RRF or Qwen reranking. The main LocalAI RAG system remains the intended owner of BGE-M3 and hybrid retrieval. Future integration should reuse its actual interfaces rather than creating a competing embedding store.

## 3. Current v0.4.2 capabilities

- File/folder context-menu entry `Access via Gemma` on supported extensions/directories, installed per-user in HKCU.
- Right-click JSON -> JSONL and JSONL -> JSON converters; structure-preserving and non-overwriting.
- Supported sources: ChatGPT export ZIP with legacy `conversations.json` or split `conversations-NNN.json` parts; generic JSON/JSONL; TXT, Markdown, RST, LOG, CSV, TSV, HTML, XML; DOCX, PPTX, XLSX; EPUB; selectable-text PDF via optional app-local pypdf.
- One-off indexing for supported selected files/folders/archives.
- Gemma/local-model Q&A with retrieved excerpts and provenance.
- `/screen` candidate discovery, schema validation/retry and explicitly labelled FTS5 manual-review fallback.
- `/export` of user-approved screened candidates and `/export-id` by exact ID/title/catalogue position.
- Deterministic exporter reopens the original ChatGPT source and exports exact conversation IDs. It does not reconstruct transcript bodies from model output or retrieved excerpts. TXT/Markdown views and structured JSONL outputs preserve source mapping/message structure and branches.

## 4. Current limits and immediate improvement opportunities

### Search coverage

FTS5 is lexical. Current default screening examines up to 80 retrieval hits, proposes up to 12 distinct conversation candidates and sends at most two short excerpts per candidate. Limits are configurable within application hard caps. One screening query cannot establish completeness. The user's first real archive search returned too few candidate conversations; improve coverage with:

1. A deterministic metadata/title inventory before model screening.
2. Multi-query screening and a union/deduplication stage, with each hit retaining the query that found it.
3. A title-family search mode for series such as `Start Star Wars RPG (1..N)`.
4. Adjustable, bounded result/candidate/evidence counts and a final coverage report.
5. Optional semantic retrieval via the existing main LocalAI RAG integration, preserving FTS5 as a dependable exact-term baseline.

### Automatic continuity chains

Continuity chats are separate records with separate conversation IDs. v0.4.2 does not automatically infer or merge continuation relationships. Implement a `continuity_candidates` report, not a blind transcript merge:

- Collect exact conversation ID, title, create/update timestamps, first/last user and assistant message excerpts, source-member filename and any explicit continuation markers present in the actual export schema.
- Generate candidate links from title suffix sequences, timestamp order, explicit in-chat continuation summaries and referenced project names.
- Record evidence for each edge and a confidence/uncertainty status.
- Preserve each original conversation ID and all individual exports.
- Ask the user to approve or reject candidate chains before creating a combined reading view.
- Never assume a title suffix alone proves continuity, and never treat an automatically generated summary as a verbatim copy of the previous chat.

First inspect the actual export schema for continuation metadata; do not invent a `parent_conversation_id` field or infer unsupported relationships.

## 5. Possible LocalAI integration

Do not copy this project into `C:\LocalAI` blindly. Inspect actual current interfaces first:

- Launcher module manifest schema and invocation mechanism.
- Path resolver, config conventions, logging and state ownership.
- Runtime/compute controller and existing manual KoboldCpp lifecycle policy.
- Current RAG Library Preparation, BGE-M3 embedding/indexing and Hybrid Retrieval public interfaces.
- Existing module examples and PowerShell 5.1 constraints.

Recommended integration shape:

- Keep archive parsing, deterministic export and context-menu handlers in a standalone adapter package.
- Add a thin, separately registered Launcher module/bridge only after interface validation.
- Reuse main LocalAI retrieval services when explicitly requested; do not build a second BGE-M3 service or vector database.
- Keep lexical FTS5 as a small standalone fallback/index for exact IDs, filenames, dates and identifiers.
- Use one shared permission/action layer for right-click, CLI, Firefox and MCP clients.
- The model may suggest actions; deterministic code validates source IDs, paths and permissions, asks for approval, then executes.

Do not change existing launcher configuration, model installs, RAG indexes, Open WebUI state or OMEN Gaming Hub as part of initial integration.

## 6. Firefox direction

Firefox should be a client of the same assistant core, not a second independent assistant or index. A WebExtension could send current page URL/title/content, selected text plus page context, link targets, or a selected image with accessible context. Initial commands: `Ask local assistant`, `Summarise`, `Compare with archive`, `Research this claim`, `Save page to library`. The assistant handles model calls, indexing, provenance and permissions. Respect page access and site terms; no access-control or paywall bypass.

## 7. Module set under consideration

Inactive module names are capability proposals, not implemented features:

- `RouterMode`: deterministic routing/decomposition across tools/models.
- `AdminControl`: capability grants, read/write/network permissions, confirmation policies and audit logs.
- `ApiKeyPassword`: OS-protected credentials for external providers/endpoints.
- `VectorEmbeddings`: semantic retrieval, preferably backed by the existing BGE-M3 pipeline.
- `WebSearchProxy`: search APIs, permitted HTML retrieval, RSS/sitemaps, controlled crawling and source provenance.
- `MCPBridge`: expose narrowly scoped search/read/export tools and optionally consume other MCP servers.
- `MultimodalVision`: image, chart, diagram and rendered-PDF analysis.
- `VoiceRecognition`, `MultimodalAudio`, `TextToSpeech`: transcription, audio understanding and spoken output.
- `ImageGeneration`, `MusicGen`: creative generation through separate model/runtime dependencies.
- `NetworkMultiplayer`: future authenticated LAN access/collaboration; not a prerequisite for local single-user operation.

See `MODULE_ROADMAP.md` in the complete export for the proposed implementation order and permissions.

## 8. Gemma model-side downloads reported by the user

The user reports downloading the Gemma 4 26B-A4B Unsloth MTP drafter (~252 MB) and Gemma multimodal projector (~1.19 GB). They are local files and are not included in the repository. Exact download metadata and unresolved compatibility are in `MODEL_DEPENDENCIES.md` in the complete export.

These are KoboldCpp/model-serving runtime sidecars, not requirements of the Archive Assistant API client. The assistant remains model-server agnostic. Do not assume either file matches the user's `gemma-4-26B-A4B-it.i1-IQ4_XS` GGUF until exact model-family/revision/runtime compatibility has been checked.

## 9. Validation status

The v0.4.2 package's clean-build synthetic suite reports 44 tests passed: 18 archive-adapter, 11 path/default-index/export UX, 5 JSON/JSONL converter and 10 assistant integration tests. A fresh rerun from the sanitized public source package passed 34 tests in unittest discovery and 10/10 standalone integration tests in this session.

Those are synthetic build-environment tests. Actual PowerShell 5.1 registry install/uninstall, the user's live KoboldCpp/Gemma endpoint, the complete real archive, and end-to-end live Windows behaviour remain target-device validation items. Do not promote them to PASS without user evidence.

## 10. Privacy and repository contents

The public export contains application source, release packages and engineering documentation only. It excludes the user's ChatGPT export, conversation transcripts, local assistant SQLite index, search/screen reports from the real account, API secrets, model weights and projectors. The checked-in example config leaves `indexing.default_index_path` blank to avoid publishing the user's local Windows profile path.
