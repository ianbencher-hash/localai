# PM Decision — Host Process Steward R1 direction and Engineering feasibility gate

**Document ID:** PM-DECISION-2026-12-28-09  
**Date:** 2026-12-28  
**Status:** Controlling product-direction decision and bounded Engineering feasibility-assessment order direction  
**Repository:** `ianbencher-hash/localai`  
**Related decisions:** PM Decision 2026-12-28-07 (`6bb0c01fa3049840eaddd085b118f626125248fc`); PM Decision 2026-12-28-08 (`63a52eaeba63b35b6e5bdd0b4a04b936473f99db`)

## 1. Decision

PM accepts Design's OM-ORD-012 assessment as the product/system recommendation for R1, subject to a separate Engineering feasibility assessment and independent QC challenge.

**Selected R1 direction: Model A — a long-lived, owner-authorized Host Process Steward is the authoritative lifecycle owner for R1 process workloads.**

- The steward is the actual trusted ProcessFactory/lifecycle authority from before process creation through exact child exit observation and durable terminal evidence. It is not a watcher attached after a transient coordinator has launched a child.
- Request/campaign coordinators submit typed, immutable workload requests and consume status/evidence. They do not own the Job Object lifetime, process/thread handles or arbitrary process-start authority.
- The steward must remain alive across ordinary request/campaign coordinator loss. Its availability and healthy identity are admission prerequisites for process-based R1 workloads.
- On coordinator loss, the operation becomes interrupted/recovery-required. The steward supervises the exact child, uses a supported workload graceful-stop path where one exists, and may use explicit termination only as last-resort cleanup after identity/containment proof and a bounded graceful-stop/reconciliation opportunity.
- The original RequestId, DispatchId, WorkloadId and AttemptId remain bound to the interrupted attempt. Recovery must not silently create a replacement attempt or represent cleanup termination as successful workload completion.
- `KILL_ON_JOB_CLOSE` is an emergency containment safeguard for unexpected steward/last-handle failure. It is not the ordinary response to request-coordinator failure, not an exit observer and never proof of exact child exit.
- If the steward itself fails and no independent, trusted evidence proves exact child exit, R1 remains `ChildStateUnknown/BlockedUnresolved`. No processor-policy restoration, host-generation release or new generation is permitted. This potentially prolonged/manual-recovery hold is an **accepted R1 availability trade-off** rather than an excuse to infer success.

**Model B is rejected as a stand-alone R1 recovery design.** Sole coordinator ownership plus kill-on-close and unspecified later rediscovery does not provide the required exact exit-observation path.

**Model C, a second independent exit witness, is deferred and is not mandatory for R1.** It may be proposed later if PM changes the R1 availability requirement to demand automatic recovery after steward failure. Its extra trusted component, handle custody and independent failure boundary must then receive a separate PM decision. Do not quietly add it to R1 or let it emerge as an undocumented implementation workaround.

This decision is product/system direction only. It does not claim the steward design is technically feasible or validated. Engineering must answer the feasibility questions below; QC must independently challenge that answer. Final architecture acceptance remains withheld.

## 2. Review evidence and exact source revision

### 2.1 QC-ENG-ARCH-004

QC's independent PM07 delta report is **PARTIAL**:
- Review ID: QC-ENG-ARCH-004; OM-ORD-010 / OM-TRACK-011.
- PM-facing Issue #5 comment: [8136332060](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136332060).
- Full report branch: `qc-source-inventory-2026-12-27`.
- Report blob: `fe66dc52b1d294bc76effd324419afba817f8d70`.

QC passes the suspended creation sequence, T37/T38, T43, T45 and the 31/45/76 proposed-test accounting at contract level. It retains three material partial areas:
1. T36 / Job Object lifetime: sole-owner `KILL_ON_JOB_CLOSE` destroys the Job Object on final handle close, while the next coordinator is told to inspect/reconcile it; no surviving observer or alternative exact-exit evidence path exists.
2. Mutex provisioning matrix: the designated non-SYSTEM virtual service principal is expected to create parent directories owned by SYSTEM, but lacks the authority/privilege to set SYSTEM as owner.
3. Enrollment integrity/key custody: a signed old record can be replayed because no independent monotonic high-water/revocation state is defined; the persisted CNG private-key object's owner/DACL/provider support/readback and negative-test contract are incomplete.

QC's handoff-format recommendation is separately recorded and agreed with OM: concise trigger plus authoritative links/exact pins as the default; excerpts where material nuance is not preserved; full report only where sources are unavailable or materially incomplete. This workflow recommendation does not alter review independence or evidence requirements.

### 2.2 Design OM-ORD-012

Design's report:
- Receipt: Issue #5 comment [8136697673](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136697673).
- Full assessment: Issue #5 comment [8136757191](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136757191).
- PR tracking notice: [PR #18 comment 8136757686](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8136757686).

Design recommends Model A for R1, rejects Model B as a complete standalone contract, and identifies Model C as the stronger but more complex resilience extension. It distinguishes coordinator loss from steward loss, automatic containment from observed child exit, and termination requests from confirmed exit. Design does not claim Windows API verification or implementation feasibility.

### 2.3 Current Engineering candidate

PR #18 was independently re-fetched during this PM review:
- Branch: `engineering-architecture-slate-2026-12-27`.
- Head: `e77ed09c41971d3208715ead26d22c0dda7e1eba`.
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`.
- State: open, draft, unmerged.
- Changed paths: exactly the five existing Markdown documents.

All five source files were fetched at the exact head and their returned blob identities match:

| Artifact | Path | Blob |
|---|---|---|
| Host-generation / processor-policy ADR | `Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e` |
| Capability crosswalk / roadmap | `Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `fa3f45d381713adf980d66b54cd410c170032265` |
| P6-A / P6-B specifications | `Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a` |
| Qualification route inventory | `Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9` |
| Engineering rolling slate | `Projects/LocalAI_MainProject/ENGINEERING_ROLLING_SLATE.md` | `d7ada571d90752b7e67d478bbc4e3b6a6be0f320` |

Prior QC-reviewed head: `036816e2ca1b0b208aacc3e13b7316ef8915d175` (QC-ENG-ARCH-003 / OM-ORD-008). QC-ENG-ARCH-004 reviewed the current Engineering submission at `e77ed09c41971d3208715ead26d22c0dda7e1eba`. No source revision is approved for further editing by this decision.

## 3. Engineering feasibility note — next bounded task

PM directs the Order Manager to register and dispatch **OM-ORD-013** to Engineering for a **read-only architecture feasibility assessment**, not a source correction.

Engineering must acknowledge the exact pins and scope before starting. The note must answer:

### 3.1 Host Process Steward feasibility and lifecycle

1. Can the steward be separated from transient request/campaign coordinators and retain the Job Object and exact process/thread handles across ordinary coordinator loss? Define whether it is a Windows service, a user-session process or another host component. Explain why its identity/lifetime actually survives the relevant coordinator failure modes.
2. Define the full lifecycle authority boundary: typed IPC/API input; workload/manifest/attempt validation; ProcessFactory ownership; Job Object creation/configuration; suspended child creation; Job assignment/membership/limits; durable ProcessStartedInJob; ResumeThread; output capture; graceful-stop request; last-resort exact-child termination; exit observation; terminal evidence. Identify which component performs each step and which handles it retains.
3. Define handle inheritance, duplication, ACL/access rights, service identity, process/thread/Job Object handle lifetime and cleanup. The steward must not expose arbitrary process-start authority to route callers.
4. Preserve the existing owner-SID boundary for processor-policy restoration. The steward may hold process-supervision authority, but must not implicitly gain cross-SID power restoration, owner-enrollment signing/rotation, or unrestricted journal-owner authority. Explain how a same-owner recovery coordinator receives exact exit evidence and restores AC/DC only under the existing authorized SID rules.
5. Define coordinator-loss detection and idempotent handoff without changing RequestId, DispatchId, WorkloadId or AttemptId. No silent retry, duplicated workload or unattended child.
6. Define steward startup, health, upgrade, restart and shutdown behavior. A process workload must not launch while the steward is unavailable or unhealthy. If the steward fails mid-run, specify the automatic kill-on-close consequence and the conservative blocked state when exact exit evidence is unavailable.
7. Explicitly identify the crash windows that remain unrecoverable in Model A after steward failure, especially creation/assignment/evidence gaps. Do not claim that a destroyed Job Object can be reopened or inspected. Do not infer exact exit from process-name/PID absence, kill-on-close configuration, or missing output.
8. Distinguish ordinary coordinator loss from steward loss. Explicit child termination is last-resort cleanup only after a bounded graceful-stop/reconciliation opportunity, with exact process-instance and workload/attempt linkage plus verified containment. If identity/containment is ambiguous, do not target a process. A termination request is not proof of exit.
9. State whether the accepted R1 fail-closed/manual-recovery hold after steward failure is implementable without bypassing the same-owner power-policy rules. If not, identify the exact policy conflict and stop; do not silently promote Model C or invent a cross-SID administrator override.

### 3.2 QC's remaining Mutex provisioning inconsistency

Propose a realizable least-privilege object-creation path that satisfies the matrix's SYSTEM-owner requirements:
- The current matrix expects SYSTEM to own selected ProgramData parent directories, but assigns creation to non-SYSTEM `NT SERVICE\\LocalAIEnrollmentProvisioner` without `WRITE_OWNER` or `SeRestorePrivilege`.
- Identify the actual creation principal/token for each parent and child, its exact required privilege/rights, the object owner produced, the subsequent DACL application/readback step and failure behavior.
- Consider a narrowly scoped SYSTEM-context bootstrap/provisioning step rather than granting a general service privilege. If another approach is recommended, explain why it can set the required owner without broadening authority.
- Keep the runtime owner read-only on the enrollment trust root. Journal write/replace rights must not extend to enrollment.

Engineering must not change the matrix merely to make the current impossible sequence appear valid.

### 3.3 Enrollment anti-rollback and CNG key-object protection

Provide a concrete, internally consistent proposal for:
- a monotonic enrollment revision/high-water mark and revocation state held outside the signed record, with a named trust boundary, authorized writer, integrity/authenticity mechanism, backup/recovery and rollback behavior;
- how the design detects replay of an older still-valid signed owner-enrollment record, including replay of trust metadata itself;
- the persisted CNG private-key object's owner, DACL, provider, machine/user scope, creation principal, signing principal, verification principal, non-exportability/no-export policy, rotation/revocation and key-loss behavior;
- provider support checks and actual security-descriptor property readback, with fail-closed outcomes if the Framework 4.8/CNG provider cannot satisfy the required rights and non-exportability;
- proposed negative tests for unauthorized signing, private-key export/access, wrong/revoked key, old signed-record replay, high-water rollback, key ACL mismatch, rotation and loss.

QC must be able to test the proposal against explicit object/identity/rights and trust-state facts, not an assertion that the record is signed.

### 3.4 Evidence and deliverable

Deliver one coherent feasibility note directly to PM on Issue #5. It must contain:
- the exact reviewed source pins and prior review;
- a component/authority/handle ownership diagram or equivalent table;
- lifecycle sequence and crash-window matrix;
- steward availability and failure behavior;
- same-SID power restoration boundary;
- proposed resolution to both QC security gaps;
- exact proposed test oracles/negative cases, explicitly unexecuted;
- assumptions requiring authoritative Windows/.NET API verification;
- a clear PASS / PARTIAL / NOT FEASIBLE assessment per section;
- a statement that no PR source edit, test, harness, implementation or target operation was performed.

Do not edit PR #18 under this order. Do not update the five Engineering source files. Stop after submitting the feasibility note.

## 4. Subsequent QC gate

After Engineering delivers the note, OM must pin its exact report blob and source revision, then dispatch a new independent QC review. QC must challenge:
- whether Model A really survives ordinary coordinator loss with the specified handle ownership;
- whether steward loss and kill-on-close are correctly modeled, including the exact unrecoverable evidence cases;
- whether process-start/assignment/resume and termination rights are least-privilege and identity-bound;
- whether process steward authority is separated from same-SID processor-policy restoration, enrollment signing and journal ownership;
- whether the proposed SYSTEM-context provisioning path is realizable and least-privilege;
- whether high-water/revocation state is genuinely rollback resistant;
- whether the CNG private-key object security and provider behavior are testable on the declared target;
- whether all negative test oracles prove actual boundaries rather than relying on wrapper logs or missing observations.

QC must issue independent per-area dispositions and identify unsupported assumptions. No QC test execution, harness construction, target operation or implementation is authorized.

Design's OM-ORD-012 assessment is accepted as the product recommendation. No additional Design review is required unless the feasibility response materially changes user-visible lifecycle behavior or the selected Model A trade-off.

## 5. Preserved decisions, unresolved gates and scope boundary

- PM Decision 07 remains in force for the 31 P6-A / 45 P6-B / 76 proposed-test inventory and its test-contract corrections. QC-ENG-ARCH-004 accepted those areas at proposed-test level.
- PM Decision 08 is resolved for product direction by this decision; its exact-evidence/termination policy is retained as specified here.
- PM Decision 06's accepted UX contracts and the accepted Design v0.1 baseline remain unchanged.
- The actual Open WebUI request-boundary mediation or effective direct-path prevention remains a hard future P6-B acceptance gate.
- The exact integrity-key custody and anti-rollback design, and the SYSTEM-owner provisioning contradiction, remain unaccepted until Engineering proposes and QC independently reviews a feasible resolution.
- No final architecture acceptance is granted by this decision. A later PM review of Engineering feasibility and QC findings is mandatory before any source-correction order or implementation phase.

The intended OM-ORD-013 scope is a **read-only Engineering feasibility note only**. This PM decision directs OM to register and dispatch that order; it does not itself constitute the OM dispatch or Engineering receipt. It does not authorize source edits, implementation, PowerShell/BAT/configuration/installer/launcher changes, test or harness execution, target process inspection/start/stop, ProgramData/Mutex/ACL/key/certificate provisioning, Windows power operations, API requests/inference, model/runtime, qualification/benchmark/queue/campaign, RAG corpus/index changes, merge/release or Executioner work. PR #18 remains open, draft and unmerged.

## 6. Technical evidence references

- QC-ENG-ARCH-004 full review: `QC_ENGINEERING_ARCHITECTURE_PM07_DELTA_REVIEW_2026-12-28.md`, branch `qc-source-inventory-2026-12-27`, blob `fe66dc52b1d294bc76effd324419afba817f8d70`.
- Design OM-ORD-012 assessment: Issue #5 comment `8136757191`.
- Microsoft Job Object last-handle/kill-on-close behavior is cited in QC-ENG-ARCH-004 §§5/14 and Design's report; exact target behavior remains subject to independent implementation/verification.
