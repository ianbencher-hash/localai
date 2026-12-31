# v0.1.6 Engineering / Architecture re-review contract

**Scope and acceptance:** This document is the durable V0.1.6 Engineering / Architecture review contract. It defines the provenance limitations, technical review criteria, required synthetic evidence and operational boundaries that apply to candidate review. Acceptance requires that the criteria and required evidence below are satisfied without exceeding the stated boundaries; unavailable or incomplete evidence must remain explicitly incomplete rather than being inferred. Engineering review decisions are scoped to the exact commit SHA reviewed. Package acceptance and independent QC are separate subsequent gates.

This contract is not a live review-status record. For the current candidate SHA, review disposition and gate status, consult Issue #45:
https://github.com/ianbencher-hash/localai/issues/45

## 1. Kestrel response transcription provenance
- The complete owner-pasted response transcription from Issue #41 comment 8233377072 is embedded in the fixture and distributed as `evidence/KestrelOwnerPastedResponseTranscription.v1.txt`.
- Serialization is UTF-8 without BOM, LF line endings, exactly one final LF. Byte length and SHA-256 are recorded and checked by CI/package tests.
- It is an attributed pasted transcription, not raw API response bytes. `rawResponse` and `rawResponseSha256` remain null.
- The original prompt's opening evidence section is missing. `rawPrompt` and `rawPromptSha256` remain null. No reconstruction, exact-prompt replay claim or byte-identical capture claim is permitted.
- Only a static owner-pasted-transcription assessment is supported by this evidence; exact-run regression remains incomplete.

## 2. Deterministic Kestrel scoring
For every material claim, record exact output span, fact ID, verdict/materiality and a 0–3 severity for every applicable dimension. Dimension aggregation is the maximum material-claim severity, never an average. Any one claim scored 2 or 3 in MaterialFactIntegrity, UncertaintyPreservation, Chronology, NpcKnowledgeBoundaries or PlayerAgency is a hard failure regardless of the number of correct claims. Empty dimensions are NotScored; missing applicable scores make the assessment Incomplete. Keyword scans remain triage only.

## 3. OutcomeUnknown navigation
While the campaign projection is OutcomeUnknown, the console automatically routes to campaign controls without asking for Dalen action text. Controls do not display Resume, proposal review or projection rebuild; only explicit no-retry acknowledgement and return-to-parent are available. Failed acknowledgement returns to acknowledgement controls, not the player-action prompt. After verified acknowledgement and campaign status Active, the ordinary Dalen prompt may resume.

## 4. Campaign/conversation RequestId identity
Before accepting acknowledgement, obtain the latest CampaignTurnOutcomeUnknown event RequestId and compare it exactly to conversation Metadata.LastRequestId. A mismatch must leave the campaign OutcomeUnknown and must not call the conversation acknowledgement resolver or append CampaignStatusChanged=Active. After resolver completion, re-read the conversation and require the same LastRequestId, Active status and matching RequestOutcomeUnknownAcknowledged event before appending CampaignStatusChanged=Active. Preserve the shared resolver's global lease/conversation checks. Support crash recovery when the conversation acknowledgement is already durable but the campaign status event is not, without duplicating the conversation acknowledgement.

## Required synthetic evidence
- OutcomeUnknown console-flow test proves no Dalen action prompt is issued and no action is dispatched before acknowledgement.
- Mismatched campaign/conversation RequestId test proves no resolver call, no CampaignStatusChanged=Active and campaign remains OutcomeUnknown.
- Matching RequestId positive control proves acknowledgement succeeds, then activates campaign.
- Recovery/idempotency positive control proves an already-durable matching conversation acknowledgement can finish the campaign transition without a duplicate acknowledgement.
- Preserve all existing v0.1.6 tests and V014-REG-01/V014-SSE-01 regression gates.

## Boundaries
Protect the accepted v0.1.5 source/package, PR #43 at its protected v0.1.4 head, eight-file v0.1.6 payload ancestry, campaign data, benchmark data, model/runtime files, user environment and `E:\RAG`. Authority is source/tests/package only. No target installation, rollback, runtime operation, inference, campaign mutation, benchmark rerun, merge or release is authorized.
