# LocalAI Baseline Workstream: Branch Boundary, Pause, and Resumption

**Document ID:** LOCALAI-BASELINE-BOUNDARY-001  
**Version:** 1.0  
**Date:** 2026-12-29  
**Owner:** Project Manager  
**Status:** Active project-control record  
**Primary work item:** [Issue #35 — Baseline Usable LocalAI: Qwen3.6 chat and minimal RPG slice](https://github.com/ianbencher-hash/localai/issues/35)  
**Companion index:** [PM_STATE.md](PM_STATE.md)

## 1. Why this record exists

The immediate delivery priority changed on 2026-12-29. The project must first deliver a usable local baseline, even if modest and imperfect. Full First-RC completion, extensive recovery engineering, optimization, semantic qualification, and broad benchmark work are no longer allowed to block that first usable product.

This document is the durable cut-line. It records what is paused, the source branch from which baseline implementation is expected to proceed, and the exact state from which First-RC work resumes later. A new continuity chat must read this document and verify all live refs before acting.

## 2. Current baseline objective

Deliver, in order:

1. One usable Qwen3.6 multi-turn chat through the existing RustingStrata route.
2. Persistent conversation and turn records.
3. A small playable RPG vertical slice with save/load and explicit campaign state.
4. Resume broader quality, qualification, and First-RC hardening only after the baseline is useful.

The initial chat target is one model, one persistent server, one request at a time, and the existing 4096-token context tier. No benchmark claim or context optimization is implied.

The RPG minimum is one saved campaign with append-only turn history and explicit chronology, location, inventory, credits, NPC facts/knowledge, and unresolved threads. The player retains control of their character. Model-proposed state changes must be deterministic or user-confirmed; established facts cannot be silently rewritten.

Out of the first baseline: multi-model councils, RAG, broad role routing, model switching, Qwen4, benchmark/campaign execution, matrix runs, sampler optimization, context-tier optimization, semantic qualification, and launcher redesign.

## 3. Qwen runtime facts and baseline selection

**User-reported on 2026-12-29:** Qwen3.6 boots and runs its smoke path under both RustingStrata 1.8.8 and 1.8.9. Both work within the laptop's hardware limits. The user reports better performance from 1.8.9.

Neither version has been properly benchmarked or semantically qualified. The smoke paths establish basic start/completion behavior only; they do not establish model quality, comparative speed under controlled conditions, long-session stability, or a general performance ranking.

Baseline default: **RustingStrata 1.8.9**. Keep 1.8.8 as a possible fallback if a concrete 1.8.9 compatibility or stability issue appears. Do not describe the selection as a benchmark-proven winner. Keep Qwen3.6 separate from the legacy KoboldCpp Workbench. Do not introduce Qwen4 into this baseline.

No E:\RAG read or write is authorized by this workstream.

## 4. Source ancestry and branch cut

### 4.1 Existing candidate source substrate

The baseline implementation must reuse the existing Qwen3.6 source work rather than rebuilding it or altering protected branches.

| Ref | Exact head | Relationship | Status / allowed use |
|---|---|---|---|
| Canonical main | 3a7627d748247f93ec26b1107c5d5a77720d3a93 | Current main at this documentation cut | Documentation/governance anchor. Not the preferred Qwen feature substrate by itself. |
| PR #7, execution-campaign-v0.5-clean-main | 8d164b4fb2d58fef83e7d5c836360f0c6932871d | Based on main@7e4764ae7cb26f31debb9ca440d52af37dd91248 | Accepted at source/CI gate; open and unmerged. Preserve unchanged. |
| PR #8, qwen36-semantic-pilot-readiness-v0.1 | 64e15eebab04608872ad076198a9189541f9000f | Directly based on PR #7 head above | Qwen3.6/RustingStrata source and PowerShell 5.1 CI substrate; open and unmerged. Source/CI acceptance is not target installation, runtime permission, inference, semantic qualification, or merge permission. |

PR #8's executable/test/workflow validation was accepted at source/CI gate. The last documentation-only follow-on is at 64e15e...; the tested executable/test/workflow state is recorded in PR #8's discussion (the validation head was 89e7873abf1674c20df976b6f0329fd51e1074a7, Windows Actions run #116). Recheck the live PR and run before reuse; these are provenance pins, not permission to install or execute.

### 4.2 Baseline implementation branch

**Planned code branch:** baseline-qwen-chat-rpg-2026-12-29  
**Exact intended starting parent:** qwen36-semantic-pilot-readiness-v0.1 at 64e15eebab04608872ad076198a9189541f9000f (PR #8 head above).  
**Planned PR relationship:** a separate child PR stacked on PR #8's branch, not a change to PR #8.

The baseline code branch has **not** been created at this document cut. It is created only after the new Baseline Implementation Owner returns a route proposal and PM resolves the admission-path choice. At branch creation, re-fetch PR #8 and confirm it is still open/unmerged at the exact pin. If the head or ancestry has moved, stop and ask PM to re-pin; do not silently branch from a changed head.

Why PR #8 is the intended source parent: it already contains the Qwen3.6/RustingStrata 1.8.9 route and its exact source/CI preparation, with PR #7 providing its accepted campaign/runtime substrate. The baseline should add a small interactive chat surface and the minimum persistence/RPG functionality without changing the underlying PR #7/#8 implementation. This child branch inherits its parent changes but does not accept, merge, or install them.

Do not base baseline implementation on PR32, PR33, or PR34. Do not modify PR7 or PR8. Do not branch from the protected PR29 First-RC lineage.

### 4.3 Documentation branch

This document and its PM_STATE index entry are delivered separately as a documentation-only child of canonical main at the exact SHA recorded in the documentation PR. This documentation branch is not the baseline implementation branch.

## 5. Pause boundary: First-RC / P6-B / T36

The following work is paused while the baseline is delivered. Pause means no new code, parser session, workflow run, target operation, retry, promotion, or review cycle unless the PM explicitly resumes it. It does not mean that prior work is accepted or cancelled.

| PR | Exact head | Base | State at cut |
|---|---|---|---|
| PR #32, first-rc-pipeline-integration-2026-12-28 | a3e570bc93d191253c00fec23ced7022b6205cda | PR #29 head d4596c0ff8af72c4b917d7da743e894eb2271477 | Open, draft, unmerged; preserve unchanged. |
| PR #33, first-rc-p6b-t36-staging-2026-12-29 | ddbd7b409e7bab10bafca4b99338fc91dedc9d4d | PR #29 head d4596c0ff8af72c4b917d7da743e894eb2271477 | Open, draft, unmerged; disposable validation stage; preserve unchanged. |
| PR #34, first-rc-hgc-nullstring-fix-2026-12-29 | 9686c6329a0cc7f3138eeffee55bbdaa37ae05b8 | PR #33 exact head ddbd7b409e7bab10bafca4b99338fc91dedc9d4d | Open, draft, unmerged; isolated validation branch; preserve unchanged. |

PR #34 cumulative changed paths remain exactly:
- LocalAI/Launcher/Engine/Coordination/HostGenerationCoordinator.ps1
- Tests/FirstRC/Test-ProcessBrokerIntegration.ps1

### 5.1 Exact PR34 resume point

PR34 is **not accepted**. T36 point 1 has not passed. Points 2–16 have not run.

The latest controlling state is PM Decision 78:
- The revised Decision 74 candidate source was accepted for the parser-only gate.
- Candidate: Test-ProcessBrokerIntegration-D74-candidate.ps1
- Candidate SHA-256: dc44ab2b95d4ed81fe2250f414863675841e804b11d2dd037467f04d21ecb7cd
- Candidate Git blob SHA-1: e42c4599151526a9b7da0fb1befe54e1effba611
- Size: 119,052 bytes; 1,320 LF-terminated lines.
- Decision 75/78 authorizes one isolated, parser-only session in a disposable Windows PowerShell 5.1 Desktop environment. It must parse the complete outer harness, extract the one generated worker from its AST without executing the harness, parse that exact worker separately, and verify hashes remain unchanged.
- No harness/worker execution, repository write, commit, PR update, workflow run, runtime action, target workstation use, or inference is permitted in that parser-only session.
- If both parser gates pass, Decision 74's one direct-child commit and one automatically triggered point-1-only PR workflow allowance remain available. Any failure stops for a new PM decision. There is no authorization for a second correction or retry.

**PowerShell VM/environment setup handover pointer:** the handover instructions are at the end of the chat named **“Project Manager Onboarding (7)”**. Reopen that exact section when PR34 is resumed. Do not reconstruct the VM setup from memory or substitute another environment without PM review.

When resumed, the First-RC owner must first verify PR34/PR33/PR32 live pins and retrieve the exact candidate, then follow Decision 75/78 literally. Do not run point 2–16, QC, promotion, merge, or release without new authorization.

## 6. Windows execution strategy: what is and is not needed now

### Baseline coding and regression

The baseline coding work does **not** need the PR34 VM setup before it can start. Use the existing GitHub Actions Windows runner with shell=powershell for repository tests, PowerShell parsing, and synthetic tests. PR #7/#8 already demonstrate the project's Windows PowerShell 5.1 CI route. Add a narrow baseline regression to the baseline PR workflow only if the implementation requires one; do not edit PR34's workflow or broaden the First-RC suite.

### Actual Qwen behavior

GitHub Actions and a parser VM cannot establish actual Qwen model behavior on the user's laptop. A target Qwen server/chat test must use the user's installed model/runtime and hardware, and requires a separate explicit operational authorization. The VM must not be treated as a substitute for the HP OMEN runtime test.

### PR34 parser gate

The disposable Windows PowerShell 5.1 environment remains required for the outstanding Decision 75/78 parser-only gate when First-RC resumes. The VM handover pointer is recorded above. This gate is independent of baseline coding and should not delay it.

## 7. Ownership and workstream separation

- **Project Manager:** owns priority, branch authorization, scope, design decisions, acceptance and resume authorization.
- **Baseline Implementation Owner:** a new, separate implementation chat/assignment for Issue #35. It owns only the baseline branch after PM approves the route proposal. It must not touch PR7/#8 parents or PR32–34.
- **First-RC Implementation Owner:** paused at PR34 Decision 78. It retains the exact PR34 candidate and parser-gate assignment; do not reassign that work into the baseline branch.
- **Project Owner:** approves target runtime/inference activity and later operational gates.

The Baseline Implementation Owner's first return is a short source/route proposal. It must identify:
1. The exact Qwen3.6 lifecycle/startup path and reusable 1.8.9 smoke evidence.
2. How an interactive chat request is admitted, serialized, dispatched, and recorded.
3. Whether the existing protected Gateway can be used with a narrowly scoped target-evidence task, or whether a separate explicitly experimental path is needed. Any experimental path must not claim First-RC no-bypass compliance and must retain single-request serialization, visible state, and no automatic retry after ambiguous outcomes.
4. Minimum chat persistence and the RPG vertical-slice storage design.
5. Exact files/functions to add or reuse, target prerequisites, tests, rollback, and stop conditions.

No source commit, workflow change, installation, runtime start, or inference is authorized merely by this route-proposal assignment.

## 8. Resumption criteria and handoff

Resume broader First-RC implementation only after PM reviews the baseline evidence and issues a separate resume order.

Minimum baseline evidence before that review:
- Qwen3.6 chat works across multiple turns using the selected runtime.
- Conversation transcript and per-turn evidence persist and can be resumed.
- Runtime identity and request/model identity are visible in the records.
- Ambiguous request outcomes do not trigger automatic resend.
- The legacy KoboldCpp launch path remains unchanged and working.
- The minimal RPG save/load and core state ledger work without model-controlled silent state mutation.
- Known limitations and target/runtime evidence are recorded.

When First-RC resumes, start from PR34 9686c6329a0cc7f3138eeffee55bbdaa37ae05b8, PR33 ddbd7b409e7bab10bafca4b99338fc91dedc9d4d, PR32 a3e570bc93d191253c00fec23ced7022b6205cda, and their controlling issue comments. Reverify every live pin. The first step is the already-authorized Decision 75/78 parser-only session using the candidate hash above; only a successful parser gate unlocks the one Decision 74 commit/run allowance. No automatic continuation beyond that gate.

## 9. Document update rules

Update this record whenever the baseline branch is created, the route decision is accepted, target chat is tested, RPG persistence reaches its minimum gate, a PR pin moves, or First-RC is resumed. Keep exact commit/PR/run IDs and distinguish user-reported from independently verified runtime facts.

Do not copy private RPG transcripts, campaign-specific characters/events, credentials, local workspace contents, RAG data, or model assets into this public repository document.
