# Archive Assistant capability roadmap

The module names below are proposed capabilities. None of the inactive modules should be assumed to exist in v0.4.2.

## Foundation before expansion

| Module | Responsibility | Minimum safe interface |
|---|---|---|
| RouterMode | Classify intent and select tools/models; decompose compound jobs | Typed task plan, bounded tool registry, no direct arbitrary execution |
| AdminControl | Permission policy and user approval | Read/write/network scopes, explicit confirmation tiers, audit trail |
| ApiKeyPassword | Store provider/endpoint secrets | DPAPI or Windows Credential Manager; never log secrets |

## Knowledge and research

| Module | Responsibility | Main use |
|---|---|---|
| VectorEmbeddings | Semantic retrieval | Connect to existing BGE-M3 / hybrid RAG interfaces; avoid a second vector store |
| WebSearchProxy | Web search and permitted page retrieval | Search, HTML-to-Markdown, RSS/sitemap, bounded crawl and provenance |
| MCPBridge | Expose/consume named tools | Narrow search/read/export tools with explicit roots and permissions |

## Multimodal and creative capabilities

| Module | Responsibility | Main use |
|---|---|---|
| MultimodalVision | Understand images, charts, diagrams and rendered PDF pages | Screenshots, graphs, maps, scanned visual content |
| VoiceRecognition | Speech-to-text | Voice commands, transcription and dictation |
| MultimodalAudio | Audio understanding beyond transcript text | Sound events, music/audio content, timestamps; ASR may be one input stage |
| TextToSpeech | Text-to-speech | Spoken answers, document narration and summaries |
| ImageGeneration | Generate images | Illustrations, diagrams, concept art and other original visuals |
| MusicGen | Generate music/audio | Original ambience, soundscapes and musical sketches |

## Network access

| Module | Responsibility | Main use |
|---|---|---|
| NetworkMultiplayer | Authenticated LAN access/collaboration | Access from another local device or a shared local assistant instance |

NetworkMultiplayer should not be interpreted as distributed inference unless that is separately designed and benchmarked. LAN access should be off by default, authenticated, and scoped to explicit operations.

## Suggested implementation sequence

1. Stabilise the current core: validate Windows context menu, exact-ID export, source immutability, search coverage and continuity-candidate design.
2. Define common tool contracts: input/output schemas, errors, source provenance, resource requirements, capabilities and permission scopes.
3. AdminControl + RouterMode: deterministic policy engine first; model can propose plans but application validates tools and parameters.
4. VectorEmbeddings: integrate with current LocalAI BGE-M3/hybrid retrieval rather than duplicating it. Keep local FTS5 available for exact identifiers.
5. WebSearchProxy: add source discovery, page retrieval, date/provenance preservation, counter-evidence search, allowlists, SSRF/private-network protection, redirects and bounded crawling.
6. Firefox WebExtension: a thin UI client to the same local service; selected page/text/link/image context is sent to existing operations.
7. MCPBridge: expose narrow capabilities; no unrestricted filesystem server and no public tunnel by default.
8. Vision and audio: introduce one on-demand backend at a time; render PDF pages or sample video frames rather than feeding multi-GB media directly to a model.
9. TTS and creative generation: independent backend adapters for speech, image and music generation.
10. Network access last: only after permissions, authentication, logging and data boundaries are tested.

## Common module contract

Every module should declare module ID/version/state; supported input types and schema; output schema, provenance and errors; dependencies; permission scopes; resource profile; cancellation/cleanup; and synthetic plus end-to-end tests.

## Resource policy for this machine

Use on-demand module activation. Do not leave multiple large models loaded concurrently. Respect the user's 8 GB VRAM / 16 GB RAM machine, CPU thermal constraints and preference for manually started model processes. The router must not silently change model load state. Model files, projectors, vector databases and indexes stay outside Git.
