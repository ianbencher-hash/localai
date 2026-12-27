# PM Decision — Departmental Review Disposition and R1 Admission UX

**Document ID:** `PM-DECISION-2026-12-28-05`  
**Date:** 2026-12-28  
**Owner:** Project Manager  
**Status:** Controlling PM decisions and bounded architecture-correction order. This does not accept PR #18 as final architecture and does not authorize implementation or Executioner work.

## 1. Inputs and exact review identity

This decision reconciles the first two OM-managed review dispatches:

- OM-ORD-001, Design review dispatch: [Issue #5 comment 8133382108](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133382108).
- Design receipt: [Issue #5 comment 8133484489](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133484489).
- Design review: [PR #18 comment 8133552268](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8133552268); [Issue #5 delivery 8133552705](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133552705).
- OM-ORD-002, independent QC dispatch: [Issue #5 comment 8133382555](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133382555).
- QC report: [QC Engineering Architecture Review 2026-12-28](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_REVIEW_2026-12-28.md), branch `qc-source-inventory-2026-12-27`, blob `18a0dd6f3f1ab288c3144efa4a8b78dcd5c6602d`; executive delivery [Issue #5 comment 8133576117](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133576117), PR disposition [PR #18 comment 8133575669](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8133575669).

Both departments reviewed the same exact PR #18 revision:

- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`.
- Head: `engineering-architecture-slate-2026-12-27@f0155615410534980c1d70ddd609df7511bfb6c6`.
- PR #18 was re-fetched after delivery and remains open, draft and unmerged at that exact head, with five changed files.

Accepted product authority remains Design `LOCALAI-PRODUCT-GOALLINE-001`, v0.1.0, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`. It is not amended by this decision.

## 2. PM disposition of the architecture package

**PR #18 is returned for correction. It is not accepted as final architecture.** Design's product/UX recommendations and QC's independent evidence challenge are accepted as inputs to PM decisions. QC's return-for-correction disposition is sustained.

The positive findings remain useful but are bounded to architecture-document and repository-source evidence: the five-workspace/shared-service model; separate capability-state dimensions; the 46 capability and 70 requirement ID sets; route-family counts and Qwen35Inference action mapping; the core processor transaction invariants; and immutable plan/attempt/evidence lineage. They do not establish P6 execution, target behavior, installation, runtime operation or qualification.

## 3. PM decisions on Design's requested product/UX matters

### 3.1 Five workspaces and capability states

Retain the five-workspace architecture and the existing stable identity for each workspace. Retain distinct dimensions for implementation, operational availability, permission, qualification, use eligibility, roadmap and functional disposition. No universal `Ready` field may erase those distinctions.

Approve **Tools** as the visible R1 workspace label in place of **Other**, while retaining **Other** as the stable workspace identity and the name in accepted Design v0.1. This is a display-label alias only. It does not create a sixth workspace or authorize editing/replacing the accepted Design artifact. A subtitle such as “Benchmarks, diagnostics and system utilities” is appropriate to make the destination's purpose clear.

For a not-yet-delivered workspace, either show an honest read-only purpose/roadmap overview or omit it from actionable navigation. Do not display fake working controls or a dead-end blank screen.

### 3.2 Busy policy for R1

Ratify **fail-fast Busy admission for R1; no hidden request queue**.

When the host generation lane is occupied, a new request must be rejected before model/runtime generation dispatch. The client must make clear that the request was not started, preserve the user's text, identify the broad reason (another interactive operation, benchmark ownership, or another explicit admission condition), and permit an explicit user-initiated retry when admission is available. Do not silently queue, drop, auto-submit after reconnect, or create a misleading empty assistant response.

An already admitted generation operation and an incoming benchmark operation must never overlap. Existing work must finish or be safely cancelled and release its admission lease before benchmark ownership begins. The detailed arbitration contract remains Engineering's responsibility and must be testable.

A transient Busy state is distinct from a durable Blocked recovery state. Busy does not imply settings repair. A durable recovery blocker must explain that generation is paused and present only an authorized recovery route; it must not be framed as ordinary retry/setup.

### 3.3 Open WebUI and supported direct chat

The actual Open WebUI generation-request path must be admitted through HGC or a demonstrably equivalent common boundary. Launching Open WebUI, starting it through a wrapper, or documenting an intended route is not proof.

Until actual transport-boundary admission is demonstrated, Open WebUI direct-runtime generation is **not a qualified supported LocalAI route** and must not be presented as protected or Ready. The architecture must prevent an unsupported direct-runtime bypass from being treated as a supported LocalAI path.

Preserve a supported first-class direct single-model chat route in LocalAI's AI Assistant workspace through the same common host admission mechanism. No alternate model, runtime, port, client or wrapper may be used to evade host-wide admission.

Final architecture acceptance requires an explicit supported-path decision plus QC evidence at the real request/transport boundary: normal InteractiveRequest admission, no benchmark processor-policy writes for ordinary chat, Busy/rejection before generation while a BenchmarkSession or unresolved recovery blocker is active, and no path to direct runtime generation that bypasses HGC. If Open WebUI cannot meet this requirement, the unsupported route must be prevented and the supported AI Assistant direct-chat alternative must remain.

### 3.4 State resolver and retry identity

Engineering must define a deterministic, action-specific headline-state resolver. It must present the controlling reason for the requested action without collapsing underlying dimensions or allowing qualification to override permission, setup, Busy or Blocked conditions. Every user-visible state must answer: what happened, what is affected, what remains possible, and the next safe action.

Engineering must also define request identity and duplicate suppression for timeout/reconnect. A transport retry after uncertain delivery must not cause duplicate generation. The contract must distinguish an unadmitted Busy request from a request whose generation may already have started, preserve the request text, and require explicit user intent before retrying an admission-rejected request. The exact identifiers and status protocol are architecture deliverables, not assumed behavior.

## 4. QC findings and required Engineering corrections

Engineering owns the corrections to its five PR #18 artifacts. The following findings must be addressed explicitly, with exact source and document revision identities.

| QC finding | PM direction |
|---|---|
| **ARCH-01 — capability/requirement traceability (BLOCKING)** | Reconcile every forward and reverse mapping against the exact accepted Design v0.1 requirement source. QC found 18 forward-only links and 15 reverse-only links after excluding four explicitly cross-cutting wildcard requirements, despite equal aggregate link counts. Do not blindly assume either side is correct. Produce a complete set reconciliation, document the treatment of wildcard requirements, and make the final capability and requirement registers mutually consistent. Include a reproducible validation/check result. |
| **ARCH-02 — RPG roadmap (BLOCKING)** | Normalize CAP-RPG-01 through CAP-RPG-04 to **Later release**, not Deferred, while keeping them outside R1. Expected normalized counts after correction: 29 First release, 10 Later release, 5 Deferred, 2 Future possibility. Reconcile crosswalk and rolling slate; do not modify accepted Design v0.1. |
| **ARCH-03 — process-launched benchmarks (BLOCKING for P6-B)** | GT-08 and GT-09 must use a first-class typed process-launch operation or an equally explicit boundary-controlled adapter. Define fail-before-process-start ordering, process-start identity and evidence linking executable/workload/origin/plan/job or qualification unit/AttemptId, exit and captured output. Add observable negative-test oracles proving zero benchmark process starts whenever admission, policy, ownership or recovery prerequisites fail, alongside zero HTTP dispatch where applicable. |
| **ARCH-04 — P6-A ACL and owner-thread lifecycle (CONCERN; future P6-A gate)** | Make Global Mutex and protected ProgramData journal provisioning explicit, or fully specify an alternative. Define creation versus opening of an existing named object and verification of its actual DACL; a restrictive constructor argument is not proof that a pre-existing object has the required ACL. Define the supported Windows PowerShell 5.1/.NET API path, owner-thread acquisition/release lifecycle, abandoned ownership and recovery behavior. Retain the existing lock/journal/restore invariants. These remain future test/verification gates, not target tests authorized now. |
| **ARCH-05 — Open WebUI admission (NOT DEMONSTRABLE; hard P6-B gate)** | Incorporate §3.3's conditional supported-route direction and specify exactly what the future QC proof must observe at the actual transport boundary. Keep this gate unresolved until demonstrated; documentation alone cannot pass it. |
| **ARCH-06 — stale Qwen action-map text (CONCERN)** | Correct Route Inventory §10.4 so it no longer says the Qwen35Inference action map remains outstanding when the completed 25-action mapping is in §10.5. Preserve the stated scan limitations. |

Engineering should preserve the architecture elements QC passed and the stated boundaries of the 58-file static source scan. Do not expand the scan or claim dynamic, Open WebUI, arbitrary-script, target or runtime coverage without new evidence that actually reaches those levels.

## 5. Ownership and next review sequence

- **Engineering:** submit a corrected, documentation-only revision of PR #18 addressing §§3–4. Keep the PR draft. Report exact head, changed paths, commit(s) and resulting blob identities. Do not modify the accepted Design v0.1 source.
- **Order Manager:** register and dispatch the bounded correction assignment as a new tracked order, pin the exact current Engineering head and source baseline, track dependencies/receipts, and ensure Design/QC review requests are not issued against a stale revision.
- **Design:** after the corrected head arrives, perform a scoped delta review of the UX/state/Busy/Open WebUI/Tools portions affected by this decision. Do not repeat unaffected review work or modify accepted Design v0.1.
- **QC:** after the corrected head arrives, perform a separate exact-head delta/full-affected-area review of ARCH-01 through ARCH-06. Independently recheck the mapping reconciliation and process-launch boundary/test oracles. P6-B remains dependent on independently verified P6-A.

PM will independently review the corrected package and both departmental follow-ups before deciding whether the architecture is acceptable. No department may convert a recommendation, review pass or complete correction checklist into implementation authorization.

## 6. Authorization boundary

This decision authorizes **architecture-document correction only** within PR #18. It does not authorize code, PowerShell/BAT, configuration, installer or test-harness implementation; target/workstation operations; Windows power-setting changes; P6 test execution against the target; model/runtime preparation or launch; inference, qualification, queue or benchmark activity; state migration/reset; changes to the Prepared 72-job campaign, RAG corpus/index or `E:\RAG`; PR merge; release; or any Executioner work.

PR #18 remains open, draft and unmerged. No Executioner package is authorized. P6-A implementation must receive a separate future PM order and independent verification before any P6-B implementation order. The Open WebUI gate, traceability integrity and process-launch contract remain required architecture acceptance conditions.
