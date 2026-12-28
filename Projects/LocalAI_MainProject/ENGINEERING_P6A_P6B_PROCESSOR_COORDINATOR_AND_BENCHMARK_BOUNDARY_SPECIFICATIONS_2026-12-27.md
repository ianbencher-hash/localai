# Engineering Architecture Deliverable D — P6-A and P6-B Package Specifications

**Document ID:** LOCALAI-ENG-P6-SPECS-001  
**Version:** 0.1.0  
**Owner:** Engineering  
**Status:** Proposed implementation specifications for PM review and independent QC challenge; no implementation order  
**Date:** 2026-12-27  
**Controlling authority:** PM-DECISION-2026-12-27-04  
**Prerequisites:** accepted Design LOCALAI-PRODUCT-GOALLINE-001 v0.1.0; PM Decision 2026-12-27-03; ADR-ENG-001

## 1. Package relationship and acceptance gate

P6 is split into two separately testable packages:

- **P6-A — Shared Host Generation and Processor Policy Coordinator / Transaction Hardening.** Provides the host-wide arbitration primitive, short-lived interactive generation leases, exclusive benchmark-session leases, protected journal discovery, processor-policy apply/restore and owner-SID recovery rules.
- **P6-B — Mandatory Benchmark Execution Boundary.** Makes every supported benchmark and formal qualification generation route use P6-A, binds it to immutable campaign/qualification identities, and proves fail-before-inference across all routes.

P6-A is a prerequisite to P6-B. P6-B cannot be accepted as complete until P6-A is independently verified against its cross-root, cross-process/session, owner-SID, transaction and recovery acceptance suite. It is permissible to develop the two as tightly coordinated work, but implementation order and acceptance must preserve this dependency.

The present deliverables authorize architecture documentation only. This specification is not a PM implementation order. Executioner must not begin code changes from it until PM completes review, QC independently challenges the architecture, the owner resolves any owner-reserved matter, and PM issues a separate bounded implementation order.

## 2. Shared terminology and hard invariants

### 2.1 Terms

- **Host:** one physical Windows machine running supported LocalAI instances.
- **Workspace root:** one LocalAI installation/project root. Several roots may coexist on the same host.
- **Host Generation Coordinator (HGC):** the shared host-scoped admission service/object. It serializes all LocalAI generation operations and benchmark policy ownership.
- **Interactive lease:** short-lived HGC ownership covering one ordinary direct chat, workflow-stage or RPG generation operation.
- **Benchmark session lease:** exclusive HGC ownership covering one benchmark campaign or one formal qualification session, plus its processor-policy transaction and cleanup.
- **Processor transaction:** the AC/DC power-setting changes associated with one benchmark session.
- **Generation dispatch:** the point where a generation request is handed to the exact runtime transport. Runtime loading or static preflight is not itself a generation dispatch, but all LocalAI model generation requests require admission.
- **Formal qualification:** an explicitly scoped run whose generated outputs are collected as evidence to assess or qualify a model, runtime, configuration, role, task capability, drift, refusal or other model capability.

### 2.2 PM invariants, not optional design preferences

1. At most one LocalAI generation operation may be active on the host at any time.
2. At most one benchmark processor-policy lease may be active on the host.
3. The same host coordinator is contended by all supported LocalAI roots, processes and interactive sessions.
4. No ordinary LocalAI generation begins while a benchmark policy lease is active or while an unresolved processor transaction blocks the host.
5. Ordinary interactive chat/RPG never acquires or applies benchmark-only processor settings.
6. Every formal model-generation qualification run is benchmark-class, independent of its launcher/workspace/module.
7. Deterministic synthetic tests that make zero model-generation calls do not acquire or change processor policy.
8. Existing helper lock-before-baseline ordering is preserved. Baseline-read-before-lock is prohibited.
9. A durable, verified recovery journal exists before the first AC/DC setting write.
10. AC and DC are applied/restored independently. A conflict on one side does not suppress a safe restore attempt on the other.
11. No external value is overwritten. Compare-before-restore is mandatory.
12. A cross-SID process never adopts, overwrites or restores another SID's transaction.
13. Unresolved transaction state is durable, cross-root discoverable and blocks all LocalAI generation.
14. A Windows external actor may still race a power write. This residual limitation is documented and tested; no atomic compare-and-swap guarantee is claimed.
15. Campaign plans and historical attempts are immutable/append-only.

## 3. P6-A — Shared Host Generation and Processor Policy Coordinator / Transaction Hardening

### 3.1 Purpose and outcome

Provide one reliable host-scoped authority for generation admission and benchmark-only processor-policy ownership. It must replace the current per-workspace arbitration as the supported contract without removing the useful transaction safeguards already present in TemporaryProcessorCeiling.ps1.

P6-A provides:
- one host-wide arbitration object shared across roots/processes/sessions;
- short-lived interactive generation leases that never alter power settings;
- exclusive benchmark-session leases;
- owner- and process-bound recovery records;
- lock-before-baseline transaction order;
- journal-before-write and readback verification;
- independent AC/DC apply and restoration;
- durable unresolved state and fail-closed admission;
- testable recovery after cancellation, error, process exit and crash.

### 3.2 In scope

**A. Host arbitration**
- Versioned Global-namespace synchronization object or another PM/QC-accepted equivalent spanning roots, processes and interactive sessions.
- Explicit restrictive ACL and owner-SID policy.
- Atomic admission of one LocalAI generation operation at a time.
- Distinct InteractiveRequest and BenchmarkSession lease types.
- A benchmark lease excludes all interactive generations until policy restoration or unresolved-blocker handoff.
- No concurrent multi-account LocalAI execution is supported by default. A SID other than the explicitly authorized host owner SID must fail closed. Do not silently grant an alternate SID recovery or lease ownership.
- Fail-fast Busy/Blocked result is the proposed R1 behavior; silent queuing is not required.

**B. Persistent state/journal**
- Host-wide protected state directory, not a path under one LocalAI WorkspaceRoot.
- One active transaction per host; journal binds to host, owner SID, active scheme, source root/origin and transaction identity.
- Durable write and verification before setting mutation.
- Atomic journal update protocol with temp/write/flush/readback/replace appropriate to the chosen filesystem.
- Preserve journal on partial failure, corruption or unknown state.
- Every workspace can discover safe coordinator state using the same host-scoped location/object. No workspace-local fallback is permitted.

**C. Processor policy transaction**
- Existing ceiling parameter contract: owner-configurable; default 80%; valid range remains 20–99. Do not introduce 100% semantics.
- AC/DC independently computed as min(requested percentage, original value).
- No side is raised above its original setting.
- Compare each baseline immediately before its setting write.
- Recheck active-scheme identity before each write and before generation.
- Apply/read back both sides; generation is forbidden until both are verified.
- Independent restoration attempts for AC and DC.
- Restore a side only if current value matches the exact LocalAI-applied value.
- Preserve external values; record side-specific conflict.
- Do not reactivate the original power scheme to make cleanup appear successful.
- Any unresolved side, unknown write outcome or unreadable journal blocks all LocalAI generation.

**D. Owner and process identity**
- Authorized Windows owner SID explicitly provisioned or resolved from protected host policy; not whichever process happens to create the mutex first.
- Host identity, transaction ID, coordinator lease ID, process ID plus process creation identity/time, Windows session ID, workspace identity and operation origin.
- PID alone is insufficient.
- Only the recorded owner SID can restore its transaction under the current PM rule.
- Another SID cannot take over a stale or abandoned lease. Administrative privilege does not itself create recovery authority.
- No cross-SID emergency recovery mechanism is specified. Any such authority requires future PM/owner authorization.

**E. Operational interface**

The implementation must expose a typed interface semantically equivalent to:

- AcquireInteractiveLease(requestIdentity) returns a lease or Busy, Blocked, OwnerSidMismatch or CoordinatorUnavailable.
- BeginBenchmarkSession(originIdentity, frozenPolicy) returns a benchmark lease or Busy, Blocked, OwnerSidMismatch or CoordinatorUnavailable.
- VerifyGenerationPermit(lease, generationIdentity) returns a permit or Denied.
- CompleteGeneration(lease, generationIdentity, outcome) records the outcome.
- CompleteBenchmarkSession(benchmarkLease, terminalOutcome) returns Restored or BlockedUnresolved.
- GetCoordinatorStatus() returns a safe status snapshot.

Exact function/class names are implementation details. The semantics, ownership and error distinctions are contract.

An interactive lease must cover the period from before transport dispatch until the generation operation is completed/aborted and its outcome is recorded. A benchmark session lease covers the whole serial qualification/campaign session including all generation stages and defined cooldowns, then cleanup. The exact treatment of lengthy between-run cooldowns is a package implementation detail, but it cannot release the benchmark policy lease while the policy remains applied.

### 3.3 Out of scope

- Selecting model quality winners or changing qualification rubrics.
- Model/runtime installation or preparation.
- Changes to target Windows power plan during architecture.
- A new privileged Windows service/broker unless PM explicitly chooses it.
- Multi-account concurrent LocalAI use.
- Cross-SID recovery/takeover.
- General hardware/thermal control or TDP/watt limits.
- Changing the existing 20–99 percentage range or approving 100%.
- Applying benchmark policy to ordinary chat, workflows or RPG.
- Queue generation, campaign execution, inference or benchmark execution.
- Replacing or migrating the user's existing helper/state before a separate implementation order.
- Any work on E:\RAG or RAG indexes.

### 3.4 Recommended technical approach and decision points

ADR-ENG-001 recommends a Global-namespace named Mutex with an explicit restrictive DACL, plus a protected ProgramData journal. The live object arbitrates process/session ownership; durable journal survives process death.

The chosen implementation must verify support in the actual Windows PowerShell 5.1/.NET Framework target. Do not assume a newer .NET API is present merely because current documentation describes it. The current synchronous script may retain a Mutex on its owning thread. It must not switch ownership/release threads across asynchronous calls or runspaces. If the implementation needs thread-independent lease ownership, compare a supported OS file-handle lock or a small broker service and obtain PM/QC review before changing the ADR choice.

The Global coordinator's machine-wide serialization scope is not a claim that Windows has one machine-global user power scheme. PM Decision 04 records the power-scheme APIs as current-user scoped. The transaction journal therefore binds machine identity, owner SID and exact active scheme GUID. Use the recorded scheme and fail closed on mismatch. Never switch the user's active scheme as cleanup.

A shared ProgramData directory must have explicit ACL and safe provisioning. If the expected owner SID cannot read/write the state root, if ACLs are wrong, or if the shared object cannot be opened, the result is CoordinatorUnavailable/Blocked. Do not fall back to per-root locks.

A named Global Mutex is thread-affine. The implementation must preserve the synchronous PowerShell thread that acquires it through release. The required ACL create/open and owner-thread lifecycle is specified below and is a P6-A acceptance gate, not a claim of target validation.

### 3.4.1 Supported Mutex and ProgramData provisioning contract

The intended supported target is Windows PowerShell 5.1 on .NET Framework 4.8. The contract uses framework APIs/types: `System.Threading.Mutex`; the `Mutex(Boolean, String, Boolean, MutexSecurity)` constructor; `Mutex.OpenExisting(String, MutexRights)`; `Mutex.GetAccessControl()`; `MutexSecurity`, `MutexAccessRule`, `AccessControlSections`, `SecurityIdentifier` and `MutexRights`. Do not implicitly rely on a separate `System.Threading.AccessControl` NuGet package or `MutexAcl.Create` helper; that is not the same .NET Framework Mutex constructor/API surface.

**Pre-enrollment and ownership**
- The expected owner SID and approved OS principal set must be established in a protected provisioning/enrollment record before mutex creation.
- The first process to encounter/create the named object cannot elect itself as owner or extend the SID allow-list.
- If owner enrollment or the expected DACL policy is absent, malformed or inconsistent, fail closed before baseline reads, policy writes and generation.

**New named-object creation**
1. Build an explicit `MutexSecurity` descriptor from the pre-enrolled owner SID and only approved OS principals. Grant only the synchronization, release and permission-read rights required for ordinary lifecycle; provisioning authority is separately protected. Do not grant broad write/control to Everyone, Authenticated Users or arbitrary users.
2. Call the .NET Framework `Mutex(Boolean, String, Boolean, MutexSecurity)` constructor with the fixed Global name and `initiallyOwned=false`.
3. Require `createdNew=true` before classifying this as the new-object path. Read the actual owner and DACL back with `GetAccessControl()` and compare against the complete approved principal/right policy before allowing a wait/acquire.
4. Keep mutex creation separate from acquiring its ownership. A newly-created object is not automatically a valid HGC lease.
5. If ACL readback or comparison fails, dispose the handle and return CoordinatorUnavailable/Blocked. Do not attempt generation or fall back to a root-local lock.

**Opening an existing named object**
- The constructor's supplied `MutexSecurity` is applied only when the named object is new. If the object already exists, that descriptor is ignored; it does not replace or repair the existing DACL.
- Open the existing object through `Mutex.OpenExisting(name, rights)` with only required rights: `Synchronize` for WaitOne/acquisition, `Modify` for ReleaseMutex and `ReadPermissions` for GetAccessControl. Do not request broader rights just to bypass an ACL mismatch.
- Inspect and verify the actual owner SID and full relevant DACL, including unexpected, inherited or broad principals and write/control rights. A wrong owner, unexpected write/control entry, denied permission read or uncertain ACL is a hard failure.
- Never silently call SetAccessControl during ordinary admission to convert an unexpected pre-existing object into an accepted object. Reprovisioning is a separately authorized maintenance operation with evidence and re-verification.
- A simultaneous creator/open race is settled by the kernel named-object creation result. One creator may get createdNew=true; every contender that encounters the existing name must verify the existing object's real descriptor before trusting it. A name match is not proof of trusted ownership or ACL.

**Protected ProgramData journal root**
- Provision the host-wide journal directory beneath the canonical local `%ProgramData%\\LocalAI\\Coordination\\v1\\` path with an explicit owner and protected DACL using Windows directory/file security descriptors. Restrict write/delete to the pre-enrolled owner and explicitly approved OS principal(s); reject broad user/group writes and unexpected inherited rights.
- Verify canonical path, owner, DACL and inheritance on creation and every open. Reject reparse points, junctions, symlink redirection, unexpected parent/root identity or non-local/redirected paths. Do not follow or silently repair a redirected directory.
- Journal files, temp files and atomic replacement inherit only the verified root policy. Preserve durable flush/readback, prior-record retention and forensic copy/state for corrupt or unknown schema.
- Missing/unreadable/unsafe ProgramData or journal means CoordinatorUnavailable/Blocked. No workspace-local fallback, alternate-root recovery or generation.

**Owner-thread lifetime**
- Capture `[System.Threading.Thread]::CurrentThread.ManagedThreadId` at acquisition and store it with the in-memory lease owner state.
- Acquire and release the mutex on the same OS thread through a synchronous, lexical try/finally lifetime. Assert the current ManagedThreadId still equals the acquisition value immediately before ReleaseMutex.
- No Start-Job, separate runspace, async callback/continuation, thread-pool hop, yield or other operation capable of moving the release path to another thread may run while ownership is held.
- If the expected thread is lost or differs, do not attempt cross-thread ReleaseMutex. Preserve the durable journal, record the lifecycle failure and leave subsequent admission blocked until safe same-owner recovery.
- If WaitOne reports AbandonedMutexException, the waiting thread owns the abandoned mutex. It must inspect durable journal state under that ownership. Abandoned does not mean free or clean. Recovery is permitted only to the pre-enrolled same owner SID and only when the recorded transaction is unambiguously recoverable; foreign-SID takeover remains denied.

These are design and future test contracts. The APIs, DACL behaviour and thread identity still require verification in the exact Windows PowerShell 5.1/.NET Framework 4.8 target environment before P6-A acceptance.

### 3.4.2 Required P6-A ACL and thread acceptance additions

- Prove native .NET Framework API availability under the supported Windows PowerShell 5.1/.NET Framework target; no undeclared package helper.
- Prove correct new-object DACL is applied when createdNew=true and read back before use.
- Prove a pre-existing object is separately opened and its actual DACL inspected; constructor-supplied MutexSecurity is not treated as an update.
- Prove unsafe/mismatched object DACL, ProgramData directory owner/ACL, reparse/redirection or inaccessible security descriptor returns fail-closed before policy or generation.
- Prove acquisition and release occur on the same ManagedThreadId; do not call ReleaseMutex on a different thread.
- Prove AbandonedMutexException acquisition is followed by same-SID journal inspection/recovery; foreign SID cannot take over.

### 3.5 P6-A transaction contract

**Apply sequence**
1. Resolve host identity and current SID; verify the caller is the configured LocalAI owner SID.
2. Acquire the host-level exclusive HGC lease before reading the final power baseline.
3. Inspect coordinator state and any existing journal. If unresolved, recover only under authorized owner identity; otherwise block.
4. Read the active scheme GUID and exact AC/DC values for that scheme/user.
5. Validate frozen ceiling percentage 20–99.
6. Compute applied AC and DC independently: min(configuredCeiling, originalSide).
7. Create transaction ID and write a complete Prepared journal; flush and read back/verify before any power-setting change.
8. For AC: persist ApplyIntent, recheck scheme and that AC still equals baseline, write, read back and record AppliedVerified or failure.
9. For DC: persist ApplyIntent, recheck scheme and that DC still equals baseline, write, read back and record AppliedVerified or failure.
10. Verify active scheme and both AC/DC effective settings as a complete set.
11. Only return a generation-capable BenchmarkSession lease when both fields and scheme are verified.
12. If any apply step fails, dispatch zero model-generation requests. Attempt safe rollback of any already-applied side using compare-before-restore; preserve partial/unknown journal and block if cleanup is unresolved.

**Restore sequence**
1. Stop admitting further generation for this benchmark session.
2. Persist RestoreIntent.
3. Read active scheme and current AC/DC values independently.
4. For each side independently:
   - if it was not applied, record NotNeeded;
   - if the value still equals LocalAI's exact applied value and the recorded original scheme is safely addressable, restore original value and verify readback;
   - if the current value differs, preserve it and record ExternalConflict;
   - if a read/write/readback fails or scheme identity is ambiguous, record RestoreFailed/Unknown.
5. Attempt the other side even if one side conflicts/fails.
6. Verify the original recorded scheme's field states without changing whichever scheme is currently active.
7. If both sides are verified restored/not modified and no scheme integrity issue remains, write terminal RestoredVerified state, verify it and clear/retire active blocker according to journal-retention policy.
8. Otherwise write durable BlockedUnresolved with side-level outcomes; verify it; release the transient mutex only after the durable blocker is visible to every next LocalAI acquisition. Subsequent LocalAI generation from every root must be rejected.

**Crash/recovery sequence**
- A new authorized owner-SID acquisition sees abandoned mutex state or an active/stale journal.
- It does not assume PID liveness from PID alone; checks PID + process creation identity + SID + coordinator lease.
- It inspects the journal and exact recorded scheme/values.
- ApplyIntent/RestoreIntent records represent uncertain operations. If current state is not unambiguously safe to restore without overwriting an external change, recovery remains blocked and asks for authorized owner resolution. It never deletes the journal to free the lane.
- Different SID cannot perform recovery.
- Any unresolved recovery state blocks both interactive and benchmark generation.

### 3.6 P6-A journal data contract

Recommended schema (field names illustrative; required semantic content is normative):

| Group | Required fields |
|---|---|
| Schema | schemaVersion, coordinatorRevision, transactionSchema, createdAt, updatedAt |
| Host | hostId, machineNameForDisplay, ownerSid, windowsVersion, powerApiScope |
| Ownership | transactionId, leaseId, leaseMode, ownerPid, processCreationStamp, sessionId, leaseAcquiredAt, heartbeat/diagnostic timestamps if used |
| Origin | workspaceRootIdentity, entryPoint, originKind, originRunId, campaignId nullable, qualificationRunId nullable |
| Plan | requestedCeilingPercent, configuredDefault, policyRevision, frozenPolicyHash |
| Power scheme | originalActiveSchemeGuid, schemeReadAt, schemeRechecks[], activeSchemeAtRestore |
| AC | originalValue, computedAppliedValue, applyIntentAt, preWriteObservedValue, applyWriteStatus, appliedReadbackValue, appliedVerifiedAt, restoreObservedValue, restoreIntentAt, restoreWriteStatus, restoredReadbackValue, restoreVerifiedAt, sideStatus, conflictReason |
| DC | Same per-field structure as AC |
| Execution | jobId/qualificationUnitId, caseId/sceneId/turnId, attemptId, stageId/generationIds, firstGenerationAt, generationCount |
| Recovery | recoveryState, priorOwnerIdentity, recoveryOwnerSid, recoveryAttempts[], lastRecoveryReason |
| Terminal | transactionStatus, unresolvedBlocker, restoredVerifiedAt, terminalAt, evidenceRefs |

The journal must not assume a campaign ID is present. Standalone formal qualification is valid with originKind=FormalQualification and a unique qualificationRunId.

Recommended field-side statuses: NotApplied, ApplyIntent, AppliedVerified, ApplyFailed, WriteOutcomeUnknown, RestoreIntent, RestoreVerified, ExternalConflict, RestoreFailed, NotNeeded. Terminal journal state is separate from individual AC/DC outcomes.

### 3.7 P6-A failure contract

| Failure | Required outcome |
|---|---|
| Mutex/object missing or denied | No baseline read/write, no generation; CoordinatorUnavailable |
| State directory/journal unavailable or ACL invalid | No setting write or generation; Blocked |
| Wrong owner SID | No takeover/recovery/generation; OwnerSidMismatch |
| Existing unresolved transaction | No new lease of any mode, no generation |
| Baseline read fails | No journal policy apply/no generation; release only after safe no-write terminal record |
| Active scheme changes before write | Abort before write; preserve state and block if state cannot be proven safe |
| Journal prepare/flush/readback fails | No AC/DC write and zero generation |
| Pre-write compare detects external change | Do not overwrite; abort; record conflict |
| AC apply succeeds, DC apply fails | No generation; attempt safe independent AC rollback; durable partial journal as needed |
| Applied readback mismatch | No generation; restore only verified-owned fields; block if unknown |
| Active scheme changes during benchmark | Stop future generation; never reactivate original active scheme; safe restore by recorded scheme GUID or block |
| AC restore conflict | Preserve AC external value; still attempt safe DC restore |
| DC restore conflict | Preserve DC external value; still attempt safe AC restore |
| Restore write/readback fails | Preserve journal and block all later LocalAI generation |
| Owner process crashes | OS releases transient mutex; durable journal drives authorized same-SID recovery |
| Journal corrupt/unknown schema | No generation; preserve forensic copy/state; block |
| External utility races a write | Detect if observable, preserve later external value, retain uncertainty; do not claim atomic prevention |

### 3.8 P6-A acceptance criteria

P6-A is eligible for QC acceptance only when all of the following are independently demonstrated:

**P6A-AC-01 Host arbitration**
- Two different LocalAI roots, same SID, same session cannot hold competing HGC leases.
- Separate PowerShell processes cannot acquire simultaneously.
- Separate interactive sessions under the authorized same SID contend on the same global object.
- A different SID fails closed and cannot adopt/recover.
- PID reuse does not misidentify an owner.
- Every new-object creator verifies the read-back owner/DACL before use; every existing-object opener reads and verifies the actual DACL.
- A race between create and open does not allow the supplied constructor descriptor to be mistaken for applied ACL on an existing object.
- Unexpected/broad DACL, wrong owner or inability to inspect permissions fails closed before any baseline or generation.
- ProgramData root owner, protected inheritance and access rules are verified before journal use; reparse/redirected path is rejected.
- Acquisition/release owner-thread identity is stable and asserted.

**P6A-AC-02 Generation serialization**
- At most one ordinary interactive generation lease exists.
- At most one benchmark session lease exists.
- A benchmark session excludes every interactive generation.
- An unresolved transaction blocks all LocalAI generation.
- Deterministic no-inference tests do not modify processor policy.

**P6A-AC-03 Apply order**
- Telemetry/event evidence establishes acquisition before final baseline reads.
- Journal durable readback precedes first write.
- Pre-write comparisons precede AC/DC writes independently.
- Both values are read back and verified before a benchmark generation permit is issued.
- Injected coordinator/journal/policy failure yields zero generation transport calls.

**P6A-AC-04 Restore safety**
- AC/DC preserve stricter baseline values.
- AC and DC restore independently.
- One-side external conflict does not suppress the unaffected side's restore.
- External changes are not overwritten.
- Original active scheme is not reactivated automatically.
- Partial/unknown recovery remains durable and blocks new generation.

**P6A-AC-05 Crash and identity recovery**
- Owner process termination yields an observable abandoned coordinator state and preserved journal.
- Same owner SID can recover only through validated identity and safe comparison.
- Different SID cannot recover.
- Corrupt/missing journal, unknown schema and PID reuse fail closed.

**P6A-AC-06 Residual race honesty**
- Tests inject a third-party change before comparison, after comparison where controllable, between AC/DC, during run and at restore.
- Tests verify observable conflicts and non-overwrite behavior.
- Documentation states that an unrelated actor may race the comparison/write window; no CAS/no-race claim is made.

### 3.9 P6-A required test package

Proposed deterministic test suite:
- P6A-T01 Global coordinator same-root contention.
- P6A-T02 Cross-root contention.
- P6A-T03 Cross-process contention.
- P6A-T04 Cross-session contention.
- P6A-T05 Foreign-SID access denial and no takeover.
- P6A-T06 Owner PID reuse discrimination.
- P6A-T07 Mutex abandoned-owner path.
- P6A-T08 Missing/unreadable/corrupt journal.
- P6A-T09 Journal flush/readback failure before writes.
- P6A-T10 Lock-before-baseline ordering.
- P6A-T11 Independent AC/DC apply and baseline preservation.
- P6A-T12 AC conflict with DC restore success.
- P6A-T13 DC conflict with AC restore success.
- P6A-T14 AC write success / DC write failure rollback.
- P6A-T15 Applied readback mismatch.
- P6A-T16 Active-scheme change prewrite and midrun.
- P6A-T17 Crash between journal and AC/DC writes.
- P6A-T18 Crash during restore.
- P6A-T19 External power utility changes one field.
- P6A-T20 External race in comparison/write interval.
- P6A-T21 Unresolved state blocks second root and interactive generation.
- P6A-T22 Interactive lease serializes ordinary requests without power writes.
- P6A-T23 Benchmark lease prevents ordinary chat/RPG admission.
- P6A-T24 Cancellation and all exception paths release/retain state correctly.
- P6A-T25 First provisioning: owner SID is pre-enrolled; newly-created Global Mutex receives restrictive DACL and read-back matches before acquisition.
- P6A-T26 Concurrent create/open race: one process creates; contenders that encounter the existing name open it and verify its actual DACL; an unexpected creator/descriptor is rejected.
- P6A-T27 Compatible pre-existing Mutex: OpenExisting requests only required rights, reads actual owner/DACL and accepts only exact approved policy.
- P6A-T28 Hostile/mismatched pre-existing Mutex DACL: broad/unexpected write or control ACE, wrong owner or denied ReadPermissions yields fail-closed; no silent repair, setting write or generation.
- P6A-T29 ProgramData root provisioning/reopen: owner, DACL, protected inheritance, parent/root identity and reparse-point checks; unsafe path yields no journal/policy/generation.
- P6A-T30 Thread and abandoned ownership: ManagedThreadId is unchanged at release; an injected different-thread release is refused; AbandonedMutexException is treated as acquired ownership, same-SID journal is inspected, foreign-SID recovery is denied.

Tests that prove coordinator mechanics must be synthetic and must not change the user's real power settings. Production power transaction tests need an injected/mock power API or isolated disposable harness. Target-machine power changes remain separately prohibited until approved.

### 3.10 P6-A deliverables

1. Coordinator ownership and synchronization implementation package, only after later PM order.
2. Versioned host journal schema and safe provision/migration design.
3. Processor policy adapter with field-level apply/restore.
4. Recovery/status interface consumed by every workspace root.
5. Deterministic P6-A test suite and race-injection fixtures.
6. Operational diagnostics describing owner, state, side-level outcomes and safe next action.
7. Source/CI evidence, then separate target validation authorization if required.

P6-A must not alter or reset existing campaign state, RAG stores or unowned configuration.

## 4. P6-B — Mandatory Benchmark Execution Boundary

### 4.1 Purpose and outcome

Provide one supported entry boundary for every campaign or formal qualification model-generation route. A generation request cannot reach a runtime unless:
- its origin has been classified;
- its immutable plan/qualification identity is validated;
- the P6-A host lease has been acquired in the correct mode;
- for benchmark-class work, the processor transaction is applied and verified;
- the exact request/runtime/model/config identity is bound to its attempt;
- the generation transport is instrumented to prove dispatch ordering.

P6-B must prevent any benchmark path from opting out of processor policy because a helper is missing, a job count is low, a menu flag is unset, or a submodule calls a runtime directly.

### 4.2 In scope

- One typed BenchmarkExecutionBoundary used by StandaloneBenchmarks, ExecutionCampaign, BenchmarkCampaigns, PipelineRunner formal mode, TaskScale, Sequential Drift, Refusal Calibration, Qwen technical/semantic qualification, Qwen runtime benchmark routes and every other identified formal qualification source.
- Mandatory P6-A BenchmarkSession lease and verified policy before first model generation.
- Non-campaign qualification origin support. CampaignId is optional; QualificationRunId is mandatory for formal qualification.
- Central dispatch/transport guard shared by all LocalAI runtime adapters.
- Separate runtime adapters for KoboldCpp, RustingStrata and any other supported runtime.
- Explicit origin kind, immutable manifest/qualification plan and attempt lineage.
- Retry/resume/cancel/failure/recovery protocol.
- Append-only attempt/stage/generation evidence.
- Deterministic tests proving every supported route is inside the boundary and no failed/busy route reaches generation.
- Ordinary chat/RPG use InteractiveRequest admission, never benchmark policy.
- Deterministic zero-generation fixtures bypass policy application but remain isolated test routes with proof of zero model transport calls.

### 4.3 Out of scope

- Changing the formal qualification classification already settled by PM.
- Applying the processor ceiling to normal direct chat/workflow/RPG.
- Semantic model scoring or model promotion itself.
- Rewriting all legacy workflows beyond what is necessary to share the generation transport and boundary.
- Starting model runtimes or loading models during campaign generation/planning.
- A queue scheduler that silently waits for an available host.
- Installing/running Qwen pilots, benchmarks or the prepared 72-job campaign.
- Rewriting immutable manifests already created.
- Changing the R1 scope or enabling full adaptive workflows/RPG.
- Removing all historic modules in one step; UI consolidation remains separate.

### 4.4 Execution origin contract

Every invocation declares one exact origin:

| OriginKind | Required identity | P6-A mode | Processor policy |
|---|---|---|---|
| InteractiveRequest | ConversationId, TurnId, RequestId, WorkspaceId | Interactive lease | None |
| WorkflowStage | ConversationId, WorkflowRunId, StageId, RequestId, WorkspaceId | Interactive lease per generation | None unless explicitly formal qualification |
| BenchmarkCampaign | CampaignId, JobId, AttemptId, StageId/GenerationId | Benchmark session lease | Mandatory |
| FormalQualification | QualificationRunId, QualificationUnitId/CaseId, AttemptId, StageId/GenerationId | Benchmark session lease | Mandatory |
| DeterministicNoInference | TestRunId/FixtureId | No generation lease if zero transport; coordinator status lookup only | None |

Classification is frozen before the first generation call. A request cannot relabel itself as interactive or deterministic after generation begins. If a normal exploratory task is explicitly promoted into formal qualification, the origin must be changed and the benchmark session acquired before any evidence-bearing generation starts. Existing output cannot retroactively count as compliant qualification evidence.

### 4.5 Boundary interface contract

A logical interface equivalent to:

- BeginExecution(origin, immutablePlanRef, policySnapshotRef) returns ExecutionLease or Blocked.
- BeginUnit(lease, jobOrQualificationUnit) returns AttemptContext.
- DispatchGeneration(attemptContext, stageIdentity, runtimeAdapter, exactRequest) returns GenerationResult.
- DispatchBenchmarkProcess(attemptContext, processWorkloadSpec, processFactory) returns ProcessExecutionEvidenceRef; this is a first-class guarded process-launch boundary for GT-08/GT-09 and other process-based inference workloads.
- RecordStageResult(attemptContext, stageIdentity, requestIdentity, responseIdentity, validation, finishReason) returns an append-only evidence reference.
- CompleteUnit(attemptContext, outcome) returns UnitEvidenceRef.
- ResumeExecution(origin, priorPlanRef, priorAttemptRefs) returns a new ExecutionLease and new AttemptIds.
- CancelExecution(lease, cancellationReason) returns CleanupResult.
- EndExecution(lease, outcome) returns Restored or BlockedUnresolved.

Exact implementation names are flexible. Required behaviour:
- No runtime adapter may issue LocalAI generation directly outside DispatchGeneration or an equivalent centrally guarded transport.
- A BenchmarkSession lease is acquired once at the boundary, then propagated to nested PipelineRunner/runtime adapters. Nested calls must not acquire competing policy transactions or manufacture a bypass.
- Interactive lease is acquired for each generation call; fixed workflows may not hold it between stages unless one actual model-generation request is in flight.
- A deterministic fixture cannot call a real generation transport; a transport spy/fake must prove zero calls.
- No optional UseProcessorCeiling, PolicyEnabled, helper-exists or job-count condition remains on benchmark-class dispatch.

### 4.5.1 Typed benchmark process-workload dispatch contract

HTTP completion dispatch alone is insufficient for GT-08 and GT-09. Any process-based inference benchmark must enter a typed `DispatchBenchmarkProcess` boundary before the actual process factory can call `System.Diagnostics.Process.Start` or an equivalent OS process-creation API.

**Required workload identity and frozen evidence**
- Origin kind is `BenchmarkCampaign` or `FormalQualification`; interactive and deterministic-no-inference origins cannot invoke this operation.
- Campaign workloads identify `CampaignId`, `JobId`; formal qualification workloads identify `QualificationRunId`, `QualificationUnitId/CaseId`. Both require a unique `AttemptId`.
- Require `StageId`, `GenerationId` where applicable, unique `WorkloadId`, workload type and route/transport ID (GT-08 or GT-09).
- Bind immutable manifest/plan identity and hash, frozen policy snapshot/revision/hash, verified P6-A `BenchmarkSession` lease ID, owner SID and clean/recovered journal state.
- Bind executable identity: canonical full path, file hash, version/build identity and expected allowlisted workload type.
- Bind exact argument vector and argument-vector hash (not only a shell command string), canonical working directory, environment identity hash and non-secret environment variables; secrets are excluded from logs/hashes and captured only through approved secret-reference identity if necessary.
- Bind runtime adapter/build, exact model artifact identity/hash, launch/generation profile and other required qualification-envelope identity. Any route/hash/manifest/profile mismatch fails before process creation.

**Admission and actual process-start boundary**
1. Validate the formal origin and all required Campaign/Qualification/Unit/Attempt/Stage/Workload identities.
2. Verify the immutable plan/manifest hash, workload allow-list, executable path/hash/build, arguments, working directory, environment identity and route mapping.
3. Verify current owner SID equals the pre-enrolled coordinator owner SID; verify the P6-A `BenchmarkSession` lease is held by this attempt and the host journal is clean/recovered.
4. Verify the effective frozen policy is applied and independently read back. No process factory or child runtime start is reachable before this policy-verified event.
5. Only then invoke the injected/guarded process factory at the actual process-creation boundary. The factory must be instrumentable in tests; a log record at a higher wrapper level is not an acceptable process-start oracle.
6. Record a unique `ProcessExecutionId`, process ID plus process creation identity/`StartTimeUtc`, owner SID, Windows session ID, parent PID/process identity, executable hash, argument hash, start time, exit time, exit code, cancellation state and immutable stdout/stderr/output evidence references plus digests.
7. Keep the outer `BenchmarkSession` lease and policy ownership until the child process exits, completion/exit evidence and all required output references/hashes are durably recorded, and P6-A restoration/blocker handling completes. The child cannot silently outlive the attempt's policy lease.
8. Cancellation/recovery targets the exact process creation identity and parent/attempt ownership. Never terminate processes by name alone or kill an unrelated process after PID reuse.

**Actual process-start test oracle**
- An injected process factory/spy increments `ProcessStartCount` at the same boundary that calls `Process.Start`; tests assert that count, not the absence of a child output file or a wrapper log line.
- Every negative admission case asserts `ProcessStartCount == 0`: Busy; coordinator absent/unavailable; foreign owner SID; mutex/journal ACL invalid; journal missing/corrupt/unresolved; policy setup/apply/readback failure; owner/thread/lease invalid; recovery blocked; plan/manifest/hash mismatch; unknown origin/workload; disallowed executable/hash/argument/working-directory/runtime identity mismatch; and any pre-process preflight error.
- HTTP completion routes assert `GenerationDispatchCount == 0` at the actual HTTP generation transport when admission fails. GT-08/GT-09 process routes assert `ProcessStartCount == 0` at the actual process factory. The two counters must not be conflated.
- A positive fixture proves immutable plan and P6-A verification events precede the instrumented process start; exit identity/status and output digests link to the same attempt/workload.

**Route coverage**
- GT-08 covers process-inference benchmark launches from Qwen35Inference, including llama-bench options 8 and 15 and PolyStrata inference option 25. The same menu has formal HTTP smoke options 4, 12 and 22 that remain governed by `DispatchGeneration`, plus RustingStrata CLI process-benchmark options 6, 16 and 21 as described by GT-09.
- GT-09 covers RustingStrata CLI benchmark process launch for Qwen3.6 options 6, 16 and 21. The external process's internal prompt/token workload is model inference and therefore benchmark-class.
- Pure downloads, no-load preflight, static status, build/prepare, stop/unload, recovery and option 19 start-with-reused-smoke do not enter this process-dispatch operation unless a future source change actually starts a new inference workload. Every source revision that changes the menu/helper map must refresh route mapping.

The contract is architecture only. It does not authorize creating a harness, starting processes, running benchmarks or testing the user's target.

### 4.6 P6-B processor-policy contract

- Effective policy percentage is loaded through the canonical Settings/Configuration Resolver.
- Initial default remains 80%; allowed range remains 20–99.
- A campaign/qualification plan snapshots the exact value, policy schema/revision/hash, host, relevant runtime and model identities.
- Later settings changes do not mutate an active plan or historical attempt.
- P6-A applies the effective ceiling before first benchmark-class generation.
- No inference begins if HGC/P6-A cannot be acquired or verified.
- The policy lease is held until all planned/attempted generations, required cooldowns, cancellation cleanup and restoration complete.
- An unresolved P6-A journal blocks every later generation request, benchmark or ordinary.

### 4.7 Immutable plan and append-only attempt contract

**Campaign plan**
- CampaignId, schema/revision, catalogue/rubric/source hashes, seed, selected conditions, frozen policy/settings snapshot, exact job list, order and expected execution semantics.
- Generator identity/version/hash and deterministic seed derivation.
- Once prepared, the plan is immutable; corrections create a new manifest/version and never rewrite the previous plan.

**Formal qualification plan**
- QualificationRunId, plan version, qualification purpose/role, exact model/runtime/profile/config envelope, task/case set, rubric/reviewer rules, context/output limits, frozen processor-policy snapshot.
- CampaignId is optional; qualification identity is not.

**Job/unit**
- Stable JobId or QualificationUnitId, linked to immutable plan and scenario/case/scene identity.

**Attempt**
- Unique AttemptId for every execution start, including retry/resume after failure or interruption.
- Attempt records link prior AttemptId(s), reason, resume marker/checkpoint, execution host, policy lease and runtime identity.
- A prior failed/interrupted attempt remains failed/interrupted; never overwrite it as Completed.

**Stage/generation**
- Unique StageId and GenerationId for each model-generation operation.
- Bind exact runtime adapter/build, model artifact hash/shards/sidecars, API model identity, launch profile, generation profile/preset, context, request body/hash, tokenizer/template identity when available, actual prompt/completion usage, finish reason, output bytes/hash, validation and timestamps.

**Recovery**
- Append separate recovery event with journal state, observed settings, per-field actions, owner identity, recovery decision, result and linked AttemptId.
- Recovery cannot rewrite manifest or attempt history.

### 4.8 Route integration obligations

All identified BR routes are mandatory P6-B consumers:

| Route ID | Source/route family | Required package integration |
|---|---|---|
| BR-01 | StandaloneBenchmarks queue generation | Replace optional processor path with mandatory BeginExecution; all queue jobs route through DispatchGeneration. |
| BR-02 | ExecutionCampaign legacy phase jobs | Remove conditional helper/job-count/hard-coded-80 path; outer benchmark session owns P6-A. |
| BR-03 | ExecutionCampaign Qwen phase | Retain Qwen-specific runtime lifecycle; replace direct helper calls with boundary-owned session/dispatch. |
| BR-04 | ExecutionCampaign Kestrel/Gemma comparator | Outer lease passed into PipelineRunner; no nested second lease. |
| BR-05 | BenchmarkCampaigns wrapper | Pass immutable origin/manifest through to PipelineRunner campaign mode; wrapper cannot bypass boundary. |
| BR-06 | PipelineRunner formal CampaignOnly/noninteractive benchmark mode | Distinguish formal benchmark origin from ordinary workflow/direct request; no ambiguous boolean flag as sole authority. |
| BR-07 | TaskScale ladder | New FormalQualification origin and unique QualificationRunId; each case generation uses boundary. |
| BR-08 | Sequential RPG Drift | Same formal qualification contract; it is not ordinary RPG play. |
| BR-09 | Combined TaskScale + Drift | Serial qualification units under explicit parent operation; separate immutable unit records and attempt IDs. Runtime release/reopen does not release processor session if policy remains active. |
| BR-10 | Refusal Calibration | FormalQualification; manual semantic review does not remove processor-policy obligation. |
| BR-11 | Qwen4 seven-cell semantic pilot | Explicit formal origin; both RUN and RESUME use P6-B before any generation. |
| BR-12 | Qwen4 one-token chat-completion probe | Treat as generation/admitted request unless a distinct non-generative tokenizer endpoint is proven. |
| BR-13 | Qwen35Inference menu actions | Three-smoke formal qualifications (options 4, 12, 22) and model-inference benchmarks (6, 8, 15, 16, 21, 25) use P6-B before first request/process launch; no-load preflights, downloads, builds, stop/recovery, status and start-with-reused-smoke are no-generation routes. Exact action map is Route Inventory §10.5. |
| BR-14 | Other ExecutionCampaign phase/job routes | Map every manifest phase to executor and classification. No unclassified phase dispatches generation. |
| BR-15 | Any technical smoke/pilot used as formal gate evidence | If it generates output used for technical/semantic qualification, use FormalQualification origin and P6-B, even for one request. |
| BR-16 | Retry/resume/cancel/recovery for any benchmark route | Re-enter P6-B and P6-A; allocate new AttemptId; preserve prior attempts and plan. |

Non-benchmark consumers:
- IR-01 LocalAI AI Assistant direct chat is supported via HGC InteractiveRequest; Open WebUI direct-runtime generation remains unsupported/unavailable as a protected LocalAI route until actual request-level admission is proven or the supported direct path is prevented and QC verifies prevention.
- IR-02 exploratory PipelineRunner single request.
- IR-03 ordinary fixed workflow stages.
- IR-04 future ordinary RPG turns.
- IR-05 direct user-directed Qwen chat.
- IR-06 any other supported LocalAI direct completion client.

All use InteractiveRequest HGC admission, no processor writes, and are blocked during BenchmarkSession or unresolved state.

No-generation routes:
- NR-01 TaskScale static/TestOnly fixture.
- NR-02 ExecutionCampaign synthetic route fixtures.
- NR-03 static schema/config/hash tests.
- NR-04 seeded campaign generation/materialization only.
- NR-05 pure model/runtime binary checks.
- NR-06 verified non-generative token counting endpoint.

They do not acquire processor policy. Any apparent no-generation route that sends a chat-completions request is not presumed NR-06.

### 4.9 Fail-before-inference observable ordering evidence

P6-B must expose a durable/inspectable event sequence for each benchmark-class attempt:

1. Origin validated and frozen.
2. Immutable campaign/qualification plan verified.
3. HGC BenchmarkSession lease acquired.
4. Prior journal clean/recovered under authorized owner.
5. Active scheme and AC/DC baselines captured.
6. Recovery journal flushed and read back.
7. AC/DC policy applied and independently read back/verified.
8. Runtime identity, exact request/workload preflight, executable hash and argument/environment identity complete.
9. The effective policy is independently verified and a `PolicyVerified` event is durable.
10. For HTTP routes, the actual `GenerationDispatchStarted` event is recorded at the generation transport before handoff. For GT-08/GT-09 process routes, the actual `ProcessStart` event is emitted by the instrumented process factory only after `PolicyVerified`.
11. Response/finish/validation or process exit/exit-code/output-digest evidence is captured and linked to the attempt.
12. Attempt/unit terminal status is recorded only after evidence is stored.
13. Restore begin, independent AC/DC outcomes, final verified/blocker state.
14. Lease closure/blocker handoff.

The actual HTTP generation transport and the actual OS process-creation boundary must each be instrumented independently. Logging an earlier “policy started” message, recording a wrapper intent, or observing no output file is not enough. For a failed HTTP admission, assert `GenerationDispatchCount == 0` at the HTTP generation transport. For GT-08/GT-09 process workloads, assert `ProcessStartCount == 0` at the injected process factory immediately before `Process.Start`. A positive process fixture proves `PolicyVerified` precedes `ProcessStart`; its exit identity, exit code and output digests are linked to the immutable workload/attempt.

For ordinary interactive generation, the equivalent proof is:
- HGC InteractiveRequest lease acquired;
- no benchmark processor setting mutation;
- exact generation dispatch;
- response recorded;
- lease released.

If benchmark policy is active/unresolved, GenerationDispatchCount must equal zero.

### 4.10 P6-B failure contract

| Failure | Required outcome |
|---|---|
| Origin missing/ambiguous or unclassified | Reject before policy and before generation |
| Plan/manifest hash mismatch | Reject before generation; preserve source |
| P6-A unavailable/busy/foreign SID | Block before runtime dispatch; zero generation |
| Existing unresolved journal | Block every LocalAI generation; zero dispatch |
| Policy prepare/apply/readback mismatch | P6-A safe cleanup; zero generation |
| Runtime/model/profile identity mismatch | No generation; preserve attempt evidence and restore policy |
| Generation transport bypass attempt | Reject; record policy violation; no direct fallback |
| Nested call attempts second lease | Reuse parent lease or fail; never create independent transaction |
| Midrun cancellation | Stop new dispatch; persist attempt and recovery evidence; restore P6-A |
| Model/runtime/API failure | Preserve failed attempt; restore policy |
| Partial AC/DC restore | Keep blocker and journal; block later LocalAI generation |
| Retry after failure | New AttemptId with immutable plan reference and prior attempt links |
| Resume after crash | Reacquire host coordinator/recover, then new AttemptId; don't mark old attempt completed |
| Deterministic test reaches generation transport | Test failure; no policy-free fallback |

### 4.11 P6-B acceptance criteria

**P6B-AC-01 Route completeness**
- The final supported source candidate has a static enumeration of all model-generation transport call sites.
- Every call site maps to BR, IR or a new explicitly classified route.
- No direct client/runtime adapter can bypass HGC.
- Open WebUI direct-runtime generation remains unsupported/unavailable as a protected LocalAI route until actual generation requests are proved to pass HGC or the direct route is effectively prevented in the supported product configuration and QC verifies prevention. Startup, health check, wrapper or pre-check is not proof. The AI Assistant direct-chat route remains supported through common InteractiveRequest admission.

**P6B-AC-02 Classification**
- Formal model-output qualification always maps to BenchmarkSession, regardless of workspace/module.
- Ordinary chat/RPG never maps to BenchmarkSession.
- Deterministic fixtures prove zero generation and do not alter processor policy.
- Qwen4 token probe classification is explicit and tested.

**P6B-AC-03 Fail before inference**
- For each BR-01..BR-16 route, instrument first generation dispatch.
- Busy, missing coordinator, wrong SID, manifest mismatch, journal failure, AC/DC mismatch, active scheme change, runtime identity mismatch and unresolved blocker all yield `GenerationDispatchCount == 0` at actual HTTP generation transport.
- For GT-08 and GT-09, the same failed conditions plus invalid process workload/executable/argument/environment/attempt identity all yield `ProcessStartCount == 0` at the actual process-start factory; a positive fixture shows PolicyVerified before ProcessStart.
- Positive fixture demonstrates policy verification event precedes dispatch event.
- No route is accepted based solely on log text produced above the transport layer.

**P6B-AC-04 Route/attempt lineage**
- Campaign plan immutable and hash-verified.
- Non-campaign qualification works without CampaignId.
- Each job/qualification unit has stable identity.
- Every retry/resume has new AttemptId and immutable links to prior attempt.
- Stage/generation/request/response evidence is append-only and complete enough to reconstruct actual work.
- Finish reason/truncation/output validation are explicit; Completed cannot mask truncated/incomplete response.

**P6B-AC-05 Runtime integration**
- KoboldCpp and RustingStrata keep separate adapters but share HGC/P6-B transport admission.
- Runtime identity is verified before generation.
- Qwen and other runtime-specific process lifecycle does not introduce a separate policy coordinator.
- Every nested PipelineRunner / campaign path propagates one lease rather than reacquiring.

**P6B-AC-06 Ordinary operation isolation**
- Ordinary chat, fixed workflows and RPG acquire short InteractiveRequest leases.
- No benchmark processor power settings change during ordinary operation.
- Ordinary generation is denied while BenchmarkSession active/unresolved.
- Multiple direct clients cannot exceed one active LocalAI generation operation.

**P6B-AC-07 Cleanup and recovery**
- Normal completion/cancel/error all restore through P6-A.
- A partial restore leaves a durable blocker visible across roots.
- Later interactive and benchmark generation is blocked until authorized resolution.
- Historical plans and attempts are unchanged.

### 4.12 P6-B required test package

Route instrumentation and per-route assertions:
- P6B-T01 Standalone queue path.
- P6B-T02 Legacy ExecutionCampaign phases at job count 1, below old conditional threshold.
- P6B-T03 Legacy special phase and manifest-configured percentage; no hard-coded value.
- P6B-T04 Qwen ExecutionCampaign route.
- P6B-T05 Kestrel/PipelineRunner nested route (one lease only).
- P6B-T06 BenchmarkCampaigns wrapper/PipelineRunner CampaignOnly.
- P6B-T07 TaskScale formal qualification.
- P6B-T08 Sequential RPG Drift formal qualification.
- P6B-T09 Combined TaskScale + Drift unit separation and serial policy ownership.
- P6B-T10 Refusal Calibration formal qualification/manual review status.
- P6B-T11 Qwen4 pilot RUN path.
- P6B-T12 Qwen4 pilot RESUME path.
- P6B-T13 Qwen4 token probe ordering.
- P6B-T14 Qwen35Inference formal smoke and process-based inference benchmark actions (options 4, 6, 8, 12, 15, 16, 21, 22 and 25).
- P6B-T15 all ExecutionCampaign manifest phases and resume handlers.
- P6B-T16 cancellation during runtime load, pre-generation, midgeneration and cleanup.
- P6B-T17 each retry/resume obtains new AttemptId.
- P6B-T18 unresolved P6-A journal blocks every BR and IR route from another root.
- P6B-T19 Open WebUI/direct runtime request path cannot bypass HGC.
- P6B-T20 ordinary direct chat uses InteractiveRequest and no power writes.
- P6B-T21 ordinary workflow stage is admitted one at a time and has no processor policy.
- P6B-T22 ordinary RPG play has no benchmark classification/processor policy.
- P6B-T23 deterministic synthetic fixtures make zero model requests and do not acquire processor policy.
- P6B-T24 campaign generation/materialization makes zero model requests.
- P6B-T25 plan hash mismatch produces zero generation.
- P6B-T26 generation transport spy verifies exact fail-before-inference event ordering.
- P6B-T27 finish reason/truncation/output-validation correctness.
- P6B-T28 append-only prior attempt preservation after retry/resume/cancel.
- P6B-T29 Qwen35Inference no-generation options (1, 2, 3, 5, 7, 9, 10, 11, 13, 14, 17, 18, 19, 20, 23 and 24) assert zero generation/inference dispatch and no processor-policy transaction.
- P6B-T30 GT-08 positive process launch: Qwen35Inference llama-bench options 8/15 and PolyStrata option 25 enter DispatchBenchmarkProcess; policy verification precedes Process.Start and ProcessExecutionId/PID+creation stamp/exit/output hashes bind to the same workload attempt.
- P6B-T31 GT-08 negative process launch: inject Busy, missing/unavailable coordinator, wrong SID, unsafe/corrupt/unresolved journal, policy failure, invalid frozen plan/route/workload/executable hash/argument or runtime identity; assert ProcessStartCount==0 at actual Process.Start boundary. Options 4/12/22 remain HTTP smoke and assert GenerationDispatchCount==0 for failed admission.
- P6B-T32 GT-09 positive process launch: RustingStrata CLI benchmark options 6/16/21 enters DispatchBenchmarkProcess only after verified P6-A policy; capture process creation identity, exit code and output evidence.
- P6B-T33 GT-09 negative process launch: repeat each failed admission/prerequisite class at the actual RustingStrata process-start factory and assert ProcessStartCount==0; no wrapper-only/mock-log oracle.
- P6B-T34 Process lifecycle ownership: child process stays inside the parent BenchmarkSession until exited and evidence is persisted; cancellation/recovery targets exact PID+creation identity, never process-name-wide termination.

### 4.13 P6-B deliverables

1. Typed execution-origin and immutable plan/qualification contract.
2. Mandatory benchmark boundary and shared guarded generation transport.
3. Route adapters for every BR route, plus explicit interactive HGC integration for IR routes.
4. Nested lease propagation and P6-A ownership integration.
5. Campaign/qualification/job/attempt/stage/generation evidence schema.
6. Append-only retry/resume/cancel/recovery event protocol.
7. Instrumented generation transport and exact fail-before-inference test suite.
8. Static source scan report mapping all generation call sites to route IDs.
9. QC package with positive and negative evidence.
10. Migration/compatibility plan for existing standalone and campaign records that preserves history and the prepared 72-job campaign.

## 5. Cross-package acceptance gate

P6-B is not accepted merely because its individual route tests pass in isolation. QC must independently verify:

1. P6-A meets P6A-AC-01..06 on the exact P6-A source commit.
2. P6-A cross-root/session ownership and unresolved journal behaviour are available to every P6-B consumer.
3. Each supported BR route reaches P6-B and P6-A before first generation.
4. Each IR route uses the same host admission but never applies processor policy.
5. Every failure-before-inference test records zero generation dispatches at the transport boundary.
6. Route integration has no hidden bypass from direct HTTP, nested runtime adapter, retry, resume, or alternate module.
7. Immutable plan and append-only attempt semantics survive retries, cancellation and crash recovery.
8. No target installation or execution evidence is substituted by CI/static package evidence.

Required evidence chain:
PM architecture approval → Executioner implementation PR → deterministic CI/source evidence → independent QC source and test challenge → PM acceptance → separately authorized target validation (if required).

No automatic merge/release/target install is inferred from a passing CI result.

## 6. Exact implementation boundaries and safeguards

- Preserve current campaign queue/manifest state, including the prepared 72-job ExecutionCampaign.
- Never rewrite old manifests or mark historical attempts successful during consolidation.
- No WorkspaceRoot-local lock fallback when host coordinator is unavailable.
- No optional benchmark processor switch, helper-exists gate, job-count threshold, hard-coded 80, or direct processor helper calls in benchmark dispatchers after P6-B.
- Only P6-A owns power-policy mutation. Only P6-B owns benchmark-class entry classification/lease orchestration. Runtime adapters never mutate processor policy.
- Interactive requests never mutate benchmark processor settings.
- Do not stop/unload an unrelated runtime by port alone. Use exact lifecycle ownership and process identity.
- Do not use a runtime endpoint that can bypass common host generation admission.
- A qualification result remains unqualified until the required semantic and independent review gates pass. Processor policy correctness is not semantic model qualification.
- Do not touch E:\RAG, RAG corpus/index, model files, runtime assets or user settings in the architecture task.

## 7. Review requests and unresolved owner matters

**QC independent challenge requested**
- Is the mutex/journal/ACL model safe under Windows PowerShell 5.1 and actual deployment privilege?
- Do host lease and durable unresolved blocker semantics satisfy cross-root/process/session rules?
- Can every LocalAI generation transport (including Open WebUI) be intercepted or routed through common admission?
- Are fail-before-inference tests measured at the actual transport call boundary?
- Are crash/recovery ambiguous states fail-closed?
- Are P6A/P6B acceptance matrices sufficient to verify negative cases and no bypass?
- Do retries/resumes preserve plan and attempt history?

**Design consultation requested**
- Confirm how busy/blocked/setup states are surfaced in the five-workspace UX without exposing unnecessary lock implementation details.
- Confirm how ordinary chat is told it is temporarily blocked by a running benchmark, with clear reason and safe retry action.
- Confirm how an unresolved policy recovery is presented as a host-wide operational block, not as a generic model setup error.

**PM review requested**
- Confirm the recommended HGC split between interactive request leases and benchmark session leases.
- PM Decision 2026-12-28-05 settles fail-fast Busy, no hidden queue/auto-retry, exact prompt preservation, explicit retry and RequestId/AdmissionAttemptId/DispatchId semantics. Design/QC must review the user-facing presentation and independently verify the transport/process-start oracles.
- Confirm Global Mutex + protected ProgramData journal as the preferred Windows implementation direction, subject to Windows PowerShell 5.1 API proof and QC review.
- Confirm owner-SID enrollment policy; cross-SID recovery is intentionally not invented here.

**Owner-reserved**
- Any owner-approved cross-SID recovery authority.
- Any support for multi-account concurrent LocalAI use.
- Any target-machine operational test or power-policy mutation.
- Any change to the owner-configurable 80% default or current 20–99 range.

## 8. Source and evidence references

- PM Decision 2026-12-27-04: Projects/LocalAI_MainProject/ASSESSMENTS/PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md, branch project-continuity-context-2026-12-26.
- ADR-ENG-001: Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md.
- Route inventory: Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md.
- Crosswalk: Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md.
- Existing helper: LocalAI/Launcher/Engine/Compute/TemporaryProcessorCeiling.ps1, main/PR #16 blob 351415dc2074b4e32caf4adae11b3fb8fc0c48c2.
- Existing helper safety notes: LocalAI/Documentation/TEMPORARY_PROCESSOR_PERFORMANCE_CEILING_SAFETY_v0.16.0.txt, blob 1d4ff8ef84384146a6e6f0b0cff73a88445f7e39.
- Main StandaloneBenchmarks runner: LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1, blob de97a141df3a5f1001ee9658352bc8d0591360b7.
- PR #16 ExecutionCampaign engine: blob eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e.
- PR #16 TaskScaleDrift runner: blob a3645d3733389840e37c44daa7329c976104b9fc.
- PR #16 PipelineRunner: blob fbba9dbefec2f4ddc9751efb11bd009d60e170cf.
- Main Qwen4 SemanticPilot: blob f565d475fa0102ca404ed98856f61bf6ddefdc8d.
- PR #16 Qwen35Inference runner: blob b595a0b8904e8519843f42d7a20f677d960520e0.
- Microsoft kernel-object namespaces: https://learn.microsoft.com/en-us/windows/desktop/TermServ/kernel-object-namespaces
- Microsoft Mutex semantics: https://learn.microsoft.com/en-us/dotnet/standard/threading/mutexes
- Microsoft PowerSetActiveScheme: https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powersetactivescheme
- Microsoft PowerGetActiveScheme: https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powergetactivescheme
- Microsoft LockFileEx alternative: https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-lockfileex

## 9. Completion status

P6-A and P6-B architecture specifications are drafted. They are not source implementation, test execution, target qualification, or PM-approved implementation orders. Both remain subject to PM review, QC independent challenge and owner-reserved decisions.


## 11. PM Decision 2026-12-28-05 — product-facing admission and workspace contracts

These are normative architecture contracts and future test requirements, not evidence of current implementation.

### 11.1 Tools visible label, Other stable identity

The visible R1 workspace label is **Tools**; the persisted/internal workspace identity remains **Other**. This is a display alias only, not a sixth workspace or an update to the accepted Design v0.1 source. UI and evidence must distinguish the displayed label from the stable identifier.

### 11.2 Action-specific state resolution

Store implementation, operational availability, permission, qualification, use eligibility, roadmap and functional disposition as independent dimensions. Derive the headline state per requested action, in this order: Not permitted; Blocked for unknown/unverifiable state, integrity/health failure or unresolved recovery; Busy for temporary lane exclusion; Disabled; Unavailable/deferred for absent or unsupported implementation; Setup required for a known satisfiable missing prerequisite; Manual use only; Available. Qualification cannot override permission, Blocked, Busy, Disabled or Setup required. Direct manual chat and automatic routing are separate eligibility requests. Every headline includes reason, affected scope, remaining permitted action and next safe step.

### 11.3 Fail-fast Busy, prompt preservation and RequestId lifecycle

- Busy is rejected before HTTP generation dispatch and before process launch. There is no hidden queue, automatic retry, reconnect auto-submit or silent wait.
- Preserve the exact unsent prompt payload and payload hash in its originating composer/draft. Require an explicit user retry.
- `RequestId` is stable for one submitted user intent and preserved payload; `AdmissionAttemptId` is unique for every admission attempt including Busy; `DispatchId` is unique for each actual transport handoff.
- Busy creates an AdmissionAttempt record but no DispatchId. Its oracle is zero HTTP GenerationDispatchCount and zero ProcessStartCount.
- Persist dispatch intent/identity and record actual start at the true request/process boundary. Deduplicate same RequestId + same payload by returning/reconciling its recorded result; a changed payload is a new RequestId.
- A timeout/disconnect after actual handoff may have started is `OutcomeUnknown`. Reconcile the same DispatchId; never blindly resend. A second DispatchId requires proof of no prior handoff plus an explicit user retry, preserving RequestId lineage and prior events.
- A completed request returns the recorded result; uncertain outcomes remain unresolved until evidence reconciles them.

### 11.4 Open WebUI conditional integration

The external Open WebUI direct-runtime request path remains unsupported/unavailable as a protected LocalAI route until actual completion requests are proven to pass HGC or the direct path is prevented in the supported LocalAI product configuration and QC verifies that prevention. Launching the app, adding a wrapper or performing a startup/health pre-check does not prove request admission. AI Assistant direct single-model chat remains first-class and is served through the shared `InteractiveRequest` HGC admission path. The common gate must apply across runtime ports, adapters, roots, clients and processes; no alternate supported LocalAI client may bypass it.

## 10. Generation-transport call-site integration baseline

The source scan recorded in Route Inventory §10 examined all 58 candidate code files under LocalAI/Launcher, LocalAI/Tools and LocalAI/Start_* at PR #16 candidate commit 83e9dcbe8155a8b91d1af60bc308428c88c38c61. The product generation transports found are:

| Transport ID | Exact caller/source | P6-B integration obligation |
|---|---|---|
| GT-01 | PipelineEngine.ps1 / Invoke-LocalAIChatCompletion, PR #16 blob 6259a777ffdb7e073d5593e6fd391ee27d1e9112, lines 121–153 | Make this shared completion transport accept/verify an HGC lease and origin; used by ordinary chat/workflows and formal pipeline/standalone/legacy campaign routes. |
| GT-02 | ExecutionCampaignEngine.ps1 line 652, PR #16 blob eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e | Pass active benchmark origin/lease through GT-01; no independent policy call. |
| GT-03 | ExecutionCampaignEngine.ps1 direct POST /v1/chat/completions at line 1054, same blob | Route direct Qwen generation through P6-B guarded dispatch. |
| GT-04 | TaskScaleDriftUtilities.ps1 Invoke-TaskScaleChatCompletion, PR #16 blob f1a7196f988ac86097911abf835cda69de01e249, lines 165–189 | Replace direct request with P6-B dispatch for TaskScale, Sequential Drift and refusal calibration. |
| GT-05 | RustingStrataLifecycle.ps1 direct POST /v1/chat/completions at line 1152, PR #16 blob 4f597c656ad7f2f5200605161d8c20335f1069f2 | Keep the RustingStrata lifecycle adapter but guard its generation transport for both formal and interactive origins. |
| GT-06 | Qwen4RustingStrataLifecycle.ps1 direct POST /v1/chat/completions at line 295, PR #16 blob b262834edfa4bbb8e3501a68fb74ec14aed5f56e | Same shared admission contract; separate Qwen4 runtime adapter. |
| GT-07 | Qwen4SemanticPilot.ps1 direct POST /v1/chat/completions at lines 108 and 130, main blob f565d475fa0102ca404ed98856f61bf6ddefdc8d | Route both one-token probe and semantic generation through formal qualification boundary unless probe is moved to a proven non-generative endpoint. |
| GT-08 | PR #16 Qwen35Inference/run.ps1, blob b595a0b8904e8519843f42d7a20f677d960520e0, Invoke-LoggedCommand at line 160 | Guards process-based llama-bench and PolyStrata inference benchmarks, including options 8, 15 and 25; process launch itself is a P6-B dispatch for those workloads. |
| GT-09 | PR #16 RustingStrataLifecycle.ps1, blob 4f597c656ad7f2f5200605161d8c20335f1069f2, Invoke-Qwen36Cli lines 465–520 | Guards the RustingStrata CLI benchmark launched by Invoke-Qwen36Benchmark (options 6, 16 and 21); acquire P6-B/P6-A before child process begins. |

PipelineRunner formal/direct callers and StandaloneBenchmarks are consumers of GT-01, not separate transport implementations. ChatEnvironment/Open WebUI is an external client path: the LocalAI repository scan does not include the installed Open WebUI Python source or prove request interception. P6-B cannot be accepted until its generation requests are routed through or verifiably intercepted by HGC, or the direct unsupported path is prevented.

GET status/model/health calls, runtime unload, tokenizer counting and detokenization were observed but are not classified as generation dispatches from inspected source. Test-only Invoke-RestMethod stubs are not product transports. See Route Inventory §10.3 for the fixture list.

The static scan is complete for the defined repository code set at the stated commit; it is not an AST proof, target-local scan or proof against arbitrary user-created scripts. The Qwen35Inference menu action map is now completed in Route Inventory §10.5. The remaining external-source integration gate is Open WebUI/HGC request mediation. QC must still prove enforcement at the shared transport boundary with zero generation on every failed precondition.
