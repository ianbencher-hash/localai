QWEN3.6 RPG DEMONSTRATOR INTERACTION FIDELITY KIT — VERSION 0.1.5
=====================================================================

This separate source/package update fixes immediate Dalen continuation, exact
/menu and /back/0 navigation, truthful completion telemetry, and duplicate
location output. It adds closed-world Kestrel evaluation evidence. Its own
Tools\RpgResponseBudgetV015 transaction namespace is isolated from prior
package histories and PR #43.

Exactly seven allowlisted Qwen35Inference module files are included. V014-REG-01
sampler provenance and V014-SSE-01 stream completeness remain regression gates.

Kestrel response transcription
------------------------------
The complete owner-pasted Qwen response transcription from Project Owner
comment 8233377072 is included as evidence/KestrelOwnerPastedResponseTranscription.v1.txt
and embedded in the versioned fixture. It is UTF-8 without BOM, LF line
endings and one final LF; its exact serialized byte count and SHA-256 are
recorded in the fixture. This is an attributed text transcription, not raw
API response bytes. The original prompt's opening evidence section is missing.
rawPrompt/rawPromptSha256 and rawResponse/rawResponseSha256 therefore remain
null. The reported conversation ID, 65,536 context and 1,701 input tokens are
owner-reported metadata. The static text can be assessed against the fact
ledger, but it is not a reproducible exact-prompt run. The historical
19 December multi-model PipelineRunner run is not substituted.

Evaluation aggregation
----------------------
Each material claim receives 0–3 severity for every applicable dimension.
The dimension score is the maximum applicable material-claim severity, never
an average. Any one material claim scored 2 or 3 in MaterialFactIntegrity,
UncertaintyPreservation, Chronology, NpcKnowledgeBoundaries or PlayerAgency is
a hard failure that cannot be diluted by correct claims. Empty dimensions are
NotScored; missing applicable scores make the assessment Incomplete.

Source/package work only. No target installation or rollback is authorized.
Included installer and rollback are for a later separately authorized
operation. They touch only seven allowlisted Qwen module files under a
dedicated Tools\RpgResponseBudgetV015 transaction/backups/staging namespace;
no runtime start, model load, setting change, campaign/conversation mutation
or RAG access is performed.

Manifest and receipt bind seven payloads and six support files. SHA-256
proves byte consistency, not publisher authenticity.
