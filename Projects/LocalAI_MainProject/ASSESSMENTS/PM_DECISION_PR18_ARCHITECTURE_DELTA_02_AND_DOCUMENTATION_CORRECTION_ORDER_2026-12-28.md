# PM Decision — PR #18 Architecture Delta 02 and Documentation Correction Order

**Document ID:** `PM-DECISION-2026-12-28-06`  
**Date:** 2026-12-28  
**Owner:** Project Manager  
**Status:** Controlling bounded architecture-document correction order. PR #18 is not accepted as final architecture. No implementation, testing, target operation or Executioner authorization.

## 1. Authority and exact review basis

This decision follows PM Decision `PM-DECISION-2026-12-28-05` (blob `eb5e5a7505bacc54c0fc6a71695554af272b8c31`) and the OM-managed delta reviews:

- **OM-ORD-004 / OM-TRACK-005 — Design:** dispatch Issue #5 comment [8134145990](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8134145990); completed report Issue #5 comment [8134322632](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8134322632); PR notice [8134323094](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8134323094).
- **OM-ORD-005 / OM-TRACK-006 — independent QC:** dispatch Issue #5 comment [8134146529](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8134146529); completed report Issue #5 comment [8134378424](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8134378424).
- Full QC artifact: `QC_ENGINEERING_ARCHITECTURE_DELTA_REVIEW_2026-12-28.md`, branch `qc-source-inventory-2026-12-27`, blob `1a87023a90fc53eb7e0c13ed49613fefa0931a14`.

Both departments reviewed the same exact PR #18 revision:
- Branch: `engineering-architecture-slate-2026-12-27`.
- Head: `be212e8d5d3183755f76da70a6f77037dbafb50c`.
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`.
- Exactly five Markdown files; PR remains open, draft and unmerged.

Five pinned Engineering blobs at that reviewed head:
- Crosswalk: `fdd77fca2a226c143161a19843e7ce65c099d6c5`.
- Route inventory: `9b6af7426f4e588f1a552e8a464f63d3c0a9dff8`.
- Host generation/processor-policy ADR: `2d5d3bde2d49555c451301c23679ffae53d641bd`.
- P6-A/P6-B specification: `0bf1e9e27ba4996f3200d3dd12e0ab618c686030`.
- Engineering rolling slate: `b540b1d8068e30574da5547b438e1447379f2384`.

Accepted Design baseline remains unchanged: `LOCALAI-PRODUCT-GOALLINE-001` v0.1.0, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`.

## 2. PM disposition of completed delta reviews

**Design:** accepted as a focused UX/product review. Its conclusion is sustained: Tools/Other alias is consistent; independent state dimensions and conditional Open WebUI architecture are sound; the accepted five-workspace baseline must not be reopened. The four identified interaction/presentation clarifications in §3 are adopted.

**QC:** accepted as an independent source/document and test-contract challenge. Its results are adopted:
- ARCH-01 traceability: PASS at exact source-document level.
- ARCH-02 RPG roadmap: PASS.
- ARCH-03 GT-08/GT-09 process boundary: materially corrected; remaining implementation/test-contract conditions listed in §4.
- ARCH-04 Mutex/ACL: PARTIAL; bounded create/open and owner-enrollment refinements remain.
- ARCH-05 Open WebUI: correct conditional safeguard; actual request-boundary mediation or verified prevention remains a hard future P6-B acceptance gate.
- ARCH-06 Qwen action map: PASS.

QC's 30 P6-A and 34 P6-B contracts are useful broad proposed suites, but are not yet complete against the PM05 request lifecycle, factory-ownership and child-process termination requirements. None was executed.

The corrected mapping set and RPG normalization are accepted as architecture-document corrections at this review stage. They are not a general final architecture acceptance. PR #18 remains unaccepted as a complete architecture package until the refinements and future gates below are satisfied and independently reviewed.

## 3. Required user-facing interaction clarifications

Engineering must make these normative contracts clear and consistent across the Crosswalk, ADR, P6 specifications and any affected route/slate summaries.

### 3.1 Two-stage action eligibility before Busy

The current state resolver lists Busy before some durable/unavailable/manual-only conditions while also saying Busy applies only to an otherwise-valid generation. Make the contract explicitly two-stage:

1. Resolve whether the *requested action* is intrinsically eligible before host admission: permission; unknown/integrity/health and durable recovery blockers; implementation/route support; disabled state; unavailable/deferred state; known setup prerequisites; and the exact requested manual-versus-automatic qualification eligibility.
2. Only if that requested action would otherwise be executable, check host generation admission. Return transient Busy if the host lane is occupied.

A benchmark lease must not mask an unrelated missing setup prerequisite, unsupported route, permission denial or unqualified automatic-routing action. Do not collapse the underlying capability dimensions. Preserve the existing precedence and fail-closed semantics for permission, integrity, durable Blocked and action-ineligibility conditions. A Busy result means the requested action was otherwise admissible but not sent because the host lane was occupied.

Qualification presentation remains scope-bound. Do not show a global “Qualified” status; identify the task/role and exact model/runtime/profile/context envelope. “Manual use only” must make clear that permitted manual use remains possible while automatic routing is not qualified.

### 3.2 Explicit retry versus duplicate replay

Preserve a stable `RequestId` for the same user intent and unchanged payload, but distinguish a new user-authorized retry from transport replay:

- The same `RequestId + AdmissionAttemptId` replay is idempotently reconciled; it must not produce another dispatch.
- An explicit user Retry after an admission rejection creates a new `AdmissionAttemptId` under the same `RequestId` and unchanged payload.
- A changed payload is a new `RequestId`.
- Busy records an admission attempt but has no `DispatchId`; it must prove zero generation dispatch and zero process starts.
- A DispatchId is created only for the actual admitted handoff. A possibly-started handoff whose result is lost becomes `OutcomeUnknown`, reconciled against the same DispatchId. Do not issue another dispatch unless evidence proves no prior handoff and the user explicitly retries.

### 3.3 OutcomeUnknown and Busy presentation

Define distinct user-facing messages and actions:

- **Busy:** tell the user the request was not sent; preserve the exact prompt in the originating composer/draft; say the host-wide generation lane is occupied and explicit retry is available after it is released. Do not expose internal lease/campaign details. Do not imply unrelated non-generation parts of the application are blocked.
- **OutcomeUnknown:** tell the user the request may already have been sent and its outcome is being reconciled using the same DispatchId. It is not an ordinary retryable failure. Clearly instruct the user not to submit the same request again while reconciliation is unresolved. The UI must not display a normal Retry action that can create another dispatch.

### 3.4 Open WebUI fallback and availability distinction

Maintain PM05's conditional support boundary. If Open WebUI remains visible or launchable:
- distinguish the external application's own availability from whether its direct-runtime integration is a protected/supported LocalAI route;
- do not describe the whole external application as unavailable merely because its protected LocalAI route is unsupported;
- do not leave an Open WebUI tile/action that implies a supported LocalAI direct-chat route where none exists;
- explain the unsupported/unprotected integration clearly and present a direct supported alternative: **Open AI Assistant** for LocalAI single-model chat through common HGC InteractiveRequest admission.

If actual Open WebUI generation requests are later proven HGC-mediated, that route still requires future QC review at the true transport boundary. Startup wrapper, process launch, health check or port check remains insufficient.

## 4. P6-A/P6-B contract and test-suite refinements

### 4.1 ARCH-04 — deterministic Mutex create/open algorithm and owner enrollment

The current ADR/P6 text correctly states that a security descriptor supplied to the .NET Framework Mutex constructor is ignored for an existing object and describes limited-rights OpenExisting. It does not yet fully define the exact exception transition and its negative cases.

Engineering must define one deterministic algorithm, or an equivalently rigorous branch-complete flow, for Windows PowerShell 5.1 / .NET Framework 4.8:

- Distinguish the documented missing-object result from access denial when attempting to open an existing name.
- If the secured Mutex constructor is called and encounters an already-existing secured Mutex for which the caller lacks `MutexRights.FullControl`, explicitly handle its `UnauthorizedAccessException` as the existing-object access branch; attempt `OpenExisting(name, Synchronize | Modify | ReadPermissions)` only.
- Verify the actual owner and complete relevant DACL after that limited-rights open. A successful open is not proof of a trusted ACL.
- If the limited-rights open fails, permission inspection is denied, owner/DACL mismatches, or any branch is uncertain, fail closed. Do not retry with broader rights, silently repair the DACL, acquire/use the object, read a final baseline, write policy or dispatch generation.
- Address the create/open race in which another process creates the object between an initial missing-object check and secured creation.
- Keep creation ACL readback and existing-object ACL verification distinct.

Specify where the pre-enrolled owner SID and approved-principal record lives, how it is provisioned, and how its integrity/ACL is verified before Mutex creation. It must not be electable or writable by the first arbitrary process. Either show it is protected by the same verified ProgramData security policy or define an equally strong protected provisioning source. Add a tamper/unauthorized-write negative test before Mutex creation.

**Test changes:** extend P6A-T26 to inject the exact secured-constructor `UnauthorizedAccessException` branch, limited-rights OpenExisting, real owner/DACL readback and hostile-descriptor rejection, proving no lease/policy/generation on failure. Extend P6A-T25/T29 (or add a case) to verify owner-enrollment integrity/tamper resistance before object creation. Keep these as proposed tests only.

### 4.2 ARCH-03 — internal ProcessFactory ownership and child-owner crash

The typed `DispatchBenchmarkProcess` contract remains accepted in principle. Clarify:
- the production ProcessFactory is owned/registered inside HGC/P6-B; route callers cannot supply an arbitrary delegate or bypass the boundary;
- only an internal controlled injection seam can substitute a spy/fake in tests;
- an explicit negative test proves an unregistered caller-supplied factory cannot start a process before admission;
- P6B-T31/T33 enumerate every negative class in §4.5.1, including owner/thread/lease invalidity, recovery-blocked state, working-directory mismatch and environment identity mismatch, rather than referring to an incomplete shorter list;
- P6B-T34 includes abrupt coordinator/owner-process termination while its inference child remains active. The durable journal must continue to block all host generation. The recovery contract must discover/contain or safely stop the exact surviving child using process creation identity/ownership evidence, persist outcome evidence, and prevent restoration or new LocalAI generation until the child and attempt are reconciled. Never kill by process name or PID alone.

Add a test contract for every case above; no actual process or test harness may be created or run under this order.

### 4.3 ARCH-05 — Open WebUI test alternatives

Expand P6B-T19 with two explicit alternative pass conditions:
1. If a supported Open WebUI integration is selected, observe each completion at the actual transport boundary with InteractiveRequest admission; during BenchmarkSession or unresolved recovery, reject before generation dispatch, and verify ordinary Open WebUI chat makes no benchmark processor-policy writes.
2. If direct Open WebUI LocalAI generation remains unsupported, verify the supported product configuration effectively prevents that path from reaching the direct runtime endpoint, and independently verify AI Assistant direct chat still reaches generation only through HGC.

A launcher-only/status-string test or documentation assertion cannot pass T19.

### 4.4 PM05 request lifecycle test coverage

Add a dedicated P6-B test contract (or a clearly identified equivalent expansion) covering:
- exact prompt/payload/hash preservation after Busy;
- stable RequestId and unchanged payload across an explicit retry;
- unique AdmissionAttemptId for each Busy and explicit retry attempt;
- same RequestId + same AdmissionAttemptId replay is idempotently reconciled;
- Busy has no DispatchId and zero actual HTTP generation dispatch/process starts;
- same RequestId/payload duplicate suppression;
- changed payload produces a new RequestId;
- OutcomeUnknown reconciles the same DispatchId and cannot blindly resend;
- no second dispatch without proof of no first handoff and explicit user retry.

Use counters/observation at actual HTTP and process boundaries. These remain proposed test contracts, not test execution.

## 5. Documentation-coherence corrections

Make the following narrow corrections within the same documentation-only submission:

1. **Engineering slate §16.7 self-blob placeholder:** do not insert the slate's own current content-derived blob SHA into itself. Replace the placeholder with a non-self-referential note, for example: “This document's own blob identity is resolved from the containing Git tree; the exact blob SHA is recorded externally by the PR/OM/PM revision pin.” Keep the actual current blob `b540b1d8068e30574da5547b438e1447379f2384` in external PR/OM/PM tracking records.
2. **Engineering slate §16.8 stale pending language:** state that Engineering submission/publication and OM exact-head pin plus OM-TRACK-005/006 dispatch are complete at head `be212e8d5d3183755f76da70a6f77037dbafb50c`; Design and QC delta reports are now delivered; the remaining state is Engineering corrections under this decision, subsequent QC/targeted Design verification as required, and PM final architecture acceptance. Preserve the strict stop boundary.
3. **P6 section order:** move the complete §10 Generation-transport call-site integration baseline before §11 PM Decision 05 contracts. Keep section numbers and cross-references intact; no substantive changes to either block.
4. Reconcile any remaining summaries of P6 test totals so the current total and test IDs are consistent after the added/extended cases.

## 6. Owner responsibilities and subsequent gates

**Order Manager:** register this as a new bounded Engineering correction order (next order ID), pin this PM decision and exact source head/base/blob identities, and obtain Engineering's receipt before edits. Track the final five-file blob identities, delivery evidence, and PR head. Do not allow QC/Design to review a moving revision.

**Engineering:** make one coherent documentation-only correction on the existing PR #18 branch. Keep the PR draft, open and unmerged. Report exact head/base, five final blobs, changed paths/diff scope, updated test IDs/counts, explicit branch/exception decisions, and remaining unknowns. Stop for OM/PM review.

**QC:** after Engineering submits and OM pins the new head, perform an exact-head delta review of the P6-A/ P6-B additions, Mutex create/open/owner-enrollment contract, process factory/child-owner-crash behavior, T19 alternatives, request lifecycle tests and all documentation-coherence corrections. Reconfirm ARCH-01/02/06 remain unchanged where relevant. QC does not execute tests or target operations under this order.

**Design:** after Engineering submits and OM pins the new head, perform a narrow UX delta confirmation of §§3.1–3.4 only. The earlier Design report remains applicable to the reviewed head and must not be silently treated as approval of later edits.

**PM:** independently review the new exact revision and all required reports. Only PM may decide final architecture acceptance and authorize a later implementation phase.

## 7. Authorization and stop boundary

This order authorizes **architecture-document and proposed test-contract corrections only** in the five existing PR #18 Markdown files.

It does not authorize:
- source-code, PowerShell/BAT, configuration, installer, launcher or test-harness implementation;
- executing P6-A/P6-B tests, constructing/running a harness, or validating tests against the user's workstation;
- creating, starting, stopping or inspecting model/runtime/inference/process workloads on the target;
- Windows power-setting operations or ProgramData/Mutex provisioning on the target;
- API requests, inference, smoke, qualification, benchmark, queue or campaign execution;
- modification of the prepared 72-job campaign, RAG corpus/index or `E:\RAG`;
- state migration/reset, PR merge, release or any Executioner work.

PR #18 must remain open, draft and unmerged. P6-A implementation requires a separate future PM order and independent verification before any P6-B implementation order. The actual Open WebUI request-boundary proof/prevention remains a hard P6-B acceptance gate. No review pass, document correction, proposed test or CI result substitutes for target evidence or PM authorization.
