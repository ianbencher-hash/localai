# LocalAI Project Continuity Index

**Status:** Current entry point for LocalAI PM, continuity and review sessions.  
**Last reconciled:** 2026-12-28.  
**Repository:** [ianbencher-hash/localai](https://github.com/ianbencher-hash/localai).  
**Current document branch:** `project-continuity-context-2026-12-26`, carried by [PR #9](https://github.com/ianbencher-hash/localai/pull/9). Resolve its live HEAD before acting; the branch head changes whenever PM_STATE is updated.  
**Ownership:** Project Manager.

## 1. Purpose

This index is the map into the project's records. It exists because the project accumulated several different kinds of continuity material across multiple chats, implementation attempts and GitHub branches. Those records serve different purposes and must not be collapsed into one giant, ambiguous status document.

This file does **not** replace the rolling PM record, the stable architecture record, the Executioner's implementation handover or GitHub's live evidence. It explains how they fit together and where the current authority lives.

## 2. Required reading and verification order

Every new PM, project-assistance, continuity or review session must follow this sequence:

1. Read [PM_STATE.md](./PM_STATE.md) first. It is the rolling operational record: current status, decisions, orders, acceptance, risks and next action.
2. Read [CONTINUITY_CONTEXT.md](./CONTINUITY_CONTEXT.md) second. It preserves durable architecture, rationale, long-lived requirements and historical provenance. It is not the live status ledger.
3. Read this index third when establishing the document map, ownership, source hierarchy and handoff protocol. This index does not outrank either PM record.
4. Read the current [Executioner state record](https://github.com/ianbencher-hash/localai/blob/executioner-state-continuity/EXECUTIONER_STATE.md) from the Executioner-owned branch. Do not edit it from the PM role.
5. Verify live GitHub state before making a decision: `main`, the PM-document branch/PR, relevant feature PRs and branch heads, Issue #5's latest comments, changed files, exact source identities, workflow runs and artifact identities where relevant.
6. Reconcile that evidence with the user's latest explicit decisions and target-machine evidence. Then state what is confirmed, user-reported, inferred, planned, untested or superseded.

A previous chat's final response, memory summary or handover is a locator for this procedure, never an authority substitute.

**Do not inherit the final message of a previous chat as authority.** A handover summary is a locator and a lead for verification, not a replacement for the source records.

## 3. Document map and ownership

| Record | Owner | Purpose | How to treat it |
|---|---|---|---|
| **PROJECT_CONTINUITY_INDEX.md** (this file) | PM | Document map, ownership, authority hierarchy and handoff rules. | Read third, after PM_STATE and CONTINUITY_CONTEXT. Keep it concise and update it when document locations, ownership or protocol change. |
| [PM_STATE.md](./PM_STATE.md) | PM | Rolling operational status, current PM orders, decisions, acceptance, risks and next action. | Read first. Update after every materially relevant PM decision or response. Do not use old embedded snapshots as current when a newer checkpoint supersedes them. |
| [INITIAL_POST_INSTALLATION_AND_BENCHMARK_ASSESSMENT_2026-12-27.md](./ASSESSMENTS/INITIAL_POST_INSTALLATION_AND_BENCHMARK_ASSESSMENT_2026-12-27.md) | PM assessment for Quality Control | Preliminary post-installation evidence, user-reported run details, provisional defect register, benchmark archive intake and handoff route. | Read for the 2026-12-27 QC review. Findings and redesign/priority directions remain provisional; no implementation is authorized. |
| [POST_ARCHIVE_INTAKE_PM_ASSESSMENT_2026-12-27.md](./ASSESSMENTS/POST_ARCHIVE_INTAKE_PM_ASSESSMENT_2026-12-27.md) | PM assessment for Quality Control | PM interpretation of benchmark archive inventory, run-integrity findings, corrected pipeline interpretation and updated QC handoff. | Read alongside the original assessment and private archive evidence; it does not approve implementation. |
| [QC_SOURCE_RECOVERY_01_PM_COVERAGE_REVIEW_2026-12-27.md](./ASSESSMENTS/QC_SOURCE_RECOVERY_01_PM_COVERAGE_REVIEW_2026-12-27.md) | PM review of QC evidence | Assesses QC Source Recovery 01 coverage, corrects prior scene/profile interpretations, records processor-ceiling requirement and defines Design/QC next route. | Read with the QC branch handoff and source inventory; Design discovery may begin, but QC is not fully closed. |
| [PM_DECISION_COMPREHENSIVE_GOAL_LINE_AND_DEPARTMENT_ASSIGNMENTS_2026-12-27.md](./ASSESSMENTS/PM_DECISION_COMPREHENSIVE_GOAL_LINE_AND_DEPARTMENT_ASSIGNMENTS_2026-12-27.md) | PM decision | Ratifies the configurable benchmark processor ceiling, reconciles Source Recovery 01/Follow-up 02 provenance and assignments for QC, Design and Engineering. | Current PM sequencing decision; Design goal-line is mandatory gate before Engineering architecture. |
| [PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md](./ASSESSMENTS/PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md) | PM decision | Classifies formal model-generation qualification as benchmark execution; sets host-wide LocalAI serialization and Windows-user-bound processor recovery; defines P6-A/P6-B package dependency and Design/QC reviews. | Current architecture decision, not implementation authorization. Read with PM_STATE and the Engineering slate. |
| [PM_INITIAL_REVIEW_ENGINEERING_ARCHITECTURE_PR18_2026-12-28.md](./ASSESSMENTS/PM_INITIAL_REVIEW_ENGINEERING_ARCHITECTURE_PR18_2026-12-28.md) | PM architecture review | Initial review of PR #18, verified scope/source counts, Engineering corrections and focused Design/QC handoffs. | Read with PM_STATE and exact PR #18 head; review-only, not final architecture acceptance or implementation authorization. |
| [PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md](./ASSESSMENTS/PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md) | PM decision | Reconciles OM-ORD-001/002 Design and QC reviews; ratifies R1 Busy fail-fast, Tools display alias and Open WebUI/direct-chat policy; returns PR #18 for correction. | Controlling UX and architecture-correction decision. No final architecture acceptance or implementation authorization. |
| [PM_DECISION_PR18_ARCHITECTURE_DELTA_02_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md](./ASSESSMENTS/PM_DECISION_PR18_ARCHITECTURE_DELTA_02_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md) | PM decision / bounded correction order | Reconciles OM-ORD-004/005 Design and QC delta reviews of PR #18 head `be212e8d5d3183755f76da70a6f77037dbafb50c`; directs OM-ORD-006 documentation/test-contract corrections. | Current correction order; PR #18 not finally accepted; no test execution, implementation or Executioner authority. |
| [QC Engineering Architecture Delta Review 2026-12-28](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_DELTA_REVIEW_2026-12-28.md) | Quality Control | Independent second delta review of PR #18 at head `be212e8d5d3183755f76da70a6f77037dbafb50c`; records ARCH-01..06, P6 30/34 test assessment and remaining correction requirements. | QC report blob `1a87023a90fc53eb7e0c13ed49613fefa0931a14`; re-review required after OM-ORD-006 correction. |
| [QC Engineering Architecture Review 2026-12-28](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_REVIEW_2026-12-28.md) | Quality Control | Independent architecture/evidence challenge of PR #18 at head `f0155615410534980c1d70ddd609df7511bfb6c6`; records ARCH-01..06 and source-level limits. | Return-for-correction report; re-review required after Engineering changes the head. |
| [QC Master Register](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/QC_MASTER_REGISTER.md) | Quality Control | Consolidated QC findings QC-01 through QC-16, archive counts, dispositions and proposed acceptance criteria. | Read as QC evidence/status; it does not grant implementation authorization. |
| [QC Design Review Input](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/QC_DESIGN_REVIEW_INPUT_2026-12-27.md) | Quality Control | Proposed capability, memory, processor-policy, document-control and evidence-maturity criteria. | QC input for Design/PM reconciliation; distinguish proposals from ratified owner requirements. |
| [QC Targeted Follow-up 02 Assessment](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/TargetedFollowup02/QC_TARGETED_FOLLOWUP_02_ASSESSMENT.md) | Quality Control | Final fixed-path source/state reconciliation: current ExecutionCampaign state, dependency load chain and Qwen35Inference v0.2.10/Qwen4 route. | Targeted report; private ZIP remains private; no target operation or state migration authorized. |
| [QC Source Recovery 01 handoff](https://github.com/ianbencher-hash/localai/blob/qc-source-inventory-2026-12-27/Projects/LocalAI_MainProject/QC/SourceRecovery01/QC_SOURCE_RECOVERY_01_HANDOFF.md) | Quality Control | Targeted local source recovery, exact source identities, installed caller/callee mismatch and universal processor-ceiling requirement. | QC-owned evidence; inventory is deliberately not a complete workspace manifest. |
| [CONTINUITY_CONTEXT.md](./CONTINUITY_CONTEXT.md) | PM | Stable project goals, architecture, rationale, durable constraints, provenance and selected historical decisions. | Read second. Update only when durable context changes, not for every operational event. |
| [EXECUTIONER_STATE.md](https://github.com/ianbencher-hash/localai/blob/executioner-state-continuity/EXECUTIONER_STATE.md) | Executioner | Implementation assignment, source/test evidence, branch identity, handoff and Executioner stop point. | Read after PM documents. Executioner maintains this record. PM reads it but does not edit it. |
| [Issue #5](https://github.com/ianbencher-hash/localai/issues/5) | PM tracking record, with role-authored comments | Chronological work orders, amendments, handoffs, reviews and acceptance decisions. | Read the latest relevant comments and follow their links. A handoff is not a PM order; an old order may be superseded. |
| [PR #9](https://github.com/ianbencher-hash/localai/pull/9) | PM document delivery | Carries the PM index, rolling state and stable context together. | Documentation-only, draft and unmerged at the last reconciliation. |
| [PR #11](https://github.com/ianbencher-hash/localai/pull/11) | Executioner continuity delivery | Carries only the Executioner-owned state record. | Separate from PM documentation; do not retarget or merge without the applicable decision. |
| [PR #16](https://github.com/ianbencher-hash/localai/pull/16) | Executioner implementation, PM review | Integrated validation-package source, installer and lifecycle-test work. | Review the exact head and evidence. Open/unmerged does not mean installed or accepted for target use. |

### Why the older PM documents remain

The existing files are not obsolete duplicates:

- `PM_STATE.md` was established as the rolling state ledger. Its history matters because it records how orders, evidence and decisions evolved. It remains the live operational record.
- `CONTINUITY_CONTEXT.md` was established separately to avoid repeatedly copying stable architecture and rationale into every status update. It remains the durable context record.
- `EXECUTIONER_STATE.md` is intentionally separate because implementation ownership and evidence belong to the Executioner, not the PM.

This index was added later because the two PM documents were being read without a sufficiently clear explanation of their distinct jobs, and because continuity sessions were sometimes relying on conversational summaries rather than verifying GitHub. Do not delete, rename or merge the older records into this index.

## 4. Authority hierarchy

When sources disagree, do not silently choose the most convenient version. Reconcile and record the discrepancy.

1. The user's latest explicit decisions and approvals govern user-owned scope and approval gates.
2. The latest explicit PM-issued order governs delegated work, unless superseded by a later PM order or user decision.
3. Live GitHub source, branch refs, PR diffs/comments/reviews, issue comments, exact blobs, workflows and artifacts establish repository facts and recorded project decisions.
4. Target-machine evidence supplied by the user establishes what happened on the actual workstation. Repository source and CI cannot prove local installation or runtime behaviour.
5. `PM_STATE.md` is the rolling PM interpretation and operational summary of those records.
6. `CONTINUITY_CONTEXT.md` explains durable rationale and historical decisions.
7. `EXECUTIONER_STATE.md` records implementation status and evidence within the assigned scope.
8. Earlier chat summaries and assistant proposals are navigation aids only. They do not authorize work.

If a PM record conflicts with a newer explicit order or live GitHub evidence, update the PM record through the PM process. If the correct branch or file location is uncertain, inspect the repository tree and refs rather than guessing.

## 5. Roles and change ownership

- **Project Manager:** owns programme scope, priorities, sequencing, written work orders, risk, acceptance and authorization. Maintains this index, `PM_STATE.md` and `CONTINUITY_CONTEXT.md`.
- **Executioner:** performs bounded source reconciliation, implementation, tests, packaging and implementation handoffs after a written PM order. Maintains only `EXECUTIONER_STATE.md` and its assigned source/test/package paths.
- **Benchmark Reviewer:** independently interprets benchmark evidence and qualification. Does not own implementation or PM priorities.
- **Project-assistance/review sessions:** provide scoped consultation, source review and evidence challenges without silently assuming another role's authority.
- **User:** retains the explicit approval gates recorded in the controlling PM order, including target installation/update, runtime/inference/benchmark execution, queue or lane release, preset promotion and merges where required.

A user's broad desire for progress is not a substitute for a bounded implementation order. Likewise, a CI pass is not a target-install authorization.

## 6. State and evidence vocabulary

Use explicit distinctions:

- **DONE+VERIFIED:** the stated acceptance criterion has been verified at its named level.
- **IMPLEMENTED_NOT_TARGET_VERIFIED:** source and possibly CI are complete, but the target machine has not been verified.
- **BLOCKED:** a prerequisite or failure prevents progression.
- **HELD_FOR_REVIEW:** the work is submitted for PM review and must stop.
- **DEFERRED:** intentionally not in the current sequence.
- **USER-REPORTED:** supplied target or operational evidence not independently reproduced in the repository environment.
- **INFERRED / PLANNED / UNTESTED / SUPERSEDED:** use these labels plainly where applicable.

Always name the verification level: static, synthetic, Windows CI, package integrity, target installation, runtime, inference, benchmark or qualification. Never promote one level into another.

## 7. Current GitHub locator snapshot

This table is a dated locator snapshot, not a substitute for live checks. Re-fetch every ref before acting.

| Resource | Verified identity at 2026-12-27 reconciliation | Recorded status |
|---|---|---|
| Default `main` | `3315fc1c6925b48257605dc89e6c93b48e67915c` | Canonical source branch. |
| PM continuity branch | `project-continuity-context-2026-12-26` (resolve live branch HEAD) | Contains this index and the PM documents; delivered through PR #9. Do not rely on cached branch-head SHAs. |
| PM documents | `PM_STATE.md` and `CONTINUITY_CONTEXT.md` on the PM continuity branch | Current references on this branch. Fetch live file contents and blobs each session; do not cache PM_STATE identities in this index because the rolling record changes. |
| PR #9 | [Open draft PR](https://github.com/ianbencher-hash/localai/pull/9) | PM continuity-document delivery; unmerged. Fetch live head and status. |
| PR #11 | [Open PR](https://github.com/ianbencher-hash/localai/pull/11), head `85da63a6ef4a7049d2fd9ebdaa06de8c3d7d6ba4` | Executioner continuity delivery; one changed file, unmerged. |
| PR #16 | [Open PR](https://github.com/ianbencher-hash/localai/pull/16), head `ef7af0047ca0c23a990b751e9de8eac1e32c6375` | Validation package v0.5.0-validation.6 candidate; unmerged and blocked from target installation by scene preservation coverage. |
| Issue #5 latest handoff | [Comment 8111357651](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8111357651) | Executioner reports all three local scene identities match accepted Phase 2.3 predecessors; awaits a written PM correction order. |

At this reconciliation, PR #9's PM documents are the intended PM continuity references. The different PM_STATE copy on default `main` contains older/conflicting operational instructions. Fetch the live PM_STATE and CONTINUITY_CONTEXT files on every new session; do not treat cached blob identities in handovers as current. Do not use that copy as the current PM state while PR #9 remains unmerged; inspect live PR #9 and its branch. Once PR #9 is merged, confirm the resulting `main` paths and blobs before changing the locator.

## 8. Update and handoff protocol

After every materially relevant PM response or decision:

1. Update `PM_STATE.md` with the dated status, evidence, authorization and next action.
2. Update this index only if the document map, ownership, reading order, current branch/ref locators or protocol changed. Do not duplicate the rolling operational narrative here.
3. Update `CONTINUITY_CONTEXT.md` only when stable architecture, rationale or durable requirements change.
4. Never edit the Executioner-owned state as a substitute for its owner reporting progress. Link to its latest handoff and keep PM assessment in PM records.
5. Verify every GitHub write by fetching the resulting file and checking the returned blob/commit identity. Never claim a write succeeded before confirmation.

Keep public repository documents public-safe. Do not place raw private conversation exports, credentials, target-machine inventories beyond explicitly approved summaries, personal details, RAG source content or model assets in them.

---

**Operational starting point:** read the live [PM_STATE.md](./PM_STATE.md) first, then [CONTINUITY_CONTEXT.md](./CONTINUITY_CONTEXT.md).  
**Document map:** read this index third. Always verify the linked GitHub records before acting.


## 9. Accepted product goal-line and Engineering architecture gate (2026-12-27)

**Controlling PM decision:** [PM Acceptance — Comprehensive Product Goal-Line and Engineering Architecture Order](ASSESSMENTS/PM_ACCEPTANCE_COMPREHENSIVE_GOAL_LINE_AND_ENGINEERING_ARCHITECTURE_ORDER_2026-12-27.md), Document ID `PM-DECISION-2026-12-27-03`. It accepts Design's exact v0.1 artifact as the product requirements baseline and releases Engineering from orientation-only status for architecture work. It does not authorize implementation or target operations.

**Accepted Design artifact:** `LocalAI_Comprehensive_Product_Goal_Line_and_System_Design_v0.1.md`, Document ID `LOCALAI-PRODUCT-GOALLINE-001`, v0.1.0, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`. Exact reviewed file is in the project Library; Design has not committed it to GitHub. The PM decision identifies the exact accepted source artifact. Do not substitute a later copy without hash verification.

**Engineering current authority:** architecture documentation and specific read-only source inspection needed to ground it; documentation-only branch/draft PR. Required package, open decisions and prohibitions are in the controlling PM decision §§7–9. No source-code implementation, workstation or target changes, state reset/migration, runtime/model preparation, inference, benchmark/queue execution, Qwen qualification, E:\\RAG changes, merge or release authority.

**QC verified locators:**
- QC Master Register: branch `qc-source-inventory-2026-12-27`, blob `a8b9ac30d9f5397688b6c20ee8f96eb5b0d35fee`.
- QC Design Review Input: same branch, blob `7ac190d507c40dac29eb854ffc9eee7c7bdacb65`.
- PR #17: [open, non-draft, unmerged](https://github.com/ianbencher-hash/localai/pull/17), head `b24c7dc16051b97dfac7705907ebb682f4c74058`.

The next gate after Engineering's architecture submission is PM review, independent QC traceability/testability review, then a separate PM implementation order. The accepted product goal-line does not itself authorize implementation.


## 10. Adaptive Context Memory Management — supplementary Engineering input (2026-12-27)

**PM assessment:** [PM_ASSESSMENT_ADAPTIVE_CONTEXT_MEMORY_MANAGEMENT_2026-12-27.md](ASSESSMENTS/PM_ASSESSMENT_ADAPTIVE_CONTEXT_MEMORY_MANAGEMENT_2026-12-27.md), Document ID `PM-ARCH-INPUT-2026-12-27-01`, branch `project-continuity-context-2026-12-26`, blob `69683cfe4a6a5e36aec1b2eefd3b4887d5b04306`.

A Design proposal for Adaptive Context Memory Management is authorized for Engineering architecture evaluation now. It is a proposed shared end-state capability, not an accepted R1 requirement or implementation order. The accepted Design v0.1 goal-line remains unchanged. Engineering must distinguish persistent memory/source authority, per-request context selection/assembly, resource inputs, controller policy and disposable runtime caches; preserve authority vs relevance, pinned obligations, exact budget, provenance and visible overflow contracts. See the assessment for full safeguards and assignment.


## 11. Formal qualification and processor-policy concurrency decision (2026-12-27)

**Controlling PM decision:** [PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md](ASSESSMENTS/PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md), Document ID `PM-DECISION-2026-12-27-04`, branch `project-continuity-context-2026-12-26`, verified blob `445725d8160967e92b8da7d8d9c1ea7d83a2ec9e`.

Formal TaskScale/Drift/refusal and other model-generation qualification runs are benchmark-class and must enter the Mandatory Benchmark Execution Boundary. Ordinary interactive chat/RPG and deterministic no-inference synthetic tests remain outside benchmark-only power policy. The supported LocalAI concurrency model is one generation operation and one policy lease per physical Windows host across all roots/processes/sessions. The policy lease is host-coordinated, but recovery is bound to the originating Windows user SID because Windows active power schemes are current-user scoped.

The next implementation architecture must define P6-A Shared Processor Policy Coordinator / Transaction Hardening before P6-B Mandatory Benchmark Execution Boundary can be accepted. Engineering remains architecture-only; QC independently challenges the architecture; Design reviews the user-facing capability/readiness presentation. No Executioner implementation order or target permission is granted. See the controlling decision for full contracts, invariants and prohibitions.


## 12. Initial PM review of Engineering architecture package PR #18 (2026-12-28)

**PM review:** [PM_INITIAL_REVIEW_ENGINEERING_ARCHITECTURE_PR18_2026-12-28.md](ASSESSMENTS/PM_INITIAL_REVIEW_ENGINEERING_ARCHITECTURE_PR18_2026-12-28.md), Document ID `PM-REVIEW-2026-12-28-01`, branch `project-continuity-context-2026-12-26`, verified blob `1a9f78773e39f528e0800c7b461fcb99b82232e5`.

PR #18 is open, draft and unmerged at `f0155615410534980c1d70ddd609df7511bfb6c6`, based on current main `3315fc1c6925b48257605dc89e6c93b48e67915c`, with exactly five documentation-only files. PM has released the package for focused Design and QC review, not accepted the architecture as final. Required Engineering corrections concern the RPG roadmap statuses, a stale route-inventory sentence, process-based benchmark dispatch/test coverage, and the Open WebUI integration gate. No implementation or target work is authorized.


## 13. OM first review cycle and PM reconciliation (2026-12-28)

The user reports that the Order Manager has been hired and onboarded. The first two OM dispatches are recorded on Issue #5: OM-ORD-001 Design review (comment 8133382108) and OM-ORD-002 independent QC review (comment 8133382555). Both reviewed PR #18 at exact head `f0155615410534980c1d70ddd609df7511bfb6c6`. Their completed reports are recorded at PR #18 comments 8133552268 and 8133575669, with PM-facing deliveries on Issue #5 comments 8133552705 and 8133576117.

**Controlling PM decision:** [PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md](ASSESSMENTS/PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-05`, branch `project-continuity-context-2026-12-26`, blob `eb5e5a7505bacc54c0fc6a71695554af272b8c31`. It ratifies five workspaces and independent states, visible Tools alias for stable Other identity, R1 fail-fast Busy, and the conditional Open WebUI/HGC/direct-chat policy. It returns PR #18 for Engineering correction, requires Design/QC delta review, and grants no implementation or Executioner authorization.

**QC report:** branch `qc-source-inventory-2026-12-27`, blob `18a0dd6f3f1ab288c3144efa4a8b78dcd5c6602d`. Findings ARCH-01..ARCH-03 block architecture acceptance; ARCH-04 is a future P6-A gate; ARCH-05 is a hard P6-B/Open WebUI gate; ARCH-06 is a documentation consistency correction. PR #18 remains open, draft and unmerged at the reviewed head. See the controlling decision and PM_STATE for exact corrections, source identities and prohibitions.


## 14. Second PR #18 delta review and bounded correction order (2026-12-28)

**Design report:** OM-ORD-004 / OM-TRACK-005, Issue #5 comment 8134322632; PR notice 8134323094. Design accepts the five-workspace/Tools-Other/Open WebUI architecture direction and requests UX clarification for two-stage action eligibility before Busy, explicit retry versus replay identity, OutcomeUnknown instructions, and an explicit Open AI Assistant fallback.

**QC report:** OM-ORD-005 / OM-TRACK-006, Issue #5 comment 8134378424; full report branch `qc-source-inventory-2026-12-27`, blob `1a87023a90fc53eb7e0c13ed49613fefa0931a14`. ARCH-01/02/06 pass; ARCH-03 materially corrected with remaining process-factory/negative-class/owner-death test conditions; ARCH-04 partial; ARCH-05 conditional safeguard correct but future actual-boundary gate remains; P6 30/34 test contracts need further additions. No tests were executed.

**Controlling PM decision:** [PM_DECISION_PR18_ARCHITECTURE_DELTA_02_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md](ASSESSMENTS/PM_DECISION_PR18_ARCHITECTURE_DELTA_02_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-06`, branch `project-continuity-context-2026-12-26`, blob `a077a5326556dccee28199abb454f912d27cd1d5`. It directs OM to register OM-ORD-006 for bounded documentation and proposed-test-contract correction on the exact five PR #18 paths. PR #18 is open, draft and unmerged at reviewed head `be212e8d5d3183755f76da70a6f77037dbafb50c`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. PM final architecture acceptance remains pending. The Open WebUI real-boundary proof/prevention requirement remains a hard P6-B gate. No implementation, test execution or Executioner authority is granted.


## 15. PR #18 third architecture delta review and PM Decision 07 (2026-12-28)

**Controlling decision:** [PM Decision 2026-12-28-07](ASSESSMENTS/PM_DECISION_PR18_ARCHITECTURE_DELTA_03_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-07`, branch `project-continuity-context-2026-12-26`, blob `6bb0c01fa3049840eaddd085b118f626125248fc`.

Design OM-ORD-007 confirmed the four scoped PM06 UX corrections (Issue #5 comment 8135371434; PR notice 8135371906). QC OM-ORD-008 delivered QC-ENG-ARCH-003 PARTIAL (Issue #5 comment 8135458191); full report branch `qc-source-inventory-2026-12-27`, blob `93df78cd566438b8323b5ab51cecdaae75620805`.

PR #18 was independently re-fetched at head `036816e2ca1b0b208aacc3e13b7316ef8915d175`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, open/draft/unmerged, exactly five Markdown files. All five blobs matched OM-ORD-007/008. PM withholds final architecture acceptance and directs OM-ORD-009: documentation/proposed-test-contract correction only, including mandatory native suspended process creation, T36 crash/evidence expansion, T37/T38 repeated Busy/retry identities, T43 authoritative no-handoff proof, new P6B-T45 Stage 1 precedence test, exact Mutex principal/object/rights matrix, integrity-key custody proposal and slate handoff wording. Proposed inventory target is 31 P6-A + 45 P6-B = 76 unique/consecutive cases, none executed.

OM must pin the exact source revision and receive Engineering acknowledgement before edits. After submission and OM pin, QC performs a new exact-head review; Design need not repeat unless user-facing contracts change. PR #18 remains open, draft and unmerged. No implementation, tests, target operations, ProgramData/Mutex/key provisioning, power changes, runtime/model/process starts, inference/qualification/benchmark/queue/RAG operations, merge/release or Executioner work is authorized. PM retains final architecture acceptance.

**OM dispatch state at index update:** directed by PM Decision 07, not yet verified as formally dispatched; Engineering receipt not yet observed. See PM_STATE for details.


## 16. Targeted Design assessment — Job Object owner-death recovery (2026-12-28)

**Controlling PM decision:** [PM Decision 08](ASSESSMENTS/PM_DECISION_PR18_JOB_OBJECT_OWNER_DEATH_DESIGN_REVIEW_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-08`, branch `project-continuity-context-2026-12-26`, blob `63a52eaeba63b35b6e5bdd0b4a04b936473f99db`.

QC-ENG-ARCH-004 / OM-ORD-010 is PARTIAL on P6B-T36. The sole coordinator-owned Job Object handle with `KILL_ON_JOB_CLOSE` terminates associated processes and destroys the Job Object when that final handle closes. The next coordinator cannot inspect that destroyed object; automatic kill is not itself durable proof of exact child exit. PM therefore directs OM to register/dispatch **OM-ORD-012** for a bounded Design assessment comparing a long-lived trusted recovery steward, sole-owner kill-on-close with an independent exact-exit evidence path, and other viable lifecycle alternatives. Design must recommend product/system recovery behavior and state whether explicit termination is a last-resort cleanup action, not normal recovery. No Engineering correction is authorized on this issue until PM reviews Design's report.

Exact Design target: PR #18 open/draft/unmerged at `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, five pinned blobs ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`, Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`, P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`, Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`, Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`. QC report branch `qc-source-inventory-2026-12-27`, blob `fe66dc52b1d294bc76effd324419afba817f8d70`, Issue #5 comment 8136332060. PM Decision 08 published at Issue #5 comment 8136551974; PR notice 8136552471. OM-ORD-012 is directed but not yet verified as dispatched. See PM_STATE for full scope and prohibitions.


## 17. Host Process Steward R1 direction and Engineering feasibility gate (2026-12-28)

**Controlling decision:** [PM Decision 09](ASSESSMENTS/PM_DECISION_PR18_PROCESS_STEWARD_AND_QC_SECURITY_RECONCILIATION_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-09`, blob `40dcd6e74f34fa14c640c7e43821e7b28da4188a`.

QC-ENG-ARCH-004 / OM-ORD-010 remains PARTIAL (Issue #5 comment 8136332060; full report branch `qc-source-inventory-2026-12-27`, blob `fe66dc52b1d294bc76effd324419afba817f8d70`). It passes process-launch ordering, T37/T38, T43, T45 and 31/45/76 test accounting at proposed-contract level, but identifies the T36 sole Job Object owner/kill-on-close lifetime contradiction plus two separate security gaps: SYSTEM-owned ProgramData parents created by a non-SYSTEM provisioner without owner-setting authority, and signed enrollment without external rollback-resistant high-water/revocation state or complete CNG key-object security.

Design OM-ORD-012 recommends Model A (long-lived Host Process Steward) for R1, rejects Model B as a standalone design, and proposes Model C (independent exit witness) as an optional stronger resilience extension. PM Decision 09 selects Model A subject to Engineering feasibility and independent QC challenge. If the steward itself fails and exact exit cannot be independently proven, the host remains BlockedUnresolved; no policy restore/new generation. Kill-on-close is emergency containment, explicit termination last-resort cleanup only.

PR #18 exact candidate remains open/draft/unmerged at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, five blobs pinned in Decision 09. PM directs OM to dispatch OM-ORD-013 for an Engineering read-only feasibility note covering steward lifecycle/authority, failure/recovery, same-SID power restoration separation, and proposed realizable fixes for the SYSTEM-owner provisioner and enrollment anti-rollback/CNG key-object issues. No PR source edit is authorized yet. After delivery and OM pin, QC performs an independent exact-note challenge. PM retains final architecture acceptance.

**OM status:** OM-ORD-013 directed, not verified as dispatched; Engineering receipt outstanding. No implementation, tests, target operations, ProgramData/Mutex/key/ACL provisioning, power/runtime/model/process/API/inference, benchmark/queue/RAG, merge/release or Executioner authority.


## 18. Engineering Host Process Steward feasibility note and QC referral (2026-12-28)

**PM intake:** [PM-REVIEW-2026-12-28-02](ASSESSMENTS/PM_INTAKE_ENGINEERING_FEASIBILITY_OMORD013_2026-12-28.md), blob `e0eaf7707fdfdeb4882c7c0558877268c4078442`. Engineering feasibility report delivered as Issue #5 comment 8137499017; receipt 8137052005. Overall PARTIAL. The issue comment is the report locator, not a separate report blob.

PR #18 remains open/draft/unmerged at `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, five source blobs unchanged and verified in PM intake. Model A remains selected subject to child isolation, Session 0/GPU/storage, steward-loss/exit-evidence and separate QC feasibility gates. Model B rejected, Model C deferred. Security audit 4688/4689 is conditional evidence only. Preserve user Ctrl+C via front-end capture and authenticated Steward cancellation IPC; adapter-specific stop contracts remain missing and the 15-second grace proposal is unapproved.

PM directs OM to pin the report and dispatch OM-ORD-014 for independent QC challenge, including audit evidence correlation, PROC_THREAD_ATTRIBUTE_JOB_LIST, child isolation, target runtime compatibility, cancellation/Ctrl+C, descendants, SYSTEM bootstrap, TPM anti-rollback and CNG key-object security. No Engineering source correction or implementation authority. Engineering stops. See PM_STATE for full review and stop boundary.


## 19. Runtime and execution-architecture alternatives review (2026-12-28)

PM Decision 10: [PM_DECISION_RUNTIME_AND_EXECUTION_ARCHITECTURE_ALTERNATIVES_REVIEW_2026-12-28.md](ASSESSMENTS/PM_DECISION_RUNTIME_AND_EXECUTION_ARCHITECTURE_ALTERNATIVES_REVIEW_2026-12-28.md), blob `8df85d545b0bddedf74df67e9c9602afd8e63e62`. Separate bounded Design and Engineering assessments (proposed OM-ORD-015/016) are directed in parallel with, and do not replace or delay, the outstanding OM-ORD-014 QC feasibility review. PM Decision 09 / Model A remains the current R1 baseline; Model B rejected; Model C deferred. Decision 10 opens the solution space for evidence-based comparison, not migration or implementation. Exact PR #18 head/base/five blobs and all restrictions are in PM_STATE and Decision 10. No runtime or target operations are authorized.


## 20. Runtime topology reconciliation (2026-12-28)

PM Decision 11: [PM_DECISION_RUNTIME_TOPOLOGY_RECONCILIATION_2026-12-28.md](ASSESSMENTS/PM_DECISION_RUNTIME_TOPOLOGY_RECONCILIATION_2026-12-28.md), blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`. Design OM-ORD-015 (Issue #5 comment 8137926638) and Engineering OM-ORD-016 (8137878754) independently converged on Option F via Option D: persistent interactive inference servers; separately supervised CLI benchmark/qualification workers; one HGC/Generation Gateway; preferred same-user-session Runtime/Process Broker hypothesis. PM accepts this as the next R1 architecture-refinement direction only. No runtime migration or implementation is selected/authorized. PM Decision 09's universal Windows-service Steward assumption is superseded as default, but process containment/recovery guarantees remain for actual child workloads. OM-ORD-014 remains outstanding and unchanged; its review is not QC acceptance of F/D. See PM_STATE and Decision 11 for exact pins, source evidence, stop boundaries and unresolved broker crash/logoff/cancellation requirements.


## 21. Adapter-cancellation feasibility assessment (2026-12-28)

QC-ENG-ARCH-005 completed OM-ORD-014 with overall PARTIAL; report comment 8138483411, canonical report blob `c9aa5d10076266e9348247d9a3ac06c6c0f56b3b`, receipt 8138384898. PM Decision 12 authorizes OM to dispatch a separate bounded, read-only Engineering adapter-cancellation feasibility assessment (expected OM-ORD-017). It covers RustingStrata v1.8.9 disconnect/Runner paths, PowerShell 5.1/.NET Framework 4.8 cancellation, KoboldCpp genkey/OpenAI/native API implications, request-bound cancellation outcomes and proposed future test oracles. It does not authorize implementation, tests or target operations.

Decision artifact: `ASSESSMENTS/PM_DECISION_ADAPTER_CANCELLATION_FEASIBILITY_ASSESSMENT_2026-12-28.md`, blob `3ffa6da01d7461c9041de1edfecfc439c27ea7a2`; Issue #5 comment 8138572929. PM_STATE is the authoritative operational status. This assessment precedes the next broad F/D architecture refinement; PM/OM decide that later after the Engineering report. PM Decision 11 remains the refinement direction, not final architecture acceptance. HGC sole admission, one-generation lane, no bypass/hidden queue, same-OwnerSid power restoration and no Stop promise without exact cancellation/reconciliation remain controlling.


## 22. First-RC requirements-led F/D architecture refinement (2026-12-28)

Engineering OM-ORD-017 completed with PARTIAL FEASIBILITY at Issue #5 comment 8139501418. PM Decision 13, blob `4269be6ac2d1827ccc88c1a8755e1479d03f4efe`, is published at Issue #5 comment 8139580352. It directs two separate parallel Design/Engineering documentation/source-refinement orders (expected OM-ORD-018/019) centred on the first offline-capable RC rather than another runtime-alternatives survey.

Design defines first-RC chat/Qwen/baseline fallback, one bounded stateful RPG, observable quality/compact benchmark rubric, benchmark classes, server/model end-state matrix, offline bundle and truthful Stop UX. Engineering maps exact chat/UI and Qwen/RustingStrata routes, HGC admission, user-session Broker/persistent server/CLI worker separation, lifecycle evidence/benchmark return, offline dependencies and a minimal vertical slice. Reports go independently to PM. PM reconciles one exact architecture revision before mandatory targeted QC. No implementation or target authorization is granted.

PM_STATE is the authoritative operational record. Exact main/PR #16/PR #18/RustingStrata/KoboldCpp source pins and all stop boundaries are in PM Decision 13 and PM_STATE.



## 23. Reconciled first-RC architecture and targeted QC (2026-12-28)

PM Decision 14: ASSESSMENTS/PM_DECISION_RECONCILED_FIRST_RC_ARCHITECTURE_2026-12-28.md, blob 042a3b6b4c5a7132dd8809f2b0f991c081b53528, commit 3608c6fe635f5b8b4288ce11249d7e66aafb9185. Reconciles Design OM-ORD-018 [8140068817], Engineering OM-ORD-019 [8141162481], and historical frontend/backend context [8141808330]. Submitted for targeted independent QC; not final architecture acceptance.

The reconciled baseline preserves PM11 Option F via Option D: first-class AI Assistant; KoboldCpp baseline fallback; Qwen3.6/RustingStrata v1.8.9 source-feasible candidate; HGC/Generation Gateway sole supported generation boundary; persistent interactive server/model; separately supervised technical/CLI worker; bounded RPG pilot; compact comparative quality pack; offline bundle. Qwen4 deferred. PM ratifies the proposed semantic promotion threshold (>=3/4 every dimension, no critical failure, no more than five weighted points below baseline) and 72-hour offline acceptance demonstration; neither has been executed.

Open WebUI provenance: user-recalled historical frontend/KoboldCpp backend and initial RAG indexing; canonical-main ChatEnvironment co-starts/configures both apps but does not prove request routing; current target endpoint/provider and HGC mediation unknown. Do not claim Open WebUI unused/unconfigured; do not assume current traffic is HGC-protected. Keep Single Model Launcher/KoboldCpp distinct.

PM adopts retained process-handle / signalled process-object / exit-status evidence as authoritative for exact process termination, with descendant tracking. API health is service readiness, not process-exit proof. Request cancellation, unload, server shutdown, forced termination and resource recovery remain separate.

No second Engineering department now. PM may decide after QC/final architecture disposition. PM authorizes OM to dispatch targeted read-only QC of Decision 14; no implementation, tests, target inspection, database/log/API collection, runtime/power/RAG, E:\RAG, campaign, merge, release or Executioner work is authorized. PM_STATE is authoritative for full restrictions and exact pins.



## 24. QC-ENG-ARCH-006 disposition and bounded architecture closure (2026-12-28)

PM Decision 15: ASSESSMENTS/PM_DECISION_QC006_PARTIAL_DISPOSITION_AND_BOUNDED_CLOSURE_2026-12-28.md, blob 4b612e022af934fd574574512d17d8f0059f7d26, commit 32f0bc2fa9da1a1cacbd918d9e48014afcf5cc11. QC-ENG-ARCH-006 / OM-ORD-020 report 8142261058, exact blob 0d2a8657a2df6c8680b98053e6a921afbdeb2c87, overall PARTIAL. PM accepts the QC report as valid; PM14 remains the interim controlling first-RC architecture baseline for bounded closure/planning, not final architecture acceptance.

PM directs two bounded documentation/source-architecture addenda through OM:
- OM-ORD-021 Engineering: classify all relevant ingress, recommend a concrete/falsifiable no-bypass design, reconcile HGC/P6-B process authorization with Broker-exclusive process/Job/thread handle custody, define typed authenticated IPC and ProcessExecutionId/DispatchId evidence flow, Broker death/logoff recovery and descendant/resource hand-back, exact request cancellation binding and sequence/component ownership.
- OM-ORD-022 Design: user-facing ingress and legacy-client state; critical semantic-failure taxonomy; case-to-dimension scoring/adjudication matrix; evidence maturity ladder; truthful Single Model Launcher/Open WebUI wording.

PM classifies Single Model Launcher as a retained KoboldCpp-only legacy candidate, not a separate direct-generation ingress in protected first-RC; if enabled as a legacy client, it must pass through Gateway/HGC. Open WebUI historical frontend/KoboldCpp backend and initial RAG use are retained; current endpoint/provider/HGC mediation remain unknown. A concrete no-bypass design remains unresolved.

Departments report independently to PM. PM reconciles one new exact architecture revision, then targeted QC follow-up. No final architecture acceptance yet. No implementation, tests, target inspection, Open WebUI data/endpoint collection, runtime/power/RAG, E:\RAG, campaign, merge/release, second Engineering department or Executioner authorization. PM_STATE holds full pins/boundaries.


## 25. PM Decision 16 — reconciled first-RC architecture closure revision (2026-12-28)

PM Decision 16, `ASSESSMENTS/PM_DECISION_RECONCILED_FIRST_RC_ARCHITECTURE_CLOSURE_2026-12-28.md`, document ID `PM-DECISION-2026-12-28-16`, commit `8d10a160f182d3da412291ae576df8076779dad3`, blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`. This is the new reconciled first-RC architecture revision submitted for targeted independent QC, **not final architecture acceptance**. PM14 and PM15 remain preserved predecessors and controlling authority for their respective decisions.

It reconciles Engineering OM-ORD-021 [8142849668] and Design OM-ORD-022-R1 [8143341398] following exact-pin receipt [8143269948], with QC-ENG-ARCH-006 PARTIAL and user clarification [8142529308]. Design and Engineering are stopped after their independent submissions.

PM16 preserves PM11 F-via-D; AI Assistant/Gateway/HGC as the only supported first-RC conversational ingress; a separate HGC/P6-B/Broker technical/CLI path; Single Model Launcher as Gateway-only or unavailable for protected generation; historical Open WebUI role/data with current endpoint/provider/mediation unknown; KoboldCpp baseline candidate; Qwen3.6/RustingStrata 1.8.9 as source-feasible Qwen candidate; Qwen4 deferred.

WFP ALE is adopted as the recommended future runtime TCP endpoint control, but it is not implemented, cannot prevent same-user standalone CLI launch and does not establish a complete no-bypass guarantee. HGC remains sole admission/outcome authority; native ProcessFactory moves behind Broker; typed authenticated IPC, ProcessExecutionId and ResumeThread-bound DispatchId are specified as proposed contracts. The independent Recovery Guardian versus out-of-session Windows service question remains open because Engineering did not complete that comparison. Target presence is unknown; owner loss/logoff remains BlockedUnresolved with no automatic recovery.

Design's critical-failure taxonomy, six-case/five-dimension scoring/adjudication, N/A handling, reviewer/repetition rules and unchanged 3.0-per-dimension/zero-critical/within-five-points promotion threshold are adopted. The eight-stage offline evidence ladder is adopted, including the separate hash-closed dependency manifest, staged set, no-network preflight, semantic pack and future 72-hour offline demonstration. PM ratifies future checkpoint schedule T0/+12/+24/+36/+48/+60/+72, with app restart around +24 and workstation restart around +48. None of these runtime/semantic/offline gates has been executed or passed.

PM16 explicitly authorizes OM to dispatch targeted read-only QC-ENG-ARCH-007 against the exact decision revision and retained PARTIAL findings. QC reports directly to PM. Final architecture acceptance remains withheld. No implementation, tests/harness/CI, target/service/process/Open WebUI inspection, runtime/power/RAG/campaign activity, PR16/18 changes, merge, release, second Engineering department or Executioner work is authorized. PM_STATE and PM16 contain the full exact pins and stop boundary.

## 26. OM-ORD-023 / QC-ENG-ARCH-007 — PM16 targeted QC follow-up

PM16 [Issue #5 comment 8143478903], exact document commit `8d10a160f182d3da412291ae576df8076779dad3`, blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`, is the new reconciled first-RC architecture revision submitted for targeted QC; it is not final architecture acceptance.

PM explicitly authorized OM to dispatch one targeted, read-only QC review. OM-ORD-023 was published at Issue #5 comment [8143492631](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143492631). QC must independently re-fetch the PM11/13/14/15/16 and QC-006 decision set, live main/PR16/PR18/PR19 refs, path sets and all source blobs before substantive review. Exact-pin receipt is pending. Any mismatch is a hard stop; no silent retargeting.

Review areas include ingress/WFP ALE and the same-user CLI residual; HGC/P6-B/Broker ownership and authenticated IPC; ProcessExecutionId/DispatchId handoff; guardian/service/logoff recovery; descendant/output/GPU/Vulkan and same-OwnerSid return-to-ready; cancellation binding; Design's critical-failure/scoring/adjudication contract; offline manifest/staging/preflight/semantic/72-hour evidence maturity; and remaining P6-A, baseline identity, target and release gates. QC reports directly to PM.

Engineering and Design are stopped after OM-ORD-021/022-R1 submissions; no further Design work under OM-ORD-022-R1. QC work is documentation/source review only. No implementation, tests/harness/CI, target inspection, process/service/Open WebUI inspection, runtime/power/RAG/campaign activity, merge, release or Executioner work is authorized. PM_STATE and PM16 are the complete operational records.


## 27. PM Decision 17 — QC-ENG-ARCH-007 PARTIAL disposition and bounded closure (2026-12-28)

PM Decision 17 is recorded at Issue #5 comment [8143985035](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143985035). PM-owned assessment: `ASSESSMENTS/PM_DECISION_QC007_PARTIAL_DISPOSITION_AND_BOUNDED_DOCUMENTARY_CLOSURE_2026-12-28.md`, commit `cd68fa55a31094150a06c16b16b1e9c483bb6624`, blob `8f4148875808b34fa67dbb45e933effec736d3b0`.

QC-ENG-ARCH-007 renewed receipt [8143850628] passed; independent review [8143885621] is **PARTIAL** (Areas 1, 8 and 9 PASS at documentary-contract level; Areas 2–7 and 10 PARTIAL; no outright FAIL). The exact QC report is commit `ab2bd07e213b19ba2673530c2161e0f7a560dc60`, blob `f394ca1933f634c9bf2a761652bf3f00bdc0090d`. PM16 remains the exact reviewed proposal, unchanged, not final architecture acceptance.

PM17 adopts deterministic scoring aggregation: average repetitions within each applicable case first, then average applicable case means equally within each dimension. Case applicability/repetition counts are frozen before execution; unresolved/missing evidence blocks scoring; dimension weights and promotion threshold remain unchanged. PM adopts the user's system-stability priority and requires a documentary comparison of Guardian versus Windows service plus explicit distinctions between expected warm idle, passive retained residency, active orphan/work, unknown/unstable state and exited-but-resource-state-unknown. Stable, observable passive VRAM occupancy may remain until reboot, but does not by itself establish outcome reconciliation, safe resource reuse or InteractiveReady. PM reaffirms Broker-exclusive native ProcessFactory/process/thread/Job handle ownership; pinned PR18 P6 §4.5.2 remains an unamended predecessor contract.

PM authorized OM-ORD-024 for Engineering (recovery/resource evidence contract and exact proposed P6 §4.5.2 reconciliation wording) and OM-ORD-025 for Design (scoring worksheet clarification). Both are documentary-only, independent and report directly to PM. PM will reconcile their submissions into a new exact PM-owned revision. PM16, PR16/18/19, model/runtime identities, qualification history, Open WebUI data, `E:\RAG` and the prepared 72-job campaign are preserved. No implementation, tests, target/service/process/Open WebUI inspection, runtime operation, PR16/18/19 edits, merge, release, RAG/campaign activity or Executioner work is authorized.


## 28. PM Decision 18 — OM-ORD-024/025 reconciliation and first-RC architecture revision (2026-12-28)

PM reconciled the independent Engineering OM-ORD-024 report [8144442700] (receipt [8144213443], PARTIAL overall; five-state resource contract PASS at documentary level; Broker ProcessFactory replacement PASS as proposed text) and Design OM-ORD-025 report [8144200145] (receipt [8144180062], COMPLETE). PM Decision 18 is the current exact PM-owned first-RC architecture proposal: `ASSESSMENTS/PM_DECISION_OM024_025_RECONCILED_FIRST_RC_ARCHITECTURE_REVISION_2026-12-28.md`, commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`.

PM selects the no-independent-supervisor/HGC-observer baseline for first RC: no per-user Recovery Guardian and no Session 0 SCM service. This reflects the user's priority of system stability over warm residency; post-logoff observation is not a first-RC requirement. Broker remains sole owner of native ProcessFactory and process/thread/Job handles; HGC retains only a read-only exact-process observer handle while alive. No duplicate Job observer handle is permitted. KILL_ON_JOB_CLOSE remains limited to bounded CLI worker Job objects, not the persistent interactive server/model. When required evidence is lost, retain BlockedUnresolved.

PM adopts Engineering's five resource states: ExpectedWarmIdle, ObservedPassiveResidency, ActiveOrphanOrWork, UnknownOrUnstable and ExitedButResourceStateUnknown. Stable, observable passive RAM/VRAM may remain until controlled reboot; it does not prove workload outcome, resource reuse or InteractiveReady. Host stability, workload outcome, resource reusability and InteractiveReady are distinct. No numeric CPU/GPU threshold is invented.

PM adopts the proposed Broker-owned ProcessFactory replacement wording and dependent-reference map for a later controlled revision of PR18 P6 §4.5.2 and dependent text. PR18 remains unchanged. PM adopts Design's deterministic scoring rule: average final repetition scores within each applicable case, then average applicable case means equally per dimension. Freeze the C2 variant and exact repetition counts before execution; at least two repetitions/case and at least three for C4/C5. The six cases, five dimensions, seven critical classes, fixed N/A treatment, 25/20/20/20/15 weights and existing promotion threshold remain unchanged.

PM18 does not grant final architecture acceptance. QC-ENG-ARCH-007 remains PARTIAL; a further QC review requires a separate exact-pin dispatch. Ingress/no-bypass/WFP, same-user CLI residual, adapter cancellation, P6-A security, target resource return, installed identities, offline manifest/staging/preflight, semantic execution, 72-hour demonstration and release acceptance remain open.

Preserve PM14/15/16/17/18, PR16/18/19, model/runtime identities and qualification history, Open WebUI data, `E:\RAG` and prepared 72-job campaign. No implementation, testing, target/service/process/Open WebUI inspection, runtime operation, PR16/18/19 edits, merge, release, RAG/campaign activity or Executioner work is authorized.
