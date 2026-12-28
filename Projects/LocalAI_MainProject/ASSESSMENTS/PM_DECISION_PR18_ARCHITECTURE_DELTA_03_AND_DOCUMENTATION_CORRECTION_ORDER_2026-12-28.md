# PM Decision — PR #18 architecture delta review 03 and bounded correction order

**Document ID:** PM-DECISION-2026-12-28-07  
**Date:** 2026-12-28  
**Status:** Controlling PM disposition and bounded documentation/test-contract correction order  
**Repository:** `ianbencher-hash/localai`  
**Controlling prior decision:** PM Decision 2026-12-28-06, blob `a077a5326556dccee28199abb454f912d27cd1d5`

## 1. Decision

PM accepts Design's OM-ORD-007 confirmation as complete for its four scoped UX questions. PM accepts QC's OM-ORD-008 report, QC-ENG-ARCH-003, as an independent and materially supported **PARTIAL** review.

The current Engineering candidate has made substantial progress. The two-stage eligibility contract, replay/retry identities, Busy/OutcomeUnknown presentation, Open WebUI availability distinction, Open AI Assistant fallback, Mutex exception flow, protected owner-enrollment location, HGC-owned ProcessFactory, process-creation-gap recovery, T19 alternatives and 75-test accounting are present. The independent structural regressions also remain correct.

The remaining issues are material to the safety and testability of the proposed architecture. **Final architecture acceptance is withheld.** PM directs one further bounded, documentation-only Engineering correction under **OM-ORD-009**, to be registered and dispatched by the Order Manager against the exact source revision in §2. Engineering must acknowledge the pins and scope before editing.

This is not implementation authorization. No proposed test is treated as executed evidence.

## 2. Exact reviewed revision and review records

PR #18 is open, draft and unmerged at:

- Branch: `engineering-architecture-slate-2026-12-27`
- Head: `036816e2ca1b0b208aacc3e13b7316ef8915d175`
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`
- Changed paths: exactly the five existing Markdown architecture/rolling-slate documents.

Exact source blobs:

| Artifact | Path | Blob |
|---|---|---|
| Host-generation / processor-policy ADR | `Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `25f09190b0cc05ec1389066460a10c708003334d` |
| Capability crosswalk / roadmap | `Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `ec383434e455b9a65a837b6d211186fb3fd87d17` |
| P6-A / P6-B specifications | `Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `7078887a044770e466bb3dcdb2c0f27bcdedb048` |
| Qualification route inventory | `Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `5f417089d32af1464784c18a972791250aa5f732` |
| Engineering rolling slate | `Projects/LocalAI_MainProject/ENGINEERING_ROLLING_SLATE.md` | `940e5e994aae54750a10c16483a97756de1af088` |

OM must re-fetch PR #18, its base, changed-file list and all five blobs immediately before dispatch. A moved head, changed base or mismatched blob invalidates this order's starting pin and requires a new PM/OM pin before edits. Do not edit another revision under these pins.

Review records:
- Design OM-ORD-007 / OM-TRACK-008: Issue #5 comment [8135371434](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8135371434); PR notice [8135371906](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8135371906).
- QC OM-ORD-008 / OM-TRACK-009: Issue #5 report [8135458191](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8135458191).
- Full QC report: `QC_ENGINEERING_ARCHITECTURE_PM06_DELTA_REVIEW_2026-12-28.md`, branch `qc-source-inventory-2026-12-27`, blob `93df78cd566438b8323b5ab51cecdaae75620805`.

## 3. Departmental dispositions

### 3.1 Design

**Accepted / complete for OM-ORD-007.** The following four UX areas are confirmed consistent across the pinned five-document candidate:

1. Intrinsic action eligibility is resolved before host admission can return Busy.
2. Same-pair replay is distinct from explicit Retry and uses the prescribed request/attempt identities.
3. Busy and OutcomeUnknown have distinct user-facing meanings, preservation and retry actions.
4. Open WebUI application availability is distinct from support for its direct-runtime LocalAI route; **Open AI Assistant** is the explicit supported alternative.

This is a scoped UX confirmation only. It is not technical proof, final architecture acceptance or implementation authorization. No repeat Design review is required by OM-ORD-009 unless Engineering changes the user-facing contract in §§3.1–3.4 or OM identifies a material UX regression.

### 3.2 Quality Control

**Accepted as PARTIAL.** PM adopts QC's findings and evidence boundary:

- Eligibility-before-Busy contract: PASS; proposed test coverage incomplete.
- Request lifecycle contract: consistent; proposed test oracles incomplete.
- Open WebUI/AI Assistant contract and T19 alternatives: PASS at design level; actual boundary mediation or effective prevention remains a hard future P6-B gate.
- Mutex/owner enrollment: materially improved; exact principal/object/rights policy is not yet enumerated, and integrity-key custody must be resolved before implementation.
- ProcessFactory ownership and negative classes: PASS at contract level; suspended process creation is not mandatory enough for the declared host.
- Owner-death recovery: core contract is present; T36 fault points and terminal evidence need expansion.
- Test accounting: 31 P6-A and 44 P6-B IDs are consecutive and unique; all 75 are proposed and unexecuted.
- Regression checks: 46 capabilities, 70 requirements, 159/159 exact direct pairs, zero unmapped direct product requirements, roadmap 29/10/5/2, all four RPG capabilities Later release/outside R1, and all 25 Qwen35Inference actions remain correct.
- P6 §10 order/preservation: PASS.
- Slate §§16.8 and 17.7: stale live-handoff wording remains.

The full QC report is controlling evidence of QC's detailed analysis; this PM disposition does not convert any static check into runtime evidence.

## 4. Required OM-ORD-009 correction scope

One coherent documentation and proposed-test-contract correction only, on the same five pinned Markdown paths in the existing PR #18 branch.

### 4.1 Mandatory suspended process creation for the declared host

The documented target is Windows PowerShell 5.1 / .NET Framework 4.8. PM selects the native Windows `CreateProcessW` path with `CREATE_SUSPENDED` as the specified R1 process-creation path.

The normative sequence must be unambiguous:

1. Persist and flush `ProcessLaunchIntent` and frozen workload identity before attempting creation.
2. Create the child with `CreateProcessW` and `CREATE_SUSPENDED`; retain the exact process and primary-thread handles and process-creation identity.
3. Assign the still-suspended process to its dedicated non-breakaway Job Object.
4. Verify job membership and required job limits while the primary thread remains suspended.
5. Persist and flush the exact `ProcessStartedInJob` identity/evidence.
6. Only after successful verification and durable recording, call `ResumeThread`.

An unsuspended `System.Diagnostics.Process.Start` path or any other unsuspended fallback is prohibited. Do not rely on `ProcessStartInfo.StartSuspended`, which Microsoft documents for .NET 11, not the target .NET Framework 4.8 runtime. If the approved native API, job assignment, membership verification or durable-record step is unavailable or fails, do not resume or run the child. Safely terminate only through the retained exact process handle/creation identity; if safe termination or identity reconciliation cannot be established, retain `ChildStateUnknown/BlockedUnresolved` and block restoration and new generation. Never stop a process by name or PID alone.

Add explicit positive ordering assertions and negative unsupported-API / assignment-failure / membership-verification-failure assertions to the proposed P6-B process tests. The source references for this choice are listed in §7.

### 4.2 T36 — explicit owner-death fault injection and terminal evidence

Expand P6B-T36 to inject abrupt coordinator-owner termination at each distinct transition:

- after durable `ProcessLaunchIntent`, before process creation;
- after successful suspended creation, before durable process identity recording;
- after Job Object assignment, before membership/started-in-job evidence is durable;
- after durable `ProcessStartedInJob`, before `ResumeThread`;
- immediately after resume while the child is active;
- after child exit but before terminal attempt evidence is durably committed.

For each relevant point, assert that recovery either identifies and reconciles the exact child or retains a blocking unknown state. The complete terminal/interrupted-attempt evidence must include the exact campaign/qualification/workload/attempt identity, child process-creation identity, whether the child was contained, exit state, exit code and termination reason where available, output/stream digest or explicit unavailable state, an `InterruptedOwnerDeath` outcome, journal durability/verification, and processor-policy restoration status. No restoration or subsequent generation may proceed while child state or the attempt remains unresolved. Do not infer a clean outcome from process-name/PID absence or missing output alone.

### 4.3 Request lifecycle tests — T37, T38 and T43

Preserve the existing identity contract and strengthen its proposed tests:

- **T37/T38 repeated sequence:** exercise at least Busy → explicit Retry → Busy → explicit Retry, retaining the same `RequestId` and exact payload/hash. Every Busy result and every explicit retry must have a distinct `AdmissionAttemptId`. Replay of an existing `RequestId + AdmissionAttemptId` pair must reconcile the same attempt idempotently and must not allocate a new attempt or dispatch.
- **T43 authoritative no-handoff oracle:** define the durable evidence emitted by the actual HTTP generation-transport boundary and actual OS process-creation boundary. The oracle must prove whether a handoff/creation call was actually entered or completed for the exact attempt; bind that evidence to `RequestId`, `AdmissionAttemptId`, any `DispatchId`, route/workload identity and the actual-boundary counters. Missing logs, missing output, missing dispatch records or absence of a wrapper event are not proof of no handoff. Only an authoritative terminal no-handoff result from the relevant actual boundary can permit a second dispatch after explicit user Retry. Any lost, incomplete or ambiguous boundary result remains `OutcomeUnknown` and must not permit resubmission.
- Assert the exact point at which `DispatchId` is created and its relationship to durable handoff evidence and both actual-boundary counters. Keep HTTP and process starts as separate actual-boundary oracles.

### 4.4 Stage 1 precedence test — add P6B-T45

Add a dedicated proposed test that holds the host generation lane occupied while independently injecting each Stage 1 outcome: permission denial, integrity/health/recovery blocker, unsupported or unavailable route, disabled action, unsatisfied setup prerequisite, and manual-use-only qualification state. Each case must return its intrinsic denial/unavailable/setup/manual-only result rather than Busy and must not proceed to host admission or generation dispatch. Also verify that an otherwise eligible non-generation read/view operation remains available. This tests the precedence already accepted by Design; it does not change the UX contract.

The resulting proposed inventory must contain **31 P6-A tests and 45 P6-B tests, 76 total**, with unique, consecutive IDs. Existing IDs are preserved except for the explicit T45 addition; T36, T37, T38 and T43 are expanded. None of these test contracts is considered executed.

### 4.5 Mutex/owner-enrollment principal × object × rights matrix

The ADR and P6 specification must contain one normative, explicit matrix rather than referring generically to an “exact approved principal/right policy” in an external record.

Enumerate every approved principal by identity/class and SID source, and every protected object separately:
- the versioned Global Mutex;
- ProgramData parent/root directories;
- the owner-enrollment directory and record;
- the transaction-journal directory;
- journal, temporary and replacement files.

For every principal/object pair, state the object's owner, exact allow-rights, prohibited rights, inheritance/protection behavior and operational purpose. At minimum, distinguish the enrolled runtime owner SID, SYSTEM, the explicitly designated provisioning principal, each specifically required OS/service principal, and all other principals. Do not use unspecified “approved services” or broad `Users`, `Authenticated Users` or `Everyone` grants. The runtime owner must remain read-only on the enrollment trust root and must not receive write, delete-child, owner-change or DACL-change rights there. Its Global Mutex rights must be limited to the exact operational rights required by the documented open/acquire/release/readback flow, not blanket FullControl. Journal write/replace permissions must not extend to the enrollment path. The table must specify inheritance and owner semantics at every parent and child boundary and identify the provisioning operation that applies it.

Where the final SID is host/user-specific, define the enrollment field and validation rule that resolves it; do not leave the principal identity as an unnamed placeholder. The matrix must be sufficiently concrete for P6A-T25/T26/T29/T31 to assert exact descriptors and for QC to challenge them.

### 4.6 Enrollment integrity-key custody

Replace the vague statement that integrity-key custody is merely a provisioning decision with an explicit architecture proposal for the trust mechanism. State whether the record uses a MAC, signature, or ACL-only trust boundary; where the verification/trust material resides; which principal can create/sign/rotate it; which runtime principal can verify it; how provisioning, rotation, revocation, backup/recovery and key loss are handled; and what tamper/compromise conditions fail closed.

A digest stored beside freely replaceable content is not authentication. The runtime owner must not be able to rewrite both the owner record and the material used to validate it. If Engineering recommends ACL-only protection, clearly delimit the threat model and remove any claim that an unauthenticated digest proves origin/authenticity. This is an architecture proposal for QC and PM review, not authority to provision a target key or install certificates. Final custody/rotation approval remains a prerequisite to any P6-A implementation authorization.

### 4.7 Engineering rolling-slate status

- Mark §16.8 explicitly as a historical handoff snapshot for the prior correction cycle; preserve its historical facts but do not present the old OM-ORD-006 / OM-TRACK-005/006 state as current.
- Update §17.7's final handoff/status wording to record that OM's pin and OM-ORD-007/008 dispatches and reports are complete, Design confirmed its scoped UX corrections, QC delivered QC-ENG-ARCH-003 PARTIAL, and this PM decision now directs OM-ORD-009. Preserve historical evidence and the no-implementation boundary.
- Reconcile all current references to the P6 test totals and IDs to 31/45/76. Continue to record the slate's own blob identity externally, never inside itself.

No other architecture scope or accepted baseline is reopened. The accepted Design v0.1 artifact remains untouched.

## 5. Responsible parties and post-correction gates

**Order Manager:** register and dispatch OM-ORD-009. Pin this decision, the exact PR #18 head/base and all five starting blobs. Obtain Engineering's explicit receipt before any edit. Re-check the pins immediately before dispatch; do not route a moved revision.

**Engineering:** make one coherent documentation-only correction to the five existing Markdown files. Keep PR #18 open, draft and unmerged. Report the exact resulting head/base, five blob identities, changed paths/diff scope, test IDs/counts, selected ACL/integrity proposal and remaining unknowns. Stop for OM/PM review.

**Order Manager after submission:** independently re-fetch the new PR head, base, changed-file list and all five blobs; record exact pins before requesting review.

**QC after OM pin:** perform an independent exact-head delta review of suspended process creation and ordering, T36 fault points/evidence, T37/T38/T43 request oracles, T45 Stage 1 precedence, the principal/object/rights matrix, integrity-key custody proposal and slate/test-total corrections. Reconfirm the unaffected ARCH-01/02/06 structural checks. QC does not execute tests or target operations under this order.

**Design:** OM-ORD-007 is complete. No repeat Design review is needed unless the correction changes the four user-facing contracts or another material UX behavior; any such change requires a narrowly scoped, newly pinned Design review.

**PM:** independently review the exact corrected revision and QC report. PM alone retains final architecture acceptance and authority to issue a later implementation order.

## 6. Authorization and stop boundary

OM-ORD-009 authorizes **documentation and proposed-test-contract corrections only** in the five existing PR #18 Markdown files.

It does not authorize:
- source-code, PowerShell/BAT, configuration, installer, launcher or test-harness implementation;
- constructing or executing P6-A/P6-B tests, or validating tests against the user's workstation;
- creating, starting, stopping or inspecting any target process, inference child, model/runtime or workload;
- ProgramData/Mutex provisioning, ACL changes, key/certificate provisioning or rotation on the target;
- Windows power-setting operations;
- API requests, inference, smoke, qualification, benchmark, campaign or queue execution;
- modification of the prepared 72-job campaign, RAG corpus/index or `E:\RAG`;
- state migration/reset, merge, release or any Executioner work.

PR #18 must remain open, draft and unmerged. P6-A implementation requires a separate future PM order and independent verification before any P6-B implementation order. The actual Open WebUI request-boundary mediation or effective-prevention proof remains a hard future P6-B acceptance gate. No static review, document correction, proposed test or CI result substitutes for target evidence or PM authorization.

## 7. Technical references

- Microsoft Learn, [Process Creation Flags — `CREATE_SUSPENDED`](https://learn.microsoft.com/en-us/windows/desktop/ProcThread/process-creation-flags): the primary thread is created suspended until `ResumeThread`.
- Microsoft Learn, [CreateProcessW](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw): native Windows process creation and retained process/thread handles.
- Microsoft Learn, [AssignProcessToJobObject](https://learn.microsoft.com/en-us/windows/win32/api/jobapi2/nf-jobapi2-assignprocesstojobobject): assigns a process to a Job Object; its documentation identifies suspended creation as the supported way to assign before workload execution where required by job security limitations.
- Microsoft Learn, [ProcessStartInfo.StartSuspended](https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.processstartinfo.startsuspended): the documented property applies to .NET 11, not the project's declared .NET Framework 4.8 target.

## 8. PM publication record

This decision is published on branch `project-continuity-context-2026-12-26`. Its exact blob identity is recorded by the containing Git tree, PM_STATE, the continuity index and the Issue #5 PM notice. The rolling PM state must be fetched back after update. The OM dispatch is a separate subsequent record and must not be reported as complete until observed and verified.
