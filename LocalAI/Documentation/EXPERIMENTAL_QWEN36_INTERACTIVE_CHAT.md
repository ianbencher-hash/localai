# Experimental Qwen3.6 interactive chat (baseline workstream)

**Status:** experimental source implementation; target runtime validation not authorized or performed.

## Scope

The interactive chat entry is an additive option in the existing Qwen35Inference module. It reuses the existing RustingStrata 1.8.9 lifecycle state and requires the accepted historical technical smoke evidence to have been reused by the lifecycle. The owned process identity, executable/runtime identity, API health, exact model ID, 4096 context and one-slot contract are revalidated before each count preflight and again immediately before each generation dispatch. It does not start or stop a runtime, load a model, run a technical smoke, alter the runtime registry, or change the existing lifecycle implementation.

The new chat transport uses the local RustingStrata API at http://127.0.0.1:8081. Each request carries the entire ordered conversation history. The count request uses /v1/messages/count_tokens; the generation request uses /v1/chat/completions. The interactive path compares the system prompt and every role/content pair before generation. If the runtime supplies usage.prompt_tokens, it must also match the preflight count; missing or different usage leaves the saved response intact and pauses the conversation for explicit acknowledgement.

The request is rejected before generation unless the input count plus 768 requested output tokens, 384 template-reserve tokens and 192 safety-margin tokens fit the fixed 4096-token context. No prompt truncation or context increase is performed.

## Conversation and lease persistence

User data is stored outside the Git working tree under %LOCALAPPDATA%\LocalAI\Baseline\:
- Conversations/<conversation-id>/conversation.json contains conversation identity, runtime/model declaration, system prompt and status.
- Conversations/<conversation-id>/events.jsonl is an append-only, sequence-checked, SHA-256 hash-chained event log containing prepared requests, completed responses, failures and reconciliation events.
- InteractiveLease/active.json records the current interactive generation lane.
- InteractiveLease/events.jsonl records lease admission, one dispatch, request-byte commitment and terminal outcomes.
- InteractiveLease/Archive/ stores preserved unknown-outcome records.

The hash chain detects accidental or unauthorised edits relative to the current log sequence; it is not a cryptographic signature or a security boundary against a local administrator.

## Experimental concurrency boundary

A session-scoped named mutex plus durable request journal serializes only clients in the same interactive Windows logon session that use this LocalAI interactive route. It does not prevent another program from calling RustingStrata directly. It is not the protected First-RC Gateway, HGC, WFP enforcement, or OS-level no-bypass control. The loopback API remains directly reachable by other local programs that know its endpoint.

A lease permits one generation dispatch. Admission is ordered so that a participating client first acquires the session-wide generation mutex and persists the exact lease identity, then writes `RequestPrepared` and changes the conversation to `RequestPending` while it still owns that mutex. The mutex remains owned through the single dispatch and durable terminal outcome. A competing client that observes `RequestPending` must acquire the same mutex before recovery can write any rejection or outcome event; it therefore receives Busy while the original owner is alive and cannot misclassify that request as pre-dispatch rejected. A process that exits after lease acquisition but before request preparation is recovered as an acquired-only, proven-not-dispatched lease. If a process exits after dispatch was entered and no terminal response is durably recorded in the conversation event log, the lease is marked OutcomeUnknown and blocks subsequent participating generation. The only reconciliation in this slice is an explicit acknowledgement that the prior result is unknown and will not be retried. A conversation-side acknowledgement-intent event is flushed to the append-only journal before the global lease is released. Recovery is idempotent across process exit before lease release, after the global acknowledgement event, after the global lease is marked free, and before the conversation's final acknowledgement/status update. A global free state without the matching global no-retry acknowledgement event is not accepted as proof. The original request is never replayed automatically.

A complete response is written to the conversation event log before the lease is released. This allows a later process to recognize durable terminal response evidence after an interrupted cleanup.

## Deliberate exclusions

This baseline slice does not implement RPG state, RAG, Open WebUI, Qwen4, councils, benchmark integration, the protected Gateway/HGC, target qualification, packaging, merge or release. The existing RustingStrataLifecycle.ps1, ExecutionCampaignEngine.ps1, runtime registry, benchmark manifests and queues are intentionally outside the changed-file set.

## Validation

The isolated Windows PowerShell 5.1 GitHub Actions workflow parses the new scripts, validates module path registration, and runs synthetic tests for multi-turn message parity, saved/reopened conversations, event hash-chain tamper detection, exact context-budget boundary, cross-process mutex contention, a deterministic two-process same-ConversationId admission/recovery interleaving, stale-continuation refusal after durable pre-dispatch rejection, pre-dispatch crash recovery and post-dispatch unresolved-outcome recovery with explicit no-retry acknowledgement.

These source/CI checks do not prove target API behavior. Actual Qwen startup, model loading, inference and target validation require a separate explicit authorization.
