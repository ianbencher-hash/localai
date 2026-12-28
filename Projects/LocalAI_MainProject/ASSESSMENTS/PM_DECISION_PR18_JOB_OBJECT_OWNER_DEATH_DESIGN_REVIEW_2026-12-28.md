# PM Decision — targeted Design assessment of Job Object owner-death recovery

**Document ID:** PM-DECISION-2026-12-28-08  
**Date:** 2026-12-28  
**Status:** Controlling bounded Design-assessment order direction  
**Repository:** `ianbencher-hash/localai`  
**Related decisions:** PM Decision 2026-12-28-07 (`6bb0c01fa3049840eaddd085b118f626125248fc`)

## 1. Decision

PM accepts QC-ENG-ARCH-004's PARTIAL finding on P6B-T36 as a material architecture question requiring Design input before Engineering is asked to choose another recovery mechanism.

The present design conflates three separate concerns:
1. containment of an inference child if its coordinator owner dies;
2. proof and reconciliation of that child's actual exit and attempt outcome by a subsequent coordinator; and
3. the policy for intentionally terminating a child during recovery.

The current sole-owner Job Object handle plus `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` is an automatic fail-safe. It is not, by itself, a recovery observer or durable exit-evidence mechanism. When the last Job Object handle closes under this limit, Windows terminates associated processes and destroys the Job Object. The next coordinator cannot inspect that destroyed object. QC's report correctly identifies the missing lifetime/observation strategy. This Design assessment must not assume that automatic termination proves the required child-exit evidence.

**PM determination:** request a focused Design assessment of the product/system recovery strategy and termination policy. Design should decide the desired behavior and trade-offs, not claim undocumented Windows API guarantees or make an unverified technical implementation choice. Engineering must later demonstrate technical feasibility, and QC must independently challenge the selected contract and test oracle.

PM directs the Order Manager to register and dispatch **OM-ORD-012** to Design against the exact pinned revision in §2. Engineering must not begin a further correction on this topic until PM has considered the Design recommendation and issued or amended an Engineering order.

## 2. Exact source revision and evidence

PR #18 was independently re-fetched immediately before this decision:

- Repository: `ianbencher-hash/localai`
- PR: [#18](https://github.com/ianbencher-hash/localai/pull/18)
- Branch: `engineering-architecture-slate-2026-12-27`
- Head: `e77ed09c41971d3208715ead26d22c0dda7e1eba`
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`
- State: open, draft, unmerged.
- Changed paths: exactly the five existing Markdown architecture/rolling-slate documents.

Exact source blobs:

| Artifact | Path | Blob |
|---|---|---|
| Host-generation / processor-policy ADR | `Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e` |
| Capability crosswalk / roadmap | `Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `fa3f45d381713adf980d66b54cd410c170032265` |
| P6-A / P6-B specification | `Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a` |
| Qualification route inventory | `Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9` |
| Engineering rolling slate | `Projects/LocalAI_MainProject/ENGINEERING_ROLLING_SLATE.md` | `d7ada571d90752b7e67d478bbc4e3b6a6be0f320` |

QC review:
- Review ID: QC-ENG-ARCH-004
- OM Order: OM-ORD-010
- Report: `QC_ENGINEERING_ARCHITECTURE_PM07_DELTA_REVIEW_2026-12-28.md`
- Branch: `qc-source-inventory-2026-12-27`
- Blob: `fe66dc52b1d294bc76effd324419afba817f8d70`
- PM-facing Issue #5 report comment: [8136332060](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136332060)
- Overall disposition: PARTIAL.

OM handoff-format assessment:
- OM-ORD-011, Issue #5 comment [8136088184](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136088184).
- Its recommendation is concise trigger plus authoritative links and exact pins; fuller pasted content is a fallback where nuance is not preserved. This PM decision retains the complete pin set below for a high-consequence architecture handoff.

Prior Design report:
- OM-ORD-007 / OM-TRACK-008, Issue #5 comment [8135371434](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8135371434).
- That review was limited to UX corrections at earlier head `036816e2ca1b0b208aacc3e13b7316ef8915d175`; it is not silently extended to this technical owner-death issue or the current head.

OM must re-fetch PR metadata, base, changed-file list and all five blobs immediately before dispatch. Stop if any pin differs. Design must independently confirm the receipt and exact target pins before review.

## 3. Design assessment questions

Design is to provide a product/system-level recommendation for the intended lifecycle when a coordinator owner dies while an inference child may be active. Evaluate the following without treating any option as already selected.

### A. Recovery and containment model

Compare at least these directions:

1. **Long-lived trusted recovery steward/supervisor:** a separate trusted component deliberately retains the required Job Object and exact process handles across request-coordinator failure, observes child termination and records evidence. Assess the user/product benefits, added service/lifecycle/availability complexity, authority boundaries, and the failure case where the steward itself terminates or becomes unavailable.
2. **Sole-owner kill-on-close with independent post-exit reconciliation:** allow the final owner handle to close, terminate the contained child and destroy the Job Object, then have a later coordinator establish exact child exit and attempt outcome from an independent durable/reopenable evidence path. Assess whether this can satisfy the required evidence without relying on the destroyed Job Object, including the create/assign/durable-record crash gaps.
3. **Alternative lifecycle/containment design:** propose another approach where appropriate. It must state how it prevents an inference child from escaping containment, how exact child identity survives owner death, how a subsequent coordinator proves exit, and how the design behaves if any observer/handle/evidence path is unavailable.

For each direction, identify normal operation, coordinator crash, steward/supervisor crash (if applicable), ambiguous child identity, uncertain exit, and recovery restart. State which state remains blocked and what evidence is required to release the host generation lane.

### B. Process termination policy

Clarify the intended role of termination:
- Is `KILL_ON_JOB_CLOSE` an emergency containment safeguard only, a normal coordinator-crash policy, or part of a broader supervisor-owned lifecycle?
- Should explicit child termination be the last-resort action after a safe graceful-stop/reconciliation attempt, rather than the normal recovery path?
- What minimum proof must exist before a specific child may be forcibly terminated? Consider exact process-creation identity, retained/reopened process handle, verified workload/attempt linkage and verified containment. Do not authorize name-only or PID-only termination.
- What does the application report when termination was requested but exact exit cannot be verified?
- Must `InterruptedOwnerDeath` remain the outcome even when cleanup kills the child, rather than representing process termination as successful workload completion?

Design may recommend that termination is appropriate as a fail-safe, but must distinguish automatic job termination from an explicit recovery decision and from proof of completed cleanup.

### C. Product behavior and user-visible recovery

Specify the user-visible/product behavior for:
- coordinator loss while a child continues or may continue;
- automatic containment/termination with incomplete exit evidence;
- recovery by a separate steward or a later coordinator;
- unresolved identity, unavailable steward, lost process handle or ambiguous exit;
- safe restoration of the benchmark processor policy and reopening the host generation lane.

The application must never imply that the workload completed successfully merely because the child was terminated or disappeared from a process listing. It must not silently retry the inference. Keep the request/attempt history and interrupted result visible and reconcilable.

### D. Design recommendation and decision criteria

Give a preferred direction and the reasons. State which guarantees are mandatory versus acceptable operational trade-offs. Identify any assumptions that require Engineering proof or QC source/test challenge. Do not choose between Windows APIs on undocumented grounds.

Design is not expected to invent a fourth option merely to avoid a difficult trade-off. It is expected to make the architectural choice and articulate consequences clearly enough for Engineering and QC to work against it.

## 4. Scope and prohibitions

This is a focused architecture/product-design assessment only. Design must not:
- edit Engineering's five source documents;
- decide unverified Windows Job Object/process-handle semantics as fact;
- prescribe implementation code or test harness changes;
- run tests, start/stop/inspect target processes, or perform workstation operations;
- provision ProgramData, Mutex, ACLs, keys or certificates;
- change power settings, runtimes, models, APIs, inference, benchmark/queue/campaign or RAG state;
- authorize implementation, merge, release or Executioner work.

The accepted Design v0.1 baseline remains untouched. PM Decision 07 and OM-ORD-009 remain in force for their prior bounded scope; this assessment does not supersede their other open items. PR #18 remains open, draft and unmerged.

## 5. Deliverable and next gate

**Recipient:** PM, directly on Issue #5.  
**Deliverable:** a concise recommendation with a comparison table, preferred lifecycle model, termination-policy statement, user-visible recovery states, unresolved assumptions and explicit technical questions for Engineering/QC. Link the full report from the Issue #5 comment and add a PR #18 tracking notice.  
**Timing/stop:** Design reviews only the exact pinned revision above and the targeted owner-death/Job Object lifecycle issue. Stop after delivering the report. Do not edit Engineering sources.

After Design reports, PM will decide whether to:
- direct Engineering to revise the five-document architecture contract with one selected strategy;
- request an Engineering feasibility note first; or
- reject the current P6-B owner-death architecture direction and require a broader redesign.

Any further QC review must be separately dispatched by OM against the exact resulting revision. No automatic acceptance or implementation authority follows from the Design report.

## 6. Authorization

OM-ORD-012, when dispatched, authorizes Design assessment only. No source change, implementation, test execution, target operation, process start/stop, ProgramData/Mutex/ACL/key provisioning, power-setting operation, model/runtime/API/inference, qualification/benchmark/queue/campaign/RAG operation, merge/release or Executioner work is authorized.

## 7. PM publication

This decision is published on branch `project-continuity-context-2026-12-26`. Its exact blob identity is recorded by the containing Git tree and rolling PM records. OM's dispatch and Design's receipt are separate records and must not be presumed complete until re-fetched and verified.
