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

### 3.4.1 Protected owner enrollment and deterministic Mutex create/open flow

The intended target is Windows PowerShell 5.1 on .NET Framework 4.8. Use the framework Mutex constructor, Mutex.OpenExisting, Mutex.GetAccessControl, MutexSecurity and MutexRights. Do not rely on the separate System.Threading.AccessControl NuGet package or MutexAcl helper.

**A. Protected owner-enrollment record — verified before any mutex probe**

- Use a separate machine-wide provisioning record at canonical local path %ProgramData%\LocalAI\CoordinationEnrollment\v1\owner-enrollment.json. It is deliberately separate from the writable transaction-journal directory so runtime journal permissions cannot replace or delete the trust anchor.
- Provision it only through a deliberate owner-authorized administrative/installer provisioning step. Ordinary LocalAI startup/admission is read-only; it cannot create, adopt, elect, rewrite or rotate the owner identity.
- Record fields: schema/revision, stable host identity, exact versioned Global mutex name, canonical owner SID, approved OS principal SIDs and exact access-right policy, provisioning identity/timestamp and canonical-content digest or authenticated integrity value.
- The enrollment directory/file owner is SYSTEM or the explicitly designated provisioning principal. Its protected DACL grants the enrolled runtime owner SID read-only access and required OS-service read access; write/delete/owner-change/DACL-modification rights are limited to SYSTEM and the designated provisioning principal. The runtime owner has no write, delete-child or DACL-modification right over the enrollment path. Verify parent ACLs and inheritance so the runtime cannot replace the record through the parent directory.
- The transaction-journal directory has a separate DACL. The runtime owner may receive only the journal operations it needs there; those rights do not extend to the enrollment directory.
- Before any mutex operation, verify the canonical local ProgramData path, all parent components, owner, full DACL and inheritance, file type, non-reparse status, host identity, mutex name/version, SID syntax, approved principal/right set, schema and integrity value. Missing, malformed, stale, tampered, unreadable or mismatched enrollment returns CoordinatorUnavailable/Blocked before mutex acquisition, final-baseline reads, processor writes or generation.
- A changed owner SID/principal set requires a separate authorized provisioning/maintenance operation with preserved prior record and post-change verification. It is never a first-run or abandoned-mutex recovery side effect.
- The ACL is the primary write-prevention boundary; a canonical digest/authenticated integrity value detects unexpected content mutation. Key custody/rotation remains a provisioning implementation decision to be reviewed before implementation. A self-hash stored in the same freely writable record is not an integrity mechanism.

**B. Deterministic probe/create/open algorithm**

The mutex name is fixed, canonical and versioned. No caller-supplied name is accepted. Owner enrollment and ProgramData ACL validation must pass before step 1.

1. **Probe existing object with minimum rights.** Call Mutex.OpenExisting(name, MutexRights.Synchronize | MutexRights.Modify | MutexRights.ReadPermissions).
   - Success: an existing-object candidate was opened. Read the actual owner and complete relevant DACL with GetAccessControl; accept only an exact match to the enrolled owner/principal/right policy.
   - UnauthorizedAccessException: the named mutex exists but the caller lacks the requested limited rights. This is access denial, not absence. Fail closed immediately; do not call the constructor, request broader rights or repair the DACL.
   - WaitHandleCannotBeOpenedException: a documented missing-name candidate, but the API may also report an incompatible synchronization-object type or invalid name. The exact fixed name/namespace must already have been validated. Proceed to the secured constructor only to resolve absence versus a create/open race/type collision.
   - Any other error (invalid name/namespace, directory, I/O or argument error): unknown/invalid coordinator state; fail closed, not a missing-object result.

2. **Attempt secured creation only after the validated missing-name candidate.** Call the .NET Framework Mutex(Boolean, String, Boolean, MutexSecurity) constructor using initiallyOwned=false, the fixed Global name, a restrictive descriptor derived from the verified enrollment record, and the createdNew output flag.
   - Returns createdNew=true: a new object was created. Read its actual owner/DACL back with GetAccessControl and compare against the enrolled policy before any wait/acquisition. A readback, owner or DACL mismatch disposes the handle and blocks.
   - Returns createdNew=false: another process won the race after the missing-name probe. The constructor-supplied MutexSecurity was ignored. Dispose this handle, then reopen with exactly Synchronize | Modify | ReadPermissions and verify the actual owner/DACL. Do not use the constructor handle as proof of the existing object's security.
   - Throws UnauthorizedAccessException: the .NET Framework constructor documents this when an already-existing secured mutex does not grant the caller MutexRights.FullControl. Treat this as the race-created existing-object/access branch, not absence. Attempt OpenExisting with exactly Synchronize | Modify | ReadPermissions. If that limited-rights open succeeds, inspect the actual owner and complete DACL and accept only the enrolled policy. If it fails, including UnauthorizedAccessException, fail closed. Never retry with FullControl or broader rights.
   - Throws WaitHandleCannotBeOpenedException: a different synchronization-object type occupies the name or the name is invalid. Fail closed as a collision/invalid coordinator; do not retry creation.
   - Any other exception: fail closed as an uncertain create/open result. Preserve evidence; do not infer absence, retry with broader permissions or continue to baseline/policy/generation.

3. **Final security check before ownership.** After either the existing-object or newly-created-object branch, verify the actual owner SID and complete relevant DACL against the pre-enrolled policy. Only then may the owning thread wait/acquire the Mutex, capture its ManagedThreadId, inspect the durable journal and proceed with the established lock-before-final-baseline sequence. Object name, createdNew result, successful OpenExisting or successful wait alone is insufficient without descriptor verification.

4. **Uncertain create/open transition.** The first missing-name probe is not a reservation. createdNew=false and the constructor's FullControl UnauthorizedAccessException explicitly return to the limited-rights OpenExisting/readback path. If the object disappears, changes type, cannot be reopened/inspected, or otherwise produces an ambiguous transition, stop the admission attempt. Do not loop, silently recreate, use an unverified object or read a final baseline/write policy/dispatch generation on an uncertain branch.

**C. Owner-thread lifetime**

- Capture Thread.CurrentThread.ManagedThreadId at acquisition and store it with the in-memory lease owner state.
- Acquire, hold and release the Mutex on the same OS thread through a synchronous lexical try/finally; assert the ID immediately before ReleaseMutex.
- No Start-Job, separate runspace, async callback/continuation, thread-pool hop, yield or thread migration while ownership is held.
- If thread identity is lost/mismatched, do not attempt cross-thread ReleaseMutex. Preserve the durable journal and block further admission until same-owner recovery.
- AbandonedMutexException means the waiting thread has acquired the abandoned Mutex. It must inspect the durable journal while owning it. Abandoned does not mean clean/free. Only the pre-enrolled same SID may recover, and only when state is unambiguous.

These are architecture and future acceptance requirements. No target ProgramData provisioning, Mutex creation, P6 test or runtime validation has been performed.

### 3.4.2 Required P6-A ACL, enrollment and race acceptance additions

- Verify the supported .NET Framework 4.8 / Windows PowerShell 5.1 APIs are present; do not assume a package helper.
- Verify enrollment record source/path/owner/DACL/inheritance/integrity and that ordinary runtime owner cannot write/delete/re-enroll it before any Mutex probe.
- Verify OpenExisting missing-name candidate, initial limited-right access-denied, and invalid/other-object outcomes are distinct.
- Verify constructor-created new object (createdNew=true) has exact ACL readback before use.
- Verify create/open race createdNew=false reopens with only Synchronize/Modify/ReadPermissions and checks actual DACL.
- Verify exact FullControl UnauthorizedAccessException transitions to limited-rights OpenExisting; denied limited rights or hostile owner/DACL fails closed without broader retry or ACL repair.
- Verify WaitHandleCannotBeOpenedException from the constructor after a validated probe is treated as name collision/invalid, not retried as absence.
- Verify all uncertain branches prohibit acquisition, final baseline reads, policy writes and generation.
- Verify same ManagedThreadId acquire/release and abandoned-owner same-SID recovery.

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

A benchmark processor transaction must not enter restoration while an inference child may still be running or its state is unknown. Require every ProcessExecutionId from the active attempt to be confirmed exited and its available output/exit evidence and attempt outcome durably recorded first. ChildStateUnknown/BlockedUnresolved retains the applied policy and durable host blocker; do not restore AC/DC and do not admit generation until authorized process/attempt reconciliation completes.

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
| Process | processExecutionId, workloadId, processLaunchIntentId/launchIntentAt, routeId/GT-08-or-GT-09, executableCanonicalPath/hash/version/build, argumentVectorHash, workingDirectoryCanonicalPath, environmentIdentityHash, processId, processCreationFileTime/StartTimeUtc, ownerSid, sessionId, parentProcessId/parentCreationIdentity, jobObjectIdentity, jobMembershipState, createdSuspendedAt/resumedAt, processLifecycleState, exitTime/exitCode/terminationReason, stdout/stderr/outputRefsAndHashes |
| Dispatch boundary | requestId, admissionAttemptId, payloadHash, dispatchId, messageId (required for process-workload events; nullable for HTTP), httpGenerationDispatchCount, httpRequestBytesCommittedCount, processStartCount, processCreatedCount, resumeAuthorizationCommitCount, brokerResumeThreadApiEntryCount, brokerResumeThreadApiReturnCount, processResumedCount, boundaryEventRefs[], terminalNoHandoffEvidenceRef |
| Enrollment reference | ownerEnrollmentRevision, ownerEnrollmentDigest, verifiedOwnerSid, verifiedApprovedPrincipalPolicyRevision, enrollmentVerifiedAt |

| Recovery | recoveryState, priorOwnerIdentity, recoveryOwnerSid, recoveryAttempts[], lastRecoveryReason, childState, childDiscoveryEvidenceRefs[], jobRecoveryState, processReconciliationState |
| Terminal | transactionStatus, unresolvedBlocker, interruptedOutcome (including InterruptedOwnerDeath), childExitState, exitCodeOrUnavailable, terminationReasonOrUnavailable, outputDigestOrUnavailable, journalFlushVerification, processorPolicyRestorationStatus, restoredVerifiedAt, terminalAt, evidenceRefs |

Process-resume event/counter mapping is normative and each event is correlated to ProcessExecutionId, WorkloadId, AttemptId, DispatchId and MessageId (MessageId is required for process-workload events):
- HGC alone writes `ResumeAuthorizationCommitted` and increments `resumeAuthorizationCommitCount` when the one-use authorization and process-workload DispatchId are durably committed after verified PreparedContainedWorkload.
- Broker alone writes `ResumeThreadApiEntered` and increments `brokerResumeThreadApiEntryCount` at actual native API entry; it separately writes `ResumeThreadApiReturned` and increments `brokerResumeThreadApiReturnCount` with exact native result/error.
- Broker records `processResumedCount` only when the returned previous suspend count is exactly 1. Authorization commit, API entry, API return and actual unsuspension are separate facts. HTTP dispatch counters remain independent.
- Missing or ambiguous Broker API-entry/API-return evidence after HGC authorization remains `OutcomeUnknown / BlockedUnresolved` under the same DispatchId; no new DispatchId or retry is permitted.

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
| Owner process crashes while an inference child may survive | Keep host blocker; do not restore processor policy or admit any LocalAI generation until the exact child is confirmed exited and process/attempt evidence is reconciled. Ambiguous child remains ChildStateUnknown/BlockedUnresolved. |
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
- A durable ProcessLaunchIntent/ProcessStartedInJob record identifies any in-flight process workload; recovery proves its child exited or stops the exact proven child before P6-A restore.
- Ambiguous/missing child identity preserves ChildStateUnknown/BlockedUnresolved; policy is not restored and generation remains blocked.
- Same owner SID can recover only through validated identity and safe comparison.
- Different SID cannot recover.
- Corrupt/missing journal, unknown schema and PID reuse fail closed.

**P6A-AC-06 Residual race honesty**
- Tests inject a third-party change before comparison, after comparison where controllable, between AC/DC, during run and at restore.
- Tests verify observable conflicts and non-overwrite behavior.
- Documentation states that an unrelated actor may race the comparison/write window; no CAS/no-race claim is made.

#### 3.8.1 Exact principal × protected-object rights matrix

This is the proposed R1 access policy, not a claim that ACLs or identities have been provisioned. Rights are Windows access-mask names and hexadecimal values. Object owner and DACL are verified independently.

The runtime owner is the single enrolled interactive owner SID in OwnerSid. The designated provisioning principal is the dedicated virtual service SID for NT SERVICE\LocalAIEnrollmentProvisioner, resolved on the target machine to a binary SID during owner-authorized installation and stored as ProvisioningPrincipalSid. It must differ from OwnerSid and must not be a broad user/group SID. This proposal uses a dedicated virtual service account, not LocalSystem, LocalService or NetworkService. No service creation or provisioning is authorized here. The service token's service SID is the only additional application/service principal granted rights; SYSTEM is enumerated separately.

| Protected object | Required owner | Enrolled runtime OwnerSid | SYSTEM (S-1-5-18) | ProvisioningPrincipalSid | Other OS/service SIDs | All other principals |
|---|---|---|---|---|---|---|
| Fixed versioned Global Mutex | ProvisioningPrincipalSid | SYNCHRONIZE (0x00100000), MUTEX_MODIFY_STATE (0x0001), READ_CONTROL (0x00020000) only; no DELETE, WRITE_DAC, WRITE_OWNER or MUTEX_ALL_ACCESS. | MUTEX_ALL_ACCESS (0x001F0001) for OS-level recovery/maintenance; this does not authorize a different runtime SID to restore another SID's transaction. | SYNCHRONIZE, MUTEX_MODIFY_STATE, READ_CONTROL, WRITE_DAC and WRITE_OWNER for explicit provisioning/verification only; no DELETE. | None required. | No allow ACE. |
| %ProgramData%\LocalAI root and Coordination\v1 parent directories | SYSTEM | FILE_LIST_DIRECTORY (0x0001), FILE_TRAVERSE (0x0020), FILE_READ_ATTRIBUTES (0x0080), READ_CONTROL (0x00020000) and SYNCHRONIZE (0x00100000) only; no add, write, delete-child, DELETE, WRITE_DAC or WRITE_OWNER. | Full control for OS management. | FILE_LIST_DIRECTORY, FILE_TRAVERSE, FILE_ADD_FILE (0x0002), FILE_ADD_SUBDIRECTORY (0x0004), FILE_READ_ATTRIBUTES, READ_CONTROL and SYNCHRONIZE for creation/maintenance under the protected LocalAI root; no right to alter the ProgramData ancestor. | None required. | No allow ACE. |
| CoordinationEnrollment\v1 directory | ProvisioningPrincipalSid | FILE_LIST_DIRECTORY, FILE_TRAVERSE, FILE_READ_ATTRIBUTES, READ_CONTROL and SYNCHRONIZE only; no FILE_ADD_FILE, FILE_DELETE_CHILD, DELETE, FILE_WRITE_ATTRIBUTES, WRITE_DAC or WRITE_OWNER. | Full control for OS management/recovery. | FILE_LIST_DIRECTORY, FILE_TRAVERSE, FILE_ADD_FILE, FILE_READ_ATTRIBUTES, FILE_WRITE_ATTRIBUTES, FILE_DELETE_CHILD (0x0040), READ_CONTROL, WRITE_DAC, WRITE_OWNER and SYNCHRONIZE for explicit atomic enrollment creation/replacement/rotation. | None required. | No allow ACE. |
| owner-enrollment.json record and replacement temporary file | ProvisioningPrincipalSid | FILE_READ_DATA (0x0001), FILE_READ_ATTRIBUTES (0x0080), READ_CONTROL and SYNCHRONIZE only; no FILE_WRITE_DATA, FILE_APPEND_DATA, FILE_WRITE_ATTRIBUTES, DELETE, WRITE_DAC or WRITE_OWNER. | Full control for OS management/recovery; signature verification remains mandatory. | FILE_READ_DATA, FILE_WRITE_DATA (0x0002), FILE_APPEND_DATA (0x0004), FILE_READ_ATTRIBUTES, FILE_WRITE_ATTRIBUTES (0x0100), DELETE (0x00010000), READ_CONTROL, WRITE_DAC and WRITE_OWNER for signed replacement/rotation only. | None required. | No allow ACE. |
| Coordination\v1 transaction-journal directory | ProvisioningPrincipalSid | FILE_LIST_DIRECTORY, FILE_TRAVERSE, FILE_ADD_FILE, FILE_READ_ATTRIBUTES, READ_CONTROL and SYNCHRONIZE only; no FILE_DELETE_CHILD, DELETE, WRITE_DAC or WRITE_OWNER. | Full control for OS management/recovery. | FILE_LIST_DIRECTORY, FILE_TRAVERSE, FILE_ADD_FILE, FILE_READ_ATTRIBUTES, FILE_WRITE_ATTRIBUTES, FILE_DELETE_CHILD, READ_CONTROL, WRITE_DAC, WRITE_OWNER and SYNCHRONIZE for journal maintenance; no rights to enrollment data are implied. | None required. | No allow ACE. |
| Journal, temporary and replacement files below the transaction-journal directory | Creating runtime OwnerSid, with an explicit OWNER RIGHTS SID (S-1-3-4) ACE limiting implicit owner rights to READ_CONTROL only | FILE_READ_DATA, FILE_WRITE_DATA, FILE_APPEND_DATA, FILE_READ_ATTRIBUTES, FILE_WRITE_ATTRIBUTES, DELETE, READ_CONTROL and SYNCHRONIZE; no WRITE_DAC or WRITE_OWNER. OWNER RIGHTS prevents the file owner from receiving implicit WRITE_DAC. | Full control for OS management/recovery. | FILE_READ_DATA, FILE_WRITE_DATA, FILE_APPEND_DATA, FILE_READ_ATTRIBUTES, FILE_WRITE_ATTRIBUTES, DELETE, READ_CONTROL, WRITE_DAC and WRITE_OWNER for controlled journal maintenance only. | None required. | No allow ACE. |

Inheritance and boundary rules:

1. The %ProgramData% ancestor is OS-managed and is not re-owned or re-ACL'd by LocalAI. Verify its canonical local path and reject reparse/redirected components. The LocalAI root and each security-boundary directory use an explicit protected DACL; no broad inherited ACE may flow from a parent.
2. The Global Mutex has a non-inheritable explicit security descriptor. Runtime OwnerSid opens it only with Synchronize | Modify | ReadPermissions, corresponding to the three narrowly allowed runtime rights above. The constructor's FullControl requirement is never a routine runtime fallback.
3. The enrollment directory DACL is protected from parent inheritance. The record and its replacement file inherit only the explicit enrollment-directory ACEs. Runtime OwnerSid is read-only throughout this subtree; no journal ACE is inherited into it.
4. The transaction-journal directory has a separate protected DACL. Journal/temp/replacement files inherit only its explicitly defined file ACEs (OI/CI as applicable). The OWNER RIGHTS ACE is present on each file so its runtime creator cannot change the DACL or owner merely because it created the file. Runtime may replace/delete only named journal files in this directory; it has no FILE_DELETE_CHILD right on the directory.
5. SYSTEM is the only general OS principal granted in the base policy. LocalAIEnrollmentProvisioner is the sole additional service principal. No LocalService, NetworkService, TrustedInstaller, Administrators, Users, Authenticated Users or Everyone allow ACE is granted. Any future service identity requires a new explicit PM-reviewed matrix row and enrollment revision.
6. All other principals are denied by absence of an allow ACE. Any unexpected explicit/inherited ACE, owner mismatch, unprotected parent boundary, broad grant, unresolved SID or reparse/redirect condition invalidates enrollment/coordinator state and fails closed before mutex acquisition, baseline read, policy write or generation.
7. The provisioner resolves and records OwnerSid and ProvisioningPrincipalSid as binary SIDs from the actual target token/service identity. Runtime compares the caller token SID byte-for-byte with OwnerSid and verifies the provisioner service SID resolves to the designated service identity; display names are diagnostic only. The identities cannot be inferred from group membership or whichever process first creates the Mutex.

#### 3.8.2 Enrollment integrity and key-custody proposal

Use a signed canonical enrollment record, not an ACL-only assertion and not a digest stored beside freely replaceable content. The proposed signing scheme is RSA-3072 with SHA-256 and RSASSA-PKCS1-v1_5. The private key is non-exportable in the Windows LocalMachine CNG key store using the Microsoft Software Key Storage Provider. Its key ACL permits private-key signing operations only to ProvisioningPrincipalSid; SYSTEM and runtime OwnerSid do not receive ordinary key-use ACEs. Runtime OwnerSid receives only the public verification key.

The runtime verification public key is pinned by Authenticode-signed LocalAI release/package trust metadata, not trusted merely because a public key is copied into owner-enrollment.json. The signed record covers canonical serialized bytes for schema/version, host identity, coordinator name/version, OwnerSid, ProvisioningPrincipalSid, the complete principal/object/rights/inheritance/owner policy revision, enrollment revision/sequence, creation/rotation metadata and key identifier. Runtime validates the signature against the release-pinned public-key fingerprint and then validates the protected record path, owner, DACL, inheritance, host and SID bindings before any Mutex probe. A hash may be retained for diagnostics, but a hash alone is not authentication.

Only the explicitly owner-authorized LocalAIEnrollmentProvisioner service may create/sign/rotate enrollment records. Ordinary runtime may verify the signature and read the record but cannot sign, rewrite, replace, delete, rotate or modify the verification trust anchor. The proposed service identity and CNG key are architecture prerequisites only; they have not been created or provisioned. SYSTEM retains OS-level management/recovery access but is not the ordinary signing principal in this proposal.

Provisioning creates a non-exportable machine key, records its key identifier and public-key fingerprint, signs the canonical record and verifies the saved bytes/signature by readback before admitting runtime. Rotation is explicit and owner-authorized: verify the existing record, provision a new non-exportable key, distribute/pin its public key through a signed release trust update, dual-sign the transition record with old and new keys, verify the new revision, then revoke the old key only after supported runtime packages accept the new trust anchor. No automatic rotation or first-run self-enrollment is permitted.

The recommended backup/recovery policy does not export or copy the private key. Back up signed public trust metadata and record history only. If the machine key is lost or its key store cannot be verified, fail closed and require owner-authorized re-enrollment with a newly provisioned key and signed trust-anchor update; do not accept an unsigned replacement or recreate a key silently. Compromise or unexplained use of the signing key revokes that key identifier, blocks coordinator admission, preserves forensic enrollment/journal evidence and requires a new independently authorized trust chain. Private-key escrow is not part of this proposal and would require a separate owner/PM decision.

Threat model: signature plus protected DACL prevents an ordinary runtime owner, journal writer or unprivileged local principal from silently rewriting the owner record and material used to authenticate it, and detects record replacement/replay across host or enrollment revision. It does not defend against compromise of the designated provisioning service/private key, SYSTEM, a privileged local administrator using ownership/backup privileges, kernel/boot compromise or physical/offline modification outside the stated Windows ACL/signature trust boundary. Those actors are trusted provisioning/host administrators in this proposal. QC/PM must review this trust model and the exact target .NET Framework 4.8 CNG verification surface before any implementation authorization.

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
- P6A-T25 First provisioning: validate the protected pre-enrolled owner/approved-principal record at the canonical separate ProgramData enrollment path, its owner/DACL/inheritance/integrity and read-only runtime access before a new Global Mutex is created; then verify createdNew=true DACL readback before acquisition.
- P6A-T26 Branch-complete create/open: validate the missing-name probe; inject the constructor UnauthorizedAccessException for an existing secured Mutex lacking FullControl and prove transition to OpenExisting(Synchronize|Modify|ReadPermissions); cover createdNew=true, createdNew=false create race, limited-right open failure, actual owner/full-DACL readback, WaitHandleCannotBeOpenedException name collision, invalid/uncertain errors, and zero acquisition/baseline/policy/generation on every unsafe branch.
- P6A-T27 Compatible pre-existing Mutex: OpenExisting requests only required rights, reads actual owner/DACL and accepts only exact approved policy.
- P6A-T28 Hostile/mismatched pre-existing Mutex DACL: broad/unexpected write or control ACE, wrong owner or denied ReadPermissions yields fail-closed; no silent repair, setting write or generation.
- P6A-T29 ProgramData trust roots: separately verify the immutable owner-enrollment directory/file ACL and the writable journal directory ACL, parent inheritance, canonical host/root identity and reparse/redirect checks; runtime owner cannot replace enrollment even though it may append journal records.
- P6A-T30 Thread and abandoned ownership: ManagedThreadId is unchanged at release; an injected different-thread release is refused; AbandonedMutexException is treated as acquired ownership, same-SID journal is inspected, foreign-SID recovery is denied.
- P6A-T31 Owner-enrollment tamper/unauthorized-write negative: modify/replace/delete the record, alter owner SID or approved rights, widen a parent/child DACL, introduce a reparse/redirect, corrupt schema/integrity, or run as an unapproved SID; prove validation fails before Mutex creation/probe, baseline read, journal mutation, policy write or generation. Verify only the separately authorized provisioning identity can change the record and runtime owner is read-only.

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
- DispatchBenchmarkProcess(attemptContext, processWorkloadSpec) returns ProcessExecutionEvidenceRef; HGC/P6-B validates and correlates the workload through its fixed private BrokerProcessClient, while the Runtime/Process Broker alone resolves and invokes the native ProcessFactory. The production route interface accepts workload data only, never a caller-supplied process factory/delegate.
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

HTTP completion dispatch alone is insufficient for GT-08 and GT-09. Any process-based inference benchmark must enter a typed `DispatchBenchmarkProcess` boundary before the Broker's native process-creation path can be invoked.

**Required workload identity and frozen evidence**

- Origin kind is `BenchmarkCampaign` or `FormalQualification`; interactive and deterministic-no-inference origins cannot invoke this operation.
- Campaign workloads identify `CampaignId`, `JobId`; formal qualification workloads identify `QualificationRunId`, `QualificationUnitId/CaseId`. Both require a unique `AttemptId`.
- Require `StageId`, `GenerationId` where applicable, unique `WorkloadId`, workload type and route/transport ID (GT-08 or GT-09).
- Bind immutable manifest/plan identity and hash, frozen policy snapshot/revision/hash, verified P6-A `BenchmarkSession` lease ID, OwnerSid and clean/recovered journal state.
- Bind executable identity: canonical full path, file hash, version/build identity and expected allowlisted workload type.
- Bind exact argument vector and argument-vector hash (not only a shell command string), canonical working directory, environment identity hash and non-secret environment variables; secrets are excluded from logs/hashes and captured only through approved secret-reference identity if necessary.
- Bind runtime adapter/build, exact model artifact identity/hash, launch/generation profile and other required qualification-envelope identity. Any route/hash/manifest/profile mismatch fails before process creation.
- HGC/P6-B allocates and durably binds `ProcessExecutionId` to the validated WorkloadId/AttemptId before sending the prepare request to the Broker.

**Admission and creation-time Job boundary**

1. Validate formal origin and all Campaign/Qualification/Unit/Attempt/Stage/Workload identities.
2. Verify immutable plan/manifest, workload allow-list, executable path/hash/build, exact arguments, working directory, environment and route.
3. Verify OwnerSid, interactive SessionId, P6-A `BenchmarkSession` lease and clean/recovered journal.
4. Verify frozen processor policy is applied/read back. No Broker request or child creation is reachable before `PolicyVerified`.
5. The Broker creates a dedicated unnamed, non-inheritable Job Object, configures and reads back `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`, and verifies that neither `JOB_OBJECT_LIMIT_BREAKAWAY_OK` nor `JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK` is set. `CREATE_BREAKAWAY_FROM_JOB` is prohibited.
6. Before calling `CreateProcessW`, the Broker constructs `STARTUPINFOEX` and a valid process-thread attribute list containing the exact Job handle in `PROC_THREAD_ATTRIBUTE_JOB_LIST`. The attribute-list storage and Job-handle array remain valid until the attribute list is destroyed. The Broker calls native `CreateProcessW` with `EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED`. The selected Job association is requested as part of process creation; the primary thread is not resumed by this API call.
7. The documented Job-list design assigns the child to the listed Job before the initial thread is allowed to run. After a successful `CreateProcessW` return, and while the primary thread remains suspended, the Broker verifies the returned exact process handle against the intended Job using `IsProcessInJob` and the relevant Job membership/limit readback. Only after verification may it durably flush/read back `ProcessStartedInJob`. `AssignProcessToJobObject` is not a subsequent step in this R1 path.
8. After exact Job membership/limit verification, Broker durably flushes and reads back the Broker-authored ProcessStartedInJob record. It contains exact PID plus process-creation FILETIME, parent Broker identity, OwnerSid/SessionId, executable identity, Job identity/membership evidence, argument-vector hash, working-directory identity/hash, environment identity/hash, and ProcessExecutionId/WorkloadId/AttemptId. The record is operational evidence, not a self-authenticating recovery credential. HGC validates it only over the live authenticated Broker IPC session against its durable ProcessLaunchIntent and active lineage; only after that match may Broker transfer the exact restricted observer handle.
9. HGC/P6-B durably commits `ResumeAuthorizationCommitted` and increments `ResumeAuthorizationCommitCount`, binding the one DispatchId to RequestId, AdmissionAttemptId, payload hash, ProcessExecutionId and ProcessStartedInJob. This is one-use authorization only, not proof of native API entry or process resumption. HGC sends a durable, message-correlated `ResumeBoundaryRecorded` acknowledgement. Only after validating that acknowledgement may Broker invoke `ResumeThread` once on the retained exact primary-thread handle. Broker records `ResumeThreadApiEntered` / `BrokerResumeThreadApiEntryCount` at actual API entry and `ResumeThreadApiReturned` / `BrokerResumeThreadApiReturnCount` with exact native result/error. `ProcessResumedCount` increments only when the returned previous suspend count is exactly 1; missing or ambiguous API entry/return proof remains `OutcomeUnknown / BlockedUnresolved` under the same DispatchId.
10. Hold the `BenchmarkSession`/policy until exact child and descendant exit, attempt/output reconciliation and P6-A restore/blocker handling. Cancellation/recovery use exact handles and verified identity/membership only.

**Platform and failure contract**

- `PROC_THREAD_ATTRIBUTE_JOB_LIST` requires Windows 10 or later, or Windows Server 2016 or later. The actual target OS/build and nested-Job compatibility are unverified and must be established by a future authorized platform preflight. An unsupported OS, incompatible Job hierarchy, failed attribute-list construction/update or failed security/preflight check blocks before `CreateProcessW`; there is no fallback to the old create-suspended-then-assign sequence.
- A successful `CreateProcessW` return is followed by exact process identity, Job membership and limit verification before `ProcessStartedInJob` or ResumeThread. Verification failure means no resume; use the retained exact process handle for controlled cleanup only when the Broker still owns and has revalidated that handle. If exact termination/exit cannot be proven, retain ChildStateUnknown/BlockedUnresolved.
- A returned API failure is recorded with its exact error. Do not resume, retry automatically or use another creation path. Absence of `PROCESS_INFORMATION`, an empty Job list or a lost response is not generic proof that no child exists.
- If the Broker terminates while `CreateProcessW` is still executing and before a durable API result/usable process identity is available, classify `CreationOutcomeUnknown / ChildStateUnknown`. The public API contract does not define a transactional rollback or a complete interruption-time outcome. Do not infer that no child exists, that Job association completed, that last-handle close contained a child, or that the attempt is safe to retry. Keep the host-wide blocker and P6-A state unresolved.
- Creation counters are not workload-handoff counters. `ProcessStartCount` increments at CreateProcessW entry; `ProcessCreatedCount` increments only when the call returns successfully with valid process/thread handles and creation identity. Neither creates a DispatchId. For HTTP generation, `DispatchId` is allocated at the actual HTTP transport boundary. For process workloads, HGC allocates/correlates the single `DispatchId` in `ResumeAuthorizationCommitted` after verified `ProcessStartedInJob` and `PreparedContainedWorkload`; this is an authorization commit, not Broker native API entry or process resumption. Broker may enter `ResumeThread` only after validating the matching acknowledgement and must record native API entry, return and actual unsuspension separately.

**Actual process-start and no-handoff evidence**

- Record durable `ProcessCreateCallEntered` and increment ProcessStartCount at native CreateProcessW entry. ProcessCreatedCount increments only on a successful return with valid PROCESS_INFORMATION handles and creation FILETIME. A successful suspended creation is not a workload handoff.
- Any pre-API rejection asserts ProcessStartCount == 0. A returned CreateProcessW failure records the exact error and does not resume or retry. If the call was interrupted, the result is ambiguous, or usable identity was lost, record CreationOutcomeUnknown/ChildStateUnknown; do not assert NoHandoffProven or absence of a child from missing outputs alone.
- After a successful return, exact Job membership and limit readback must precede ProcessStartedInJob. A membership/limit/journal failure blocks ResumeThread. A still-owned exact process handle may support controlled cleanup and wait; otherwise preserve ChildStateUnknown/BlockedUnresolved.
- At actual HTTP generation-transport entry, allocate DispatchId and durably record HttpGenerationDispatchCallEntered with GenerationDispatchCount. HttpRequestBytesCommittedCount is recorded separately at the actual send boundary. Only authoritative NotSent plus zero committed bytes proves no HTTP handoff.
- HGC commits process-workload resume authorization only in its durable ResumeAuthorizationCommitted event and increments ResumeAuthorizationCommitCount. This event allocates/correlates the single DispatchId for the attempt; it does not prove entry into native ResumeThread. Broker records ResumeThreadApiEntered and increments BrokerResumeThreadApiEntryCount at actual native API entry, then records ResumeThreadApiReturned and increments BrokerResumeThreadApiReturnCount with the exact native result/error. ProcessResumedCount increments only when the returned previous suspend count is exactly 1. Missing or ambiguous Broker API-entry/return evidence after HGC authorization remains OutcomeUnknown / BlockedUnresolved under the same DispatchId.
- No DispatchId before ResumeAuthorizationCommitted does not, by itself, prove that no suspended process object exists. `NoHandoffProven` for the process-workload boundary and exact child-creation/termination reconciliation are separate facts. A new AdmissionAttemptId/DispatchId is prohibited until the prior creation and child state are resolved and the user explicitly retries.
- Positive fixture proves ProcessLaunchIntent flush → Job configuration/readback → STARTUPINFOEX with PROC_THREAD_ATTRIBUTE_JOB_LIST and PROC_THREAD_ATTRIBUTE_HANDLE_LIST → explicit standard-handle allowlist → CreateProcessW(EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED, bInheritHandles=TRUE) → successful return → exact Job-membership/limit readback → durable ProcessStartedInJob flush/readback → PreparedContainedWorkload identity/observer transfer → HGC ResumeAuthorizationCommitted/DispatchId → Broker validation of the durable ResumeBoundaryRecorded acknowledgement → Broker ResumeThreadApiEntered → ResumeThreadApiReturned with exact result → ProcessResumedCount increment only for previous suspend count 1 → exact exit/output evidence.

**Route coverage**

- GT-08 covers process-inference benchmark launches from Qwen35Inference, including llama-bench options 8 and 15 and PolyStrata inference option 25. The same menu has formal HTTP smoke options 4, 12 and 22 that remain governed by `DispatchGeneration`, plus RustingStrata CLI process-benchmark options 6, 16 and 21 as described by GT-09.
- GT-09 covers RustingStrata CLI benchmark process launch for Qwen3.6 options 6, 16 and 21. The external process's internal prompt/token workload is model inference and therefore benchmark-class.
- Pure downloads, no-load preflight, static status, build/prepare, stop/unload, recovery and option 19 start-with-reused-smoke do not enter this process-dispatch operation unless a future source change actually starts a new inference workload. Every source revision that changes the menu/helper map must refresh route mapping.

The contract is architecture only. It does not authorize creating a harness, starting processes, running benchmarks or testing the user's target.

### 4.5.2 Broker-owned production ProcessFactory, standard-handle allowlist and resume boundary

HGC/P6-B and the Runtime/Process Broker have deliberately separate authority. HGC/P6-B is the sole public workload-admission, plan/policy-validation, ProcessExecutionId/DispatchId-correlation, attempt/outcome/retry and P6-A lease authority. The Broker is the sole normal native process-lifecycle executor and evidence owner; it does not admit generation, independently assign DispatchId, authorize retry, release the lane or declare a generation outcome.

1. DispatchBenchmarkProcess(attemptContext, processWorkloadSpec) remains data-only. HGC/P6-B's private bootstrap registers exactly one immutable BrokerProcessClient. It has no configurable Broker endpoint, generic process-launch API, arbitrary delegate, callback, ProcessFactory, ProcessStartInfo, shell command or caller-supplied executable-start action.
2. The operation is reachable only after HGC/P6-B validates formal origin, immutable campaign/qualification plan, workload hash, OwnerSid/SessionId, P6-A BenchmarkSession lease, clean/recovered journal, frozen policy verification, executable/version/hash, exact argument vector/hash, working directory, environment identity, runtime/model/profile identity and route preflight.
3. HGC allocates ProcessExecutionId and binds WorkloadId/AttemptId before sending authenticated PrepareContainedWorkload. Broker authenticates HGC/P6-B and HGC/P6-B authenticates Broker using the fixed protocol version, restrictive local IPC DACL, remote-client rejection, peer PID plus creation FILETIME, OwnerSid, SessionId, canonical executable path/hash/signature, Broker instance identity, immutable workload tuple and one-time authorization nonce. Same-OwnerSid pipe access alone is not process authentication. No caller-supplied pipe name or endpoint override is accepted.
4. Broker privately constructs/registers one immutable production native ProcessFactory for its process lifetime. Only the fixed Broker IPC handler can invoke it for one unique ProcessExecutionId/WorkloadId/AttemptId after validating the typed prepare request. Production routes, modules, plugins and requests cannot substitute a factory or test seam.
5. Broker is the sole normal owner/custodian of native PROCESS_INFORMATION process and primary-thread handles, the dedicated Job Object handle, process-creation identity, descendant/Job membership supervision, termination/control rights, stdout/stderr capture and append-only launch/exit/termination evidence. These control, Job, IPC and journal handles are non-inheritable; the child receives no Broker or Job control handle. Broker-side stdout/stderr pipe read ends are non-inheritable.
6. For child standard streams, Broker uses STARTF_USESTDHANDLES and an explicit PROC_THREAD_ATTRIBUTE_HANDLE_LIST in the same STARTUPINFOEX attribute list as PROC_THREAD_ATTRIBUTE_JOB_LIST. The allowlist contains only the child-side stdout and stderr capture write handles, plus an adapter-defined stdin handle only when that workload requires stdin. Every selected child-side handle is explicitly inheritable and is the only handle listed for inheritance. Broker read ends, Job handle, process/thread control handles, IPC handles, journal handles and all unrelated handles remain non-inheritable and excluded. bInheritHandles=TRUE is used only with this exact allowlist. Attribute-list storage and both attribute arrays remain valid through the complete CreateProcessW call. Unsupported or failed allowlist/attribute setup is a pre-call hard failure; no broad-inheritance or alternate-launch fallback is permitted.
7. Broker creates a dedicated unnamed, non-inheritable Job Object, configures and reads back JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE, and verifies that neither JOB_OBJECT_LIMIT_BREAKAWAY_OK nor JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK is enabled. CREATE_BREAKAWAY_FROM_JOB is prohibited. It then calls CreateProcessW with EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED; the Job association is requested at process creation. The primary thread remains suspended.
8. After successful return, Broker retains exact process/primary-thread handles, PID and creation FILETIME; verifies exact process identity, Job membership and Job-limit readback; then durably flushes/reads back the Broker-authored ProcessStartedInJob record before returning PreparedContainedWorkload. The record contains the exact launch and Job identity fields and ProcessExecutionId/WorkloadId/AttemptId; it is operational evidence, not a self-authenticating recovery credential. HGC validates it only over the live authenticated Broker IPC session against its durable ProcessLaunchIntent and active lineage.
9. HGC receives the exact duplicated read-only process observer handle over the same live authenticated Broker IPC session, only after matching the ProcessStartedInJob identity to its own intent. Rights remain SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION; HGC receives no PROCESS_VM_READ, terminate/suspend/resume or Job rights. The exact handle is the authority for subsequent process-object observation and may remain usable after Broker exit while this HGC instance retains it. A persisted record alone never authorizes PID reopening after Broker exit. If HGC restarts while Broker remains alive, it may reattach only through fresh authenticated IPC, the same ProcessExecutionId/MessageId and a fresh exact observer-handle transfer. If Broker has exited before that transfer, or HGC restarts after Broker exit without retaining the handle, no PID reopen or candidate scan is permitted; remain UnknownOrUnstable / BlockedUnresolved. Limited-rights observations through a held exact handle remain wait/signal state, image path and owner-token identity only.
10. HGC durably records ResumeAuthorizationCommitted with the one DispatchId bound to RequestId, AdmissionAttemptId, payload hash, ProcessExecutionId and ProcessStartedInJob evidence. This is an authorization commit only, not proof that the native API was entered or that a process resumed. HGC sends a durable, message-correlated ResumeBoundaryRecorded acknowledgement. Broker validates the exact ProcessExecutionId, MessageId and acknowledgement before invoking native ResumeThread exactly once on the retained primary-thread handle.
11. Broker records ResumeThreadApiEntered / BrokerResumeThreadApiEntryCount at the actual instrumented native API entry and ResumeThreadApiReturned / BrokerResumeThreadApiReturnCount with the exact native return/error. ProcessResumedCount increments only if the API return's previous suspend count is exactly 1. Missing or ambiguous API-entry/return proof after authorization remains OutcomeUnknown / BlockedUnresolved under the same DispatchId; it does not authorize a new DispatchId or retry.
12. Broker reports exact process/descendant exit identities and statuses, termination reason, stdout/stderr spool references/hashes, terminal flush/readback, Job evidence and explicit unavailable fields through typed append-only messages. HGC/P6-B durably records received evidence and alone determines the workload outcome. No Broker state transition releases the HGC lane or P6-A lease.
13. Same MessageId plus identical canonical payload hash is idempotently reconciled to the prior Broker state while the same Broker instance remains live and authenticated. Timeout/disconnect/restart queries the same ProcessExecutionId and MessageId through that live Broker; if Broker has exited and HGC lacks an already-transferred exact observer handle, a persisted record cannot authorize PID reopening. A new AdmissionAttemptId requires read-back-proven no-handoff and resolved prior child state plus explicit HGC/user retry. The test-only spy/fake seam remains internal to the Broker's own test assembly/build.



**Documented Windows API references for the restricted observer and child handle list**

- Microsoft, [UpdateProcThreadAttribute](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-updateprocthreadattribute): `PROC_THREAD_ATTRIBUTE_HANDLE_LIST` entries must be inheritable and require `bInheritHandles=TRUE`; the attribute value must remain valid until the attribute list is deleted. The same API documents `PROC_THREAD_ATTRIBUTE_JOB_LIST` availability.
- Microsoft, [Inheritance (Processes and Threads)](https://learn.microsoft.com/en-us/windows/win32/procthread/inheritance): standard-handle inheritance uses `STARTF_USESTDHANDLES`; a specific child handle list is supplied through `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`.
- Microsoft, [QueryFullProcessImageNameW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew): the process handle may use `PROCESS_QUERY_LIMITED_INFORMATION`.
- Microsoft, [OpenProcessToken](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-openprocesstoken): opening a process token requires `PROCESS_QUERY_LIMITED_INFORMATION` on the process handle.
- Microsoft, [GetTokenInformation](https://learn.microsoft.com/en-us/windows/win32/api/securitybaseapi/nf-securitybaseapi-gettokeninformation): non-TokenSource information requires `TOKEN_QUERY` on the token handle.

### 4.5.3 Broker/HGC loss, restricted recovery identity and session-exit contract

A parent Broker can terminate before, during or after process creation; HGC can also fail while Broker survives, or the interactive session can end. Mutex abandonment, parent-process exit, a Job-close notification or a missing API result does not by itself establish child exit, workload outcome, output completion or resource return. Durable journal state remains blocked while ownership, process, descendant, output or resource state is uncertain.

**HGC loss while Broker survives**

1. Broker must not accept a new prepare/launch or any new resume authorization without a live authenticated HGC session. A reconnect is not a new admission.
2. If Broker has not received and validated the matching durable ResumeBoundaryRecorded acknowledgement, it must not call ResumeThread. It may clean up only the exact suspended child it created, through its retained exact handles, and must await confirmed exit. If identity, cleanup or exact exit cannot be established, retain ChildStateUnknown / BlockedUnresolved.
3. If Broker already received and validated the matching one-use acknowledgement before HGC loss, that already-authorized ResumeThread operation may proceed exactly once despite HGC exit. It does not authorize another prepare, resume, attempt or dispatch.
4. If the bounded CLI workload has already resumed, Broker continues supervising that already-authorized workload under its existing Job/process ownership and immutable workload constraints. HGC death alone is not cancellation and is not grounds to kill an active child.
5. Broker retains append-only process, descendant, stdout/stderr, API-entry/API-return, exit and termination evidence. Broker does not declare the HGC outcome, release the HGC lane/P6-A lease, authorize retry, restore policy or mark resources reusable.
6. A relaunched HGC may reattach only while the same Broker instance remains alive and can be re-authenticated over the fixed IPC protocol; it must reconcile the same ProcessExecutionId/MessageId and P6-A intent and receive a fresh exact restricted observer handle. If Broker has exited and the relaunched HGC does not already hold the transferred observer handle, the persisted Broker record is not a recovery credential and cannot authorize PID reopening. Retain UnknownOrUnstable / BlockedUnresolved. Until reconciliation completes, no new admission/generation, retry, policy restoration, resource reuse or InteractiveReady is allowed.

**Broker death and exact HGC recovery observation**

- The public CreateProcessW/UpdateProcThreadAttribute contract does not document a transactional rollback or complete child/Job state if Broker terminates while CreateProcessW is executing before a durable result or usable PROCESS_INFORMATION is available. Record CreationOutcomeUnknown / ChildStateUnknown. Do not infer no child, successful Job association, KILL_ON_JOB_CLOSE containment, process exit, no-handoff or retry permission from missing PROCESS_INFORMATION, an empty Job list, Broker exit or a lost API result.
- A successful CreateProcessW return followed by Broker death before the durable ProcessStartedInJob record is also unresolved. HGC must not promote a candidate in this interval. In-flight creation and post-return/pre-record windows remain UnknownOrUnstable / BlockedUnresolved.
- The durable Broker ProcessStartedInJob record is operational evidence, not a self-authenticating recovery credential. HGC may match its complete identity fields against ProcessLaunchIntent only over the live authenticated Broker IPC session. Positive process-object observation then requires the exact restricted observer handle transferred through that session. HGC may continue to observe that already-held handle after Broker exit; a record on disk alone never authorizes reopening a PID.
- HGC does not reopen a PID from the persisted ProcessStartedInJob record after Broker exit. It uses only an exact restricted observer handle already transferred over authenticated live Broker IPC. If HGC restarts while Broker remains alive, it must reauthenticate the same Broker instance, reconcile the same ProcessExecutionId/MessageId and obtain a fresh restricted handle. If Broker exited before transfer, or HGC restarted after Broker exit without retaining the handle, there is no positive candidate observation.
- If the live authenticated Broker handoff or exact observer handle is absent, inaccessible, ambiguous or inconsistent, HGC must not use the persisted record to reopen a PID and must not scan by process name, image, parent PID or guessed PID or expand rights. Retain UnknownOrUnstable / BlockedUnresolved.
- A pre-resume suspended child may be observed as lifecycle substate PreResumeSuspendedOrphan only through an exact restricted process handle already transferred to HGC over authenticated live Broker IPC. Without that handle, a durable record alone does not establish an observable candidate. This is not a sixth resource category, not a completed workload and not proof of device safety. It remains blocked and non-reusable.

**Planned and unplanned interactive-session exit**

1. A planned logoff/restart requires explicit same-session LocalAI shutdown while HGC and Broker remain available: stop new admission, drain/resolve attempts, and retain a clean evidence trail.
2. The runtime adapter requests graceful stop/unload of the persistent interactive server/model, which remains outside the bounded CLI worker Job. The owner waits on the exact retained server process handle and separately reconciles descendants, terminal output, HGC outcome, P6-A policy restoration and adapter/device/resource-return evidence.
3. Only durable clean reconciliation marks the LocalAI session clean for planned exit. Otherwise record ShutdownBlocked / BlockedUnresolved; a logoff before this boundary is unplanned loss.
4. Unplanned logoff/session teardown removes same-session HGC/Broker observers and maps unresolved attempt/server/resource state to UnknownOrUnstable / BlockedUnresolved, unless fresh exact evidence later justifies a narrower resource state. No post-logoff observer, automatic containment, process-name/PID kill, automatic VRAM purge or restart is assumed.
5. No admission/generation, retry, policy restoration, resource reuse or InteractiveReady is permitted while ownership, attempt, descendants, output or resource/device state remains unresolved. If exact safe state cannot be established after owner relaunch, an owner-directed controlled Windows restart is a manual last resort, not automatic recovery.

The no-independent-supervisor baseline remains the first-RC choice: no separate per-user Guardian and no Session 0 SCM service. Warm residency across logoff is not required. The five resource categories remain ExpectedWarmIdle, ObservedPassiveResidency, ActiveOrphanOrWork, UnknownOrUnstable and ExitedButResourceStateUnknown; PreResumeSuspendedOrphan is only a lifecycle substate. Host stability, workload outcome, resource reusability and InteractiveReady remain four separate determinations.

**P6B-T36 crash-injection points**

T36 contains sixteen distinct proposed fault points: nine Broker-loss cases and seven HGC-loss/restart cases. All remain proposed and unexecuted.

**Broker-loss cases (1–9):**
1. After durable ProcessLaunchIntent and before CreateProcessW entry. Assert zero ProcessCreateCallEntered/ProcessStartCount and no child creation only where authoritative evidence proves the API was not entered; absent response alone is not no-handoff proof.
2. Broker terminates while CreateProcessW is in flight, before return. Record CreationOutcomeUnknown / ChildStateUnknown; infer neither child absence nor Job association, exit or retry permission.
3. Successful CreateProcessW return before Job membership/limit verification and durable ProcessStartedInJob readback. No observer handle exists; no candidate scan or PID reopen; remain UnknownOrUnstable / BlockedUnresolved.
4. After durable ProcessStartedInJob but before PreparedContainedWorkload/observer-handle handoff. The persisted record alone is not self-authenticating; HGC has no exact handle and must not reopen or scan. Remain ChildStateUnknown / BlockedUnresolved.
5. After HGC receives the prepared identity and exact restricted observer handle but before ResumeAuthorizationCommitted. HGC may wait/query only that exact held process object; no authorization or workload completion is implied.
6. After ResumeAuthorizationCommitted but before Broker receives/validates ResumeBoundaryRecorded. No native resume before acknowledgement validation; preserve the same DispatchId and exact cleanup/confirmed-exit rule where applicable.
7. After ResumeThreadApiEntered but before native API return. The call may or may not have unsuspended the child; same DispatchId remains OutcomeUnknown / BlockedUnresolved.
8. After native ResumeThread API return but before durable ResumeThreadApiReturned evidence is committed/read back. The child may have resumed, but return/result evidence is not durable; same DispatchId remains OutcomeUnknown / BlockedUnresolved.
9. After child exit but before terminal evidence commit. Exact process-object exit may be observed only through an already-held exact handle; workload outcome, terminal output and resource/device state remain unresolved until separately reconciled.

**HGC-loss/restart cases (10–16), kept separate from Broker-loss cases:**
10. HGC exits before Broker prepare/launch acceptance; Broker rejects new work without a live authenticated HGC.
11. HGC exits after successful prepare/ProcessStartedInJob but before authorization; Broker does not resume and may clean only its exact suspended child, awaiting confirmed exit.
12. HGC exits after ResumeAuthorizationCommitted but before Broker receives/validates ResumeBoundaryRecorded; Broker does not call ResumeThread and follows exact cleanup/confirmed-exit rules.
13. HGC exits after Broker validates the one-use acknowledgement but before native API entry; that already-authorized call may proceed exactly once, with actual API entry/return recorded separately.
14. HGC exits during ResumeThread before API return evidence is committed; missing entry/return proof remains OutcomeUnknown under the same DispatchId while Broker retains its existing supervision.
15. HGC exits after child resume while active; Broker continues supervision and retains append-only evidence; HGC loss alone is not cancellation.
16. HGC restarts while Broker remains alive; reattach only through authentication of that same live Broker, same ProcessExecutionId/MessageId and fresh exact observer-handle transfer. If Broker has exited and HGC no longer holds the exact observer handle, no record-only reopen is permitted.

No case authorizes blind retry, new DispatchId, policy restoration, resource reuse or new generation while unresolved.

Every path asserts the appropriate exact state, evidence, host blocker and no blind retry/policy restore/new generation while unresolved. The oracles distinguish HGC authorization commit, Broker API entry, API return and actual unsuspension.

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
10. For HTTP routes, GenerationDispatchCount is durably recorded at the actual HTTP generation-transport boundary, with HttpRequestBytesCommittedCount recorded separately at send boundary. For GT-08/GT-09, ProcessStartCount records native CreateProcessW entry after PolicyVerified; child remains suspended through Job Object assignment/membership/limit verification and durable ProcessStartedInJob flush/readback; only then is ResumeThread called. HTTP DispatchId is committed at actual HTTP transport entry. Process-workload DispatchId is committed by HGC at `ResumeAuthorizationCommitted` after verified prepared identity and before Broker native API entry; it records one-use authorization only. Broker's `ResumeThreadApiEntered`, `ResumeThreadApiReturned` and `ProcessResumedCount` separately prove native entry, native return and actual unsuspension.
11. Response/finish/validation or process exit/exit-code/output-digest evidence is captured and linked to the attempt.
12. Attempt/unit terminal status is recorded only after evidence is stored.
13. Restore begin, independent AC/DC outcomes, final verified/blocker state.
14. Lease closure/blocker handoff.

The actual HTTP generation transport and the actual OS process-creation API must each be instrumented independently. Logging an earlier “policy started” message, recording a wrapper intent, or observing no output file is not enough. For a failed HTTP admission, assert `GenerationDispatchCount == 0` at the HTTP generation transport. For GT-08/GT-09 process workloads, assert `ProcessStartCount == 0` at the internally registered ProcessFactory's actual OS process-creation boundary (native CreateProcessW(CREATE_SUSPENDED) only). A positive process fixture proves `PolicyVerified` precedes CreateProcessW(CREATE_SUSPENDED), Job Object assignment/membership and limit verification precede durable ProcessStartedInJob, and its durable readback precedes ResumeThread; exit identity, exit code and output digests link to the immutable workload/attempt.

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
- Busy, missing coordinator, wrong SID, manifest mismatch, journal failure, AC/DC mismatch, active scheme change, runtime identity mismatch and unresolved blocker yield GenerationDispatchCount == 0 at actual HTTP generation transport.
- GT-08/GT-09 pre-creation failures yield ProcessStartCount == 0 at CreateProcessW. Post-creation failures may show ProcessStartCount == 1 and ProcessCreatedCount == 1, but require zero ResumeThread calls/resumes plus exact-handle termination/confirmed exit or BlockedUnresolved, with no restore/new generation.
- Positive fixture proves policy verification and durable Job Object membership/limits precede ResumeThread.
- No route is accepted based on logging above the true transport/process boundary.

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
- P6B-T19 Open WebUI has two alternative, independently testable pass paths; a launcher/status-string/documentation-only check cannot pass:
  - **Supported integration path:** observe each actual Open WebUI completion at the real request/transport boundary; it must enter InteractiveRequest admission, reject with zero GenerationDispatchCount while a BenchmarkSession or unresolved recovery blocker exists, and ordinary Open WebUI generation must make no benchmark processor-policy writes.
  - **Unsupported direct-runtime path:** verify the supported product configuration effectively prevents Open WebUI LocalAI completion requests from reaching the direct runtime endpoint; independently attempt/observe the prohibited path and prove zero generation dispatch; verify external Open WebUI application availability is reported separately; and prove Open AI Assistant direct chat still reaches generation only through HGC.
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
- P6B-T30 GT-08 positive process launch: Qwen35Inference llama-bench options 8/15 and PolyStrata option 25 assert durable ProcessLaunchIntent → unnamed Job configuration/readback with KILL_ON_JOB_CLOSE and no breakaway → STARTUPINFOEX with PROC_THREAD_ATTRIBUTE_JOB_LIST plus PROC_THREAD_ATTRIBUTE_HANDLE_LIST → STARTF_USESTDHANDLES and exact inheritable child stdout/stderr plus adapter-required stdin allowlist → CreateProcessW(EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED, bInheritHandles=TRUE) → successful return → exact Job membership/limit readback → durable ProcessStartedInJob identity record → PreparedContainedWorkload/restricted HGC observer handoff → HGC ResumeAuthorizationCommitted/DispatchId → Broker validation of matching durable ResumeBoundaryRecorded → Broker ResumeThreadApiEntered/EntryCount → ResumeThreadApiReturned/ReturnCount with exact result → ProcessResumedCount only when previous suspend count is exactly 1 → exact process/descendant/exit/output evidence. Assert no Broker/Job/control/IPC/journal handle inheritance.
- P6B-T31 GT-08 exhaustive negatives: all pre-API failures assert ProcessStartCount==0, including identity, Broker authentication/availability, OwnerSid/SessionId/lease, ACL/enrollment/journal, policy, route/manifest, executable/arguments/working-directory/environment/runtime, OS-version/Job-hierarchy, Job-list/handle-list attribute setup, standard-handle allowlist, inheritance flags and security preflight. Exercise returned CreateProcessW failure, ambiguous/interrupted API result, membership/limit verification failure and ProcessStartedInJob/PreparedContainedWorkload journal failure. No ResumeThread or broad-inheritance/alternate-launch fallback is permitted. Missing/incomplete ProcessStartedInJob identity forbids HGC candidate scanning. Missing Broker API-entry/return evidence after authorization remains OutcomeUnknown/BlockedUnresolved under the same DispatchId.
- P6B-T32 GT-09 positive process launch: RustingStrata CLI options 6/16/21 use the same creation-time Job-list and explicit standard-handle allowlist flow, verify exact membership/limits after successful return, durably record complete ProcessStartedInJob identity, provide HGC only the restricted observer after identity/intent match, commit ResumeAuthorizationCommitted once, validate the matching Broker acknowledgement, then record Broker native ResumeThread API entry and return separately. ProcessResumedCount increments only for previous suspend count exactly 1. Bind process identity, exit code and outputs to the attempt.
- P6B-T33 GT-09 exhaustive negatives: all pre-API failures assert ProcessStartCount==0, including working-directory/environment, ACL/OwnerSid/integrity, owner/thread/lease, recovery, OS/Job compatibility, Job-list/handle-list and standard-handle allowlist failures. Separately inject returned API failure, interrupted/ambiguous CreateProcessW, membership/limit and durable-record failures; assert no resume/fallback, no broad handle inheritance, exact-handle cleanup only where a valid handle is still owned, otherwise CreationOutcomeUnknown/ChildStateUnknown, no HGC scan when ProcessStartedInJob is absent, and no restore/new generation/blind retry. HGC authorization without Broker API-entry/return proof remains OutcomeUnknown under the same DispatchId.
- P6B-T34 Process lifecycle and handle ownership: Broker alone constructs/invokes the production ProcessFactory and owns native process/primary-thread/Job control handles, descendant supervision and raw output capture. HGC owns admission/outcome/retry/lease and may receive only its restricted read-only process observer after a complete durable ProcessStartedInJob match. Child inheritance is limited by PROC_THREAD_ATTRIBUTE_HANDLE_LIST to stdout/stderr capture write handles and adapter-required stdin only; Broker read ends, Job, process/thread control, IPC and journal handles remain non-inheritable/excluded. Persistent interactive servers are not placed in the bounded CLI worker Job.
- P6B-T35 Broker ProcessFactory ownership and protocol: fixed authenticated BrokerProcessClient, no caller-supplied factory/delegate/endpoint, HGC ProcessExecutionId allocated before prepare, Broker immutable factory, typed PreparedContainedWorkload backed by complete durable ProcessStartedInJob, restricted HGC observer transfer, HGC ResumeAuthorizationCommitted/ResumeAuthorizationCommitCount and same DispatchId, matching acknowledgement before Broker ResumeThreadApiEntered/EntryCount and ResumeThreadApiReturned/ReturnCount. ProcessResumedCount requires previous suspend count exactly 1. Duplicate/mismatched/lost messages cannot cause a second process start or resume; HGC loss cases reconcile idempotently.
- P6B-T36 Broker/HGC loss injection at sixteen separate points: nine Broker-loss and seven HGC-loss/restart cases. The canonical list is in §4.5.3. It separately injects Broker loss after ResumeThreadApiEntered/before native return and after native return/before durable return evidence; HGC-loss-during-ResumeThread remains a distinct case. A ProcessStartedInJob record without an observer handle transferred over authenticated live Broker IPC cannot authorize PID reopening. All cases remain proposed/unexecuted and preserve same-DispatchId OutcomeUnknown/BlockedUnresolved and no-retry/no-restore/no-reuse rules.
- P6B-T37 repeated Busy preservation: unchanged RequestId and exact prompt bytes/payload hash traverse A1 Busy → explicit Retry/A2 Busy → explicit Retry/A3. All three attempts have distinct AdmissionAttemptIds, preserve composer/draft, show not sent, have no DispatchId and zero actual HTTP/process workload handoff. No automatic resend.
- P6B-T38 repeated explicit Retry identity: both user retries in A1 Busy → A2 Busy → A3 keep the same RequestId/payload/hash and allocate distinct AdmissionAttemptIds. Same-pair replay of A1/A2 returns original Busy and creates no new attempt or dispatch. For a process workload, DispatchId is committed only by HGC's durable ResumeAuthorizationCommitted after verified PreparedContainedWorkload; this is one-use authorization only and does not imply Broker API entry, API return or process resumption. HTTP DispatchId remains bound to actual admitted HTTP transport entry.
- P6B-T39 Same-attempt replay idempotency: replay the same RequestId + AdmissionAttemptId through transport retry/reconnect; return the original outcome and prove no new admission attempt, DispatchId, HTTP dispatch or process start.
- P6B-T40 Duplicate submission suppression: same RequestId and payload after admission/completion returns or reconciles the existing operation/result and proves no second generation/process start.
- P6B-T41 Changed-payload identity: changed prompt/payload cannot reuse the existing RequestId; require a new RequestId and preserve the original request/attempt history.
- P6B-T42 OutcomeUnknown reconciliation: simulate handoff may have started but response/result lost; retain the same DispatchId, present “may already have been sent / do not submit again”, remove ordinary Retry, reconcile without a second HTTP dispatch/process start.
- P6B-T43 authoritative no-handoff and actual process-workload boundary gate: independently instrument HTTP generation-transport entry/send, Broker CreateProcessW entry/return and Broker ResumeThread API entry/return. HTTP entry retains its own DispatchId/GenerationDispatchCount and HttpRequestBytesCommittedCount semantics. Broker ProcessStartCount records CreateProcessW entry; ProcessCreatedCount records successful return with valid handles/identity. For process workloads, HGC's durable ResumeAuthorizationCommitted and ResumeAuthorizationCommitCount commit one-use authorization and bind the single DispatchId; that is not proof of native API entry. Broker separately records ResumeThreadApiEntered/BrokerResumeThreadApiEntryCount and ResumeThreadApiReturned/BrokerResumeThreadApiReturnCount; ProcessResumedCount increments only when the previous suspend count is exactly 1. HGC process observation requires the exact restricted observer handle transferred during authenticated live Broker IPC; a persisted ProcessStartedInJob record alone never authorizes PID reopening after Broker exit. HTTP and OS process counters remain independent.
- P6B-T44 admission identity conflict: same RequestId with different payload hash, or same RequestId+AdmissionAttemptId with conflicting origin/payload, is rejected and cannot dispatch; changed intent requires a new RequestId.
- P6B-T45 Stage 1 precedence while HGC is occupied: independently inject permission denial, integrity/health/recovery blocker, unsupported/unavailable route, disabled action, unsatisfied setup prerequisite and automatic request that is only ManualOnly. Each yields its intrinsic Stage 1 outcome rather than Busy, makes zero HGC admissions and HTTP/process handoffs, creates no DispatchId, and leaves eligible non-generation read/view actions available.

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

**Historical PM06 test accounting (superseded by PM07 inventory in §5):** P6-A had 31 proposed test contracts (P6A-T01..T31); P6-B had 44 (P6B-T01..T44), 75 total. None had been executed. PM07 adds P6B-T45 and expands T30/T31/T32/T33/T36/T37/T38/T43. Current inventory is 31 P6-A + 45 P6-B = 76; none executed.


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

P6-A and P6-B architecture specifications are drafted. The current proposed suites enumerate 31 P6-A cases (P6A-T01..T31) and 45 P6-B cases (P6B-T01..T45), 76 total; none has been executed. They are not source implementation, test execution, target qualification, or PM-approved implementation orders. Both remain subject to exact-head QC review, PM final architecture acceptance and any later separate implementation order.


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

## 11. PM Decision 2026-12-28-05/06 — action eligibility, request lifecycle and Open WebUI UX

These are normative architecture contracts and proposed tests only; they do not claim implementation or test execution.

### 11.1 Tools visible label, Other stable identity

The visible R1 workspace label is Tools; the persisted/internal workspace identity remains Other. This is a display alias only, not a sixth workspace or a change to accepted Design v0.1.

### 11.2 Two-stage action eligibility before host Busy

Resolve each requested action in two stages.

**Stage 1 — intrinsic eligibility:** evaluate permission (unknown fails closed); integrity/health and durable recovery blockers; implementation and route support; explicit disabled policy; known satisfiable setup prerequisites; and exact requested manual-versus-automatic qualification/use eligibility. A manual request can remain permitted without semantic qualification; automatic routing requires the exact task/role/model/runtime/adapter/profile/context/output/evaluation envelope. Unsupported routes, setup failures, permission denials and unqualified automatic actions return their intrinsic result and do not proceed to Busy.

**Stage 2 — HGC admission:** only an otherwise executable generation request consults host occupancy. An active valid generation/benchmark lease returns Busy before dispatch. An unknown coordinator or durable recovery blocker is Blocked. An active benchmark must not mask an intrinsic setup/support/permission/qualification result. Busy applies only to generation; unrelated non-generation views/actions remain available subject to their own eligibility.

### 11.3 Replay, explicit retry and DispatchId

- Same RequestId + same AdmissionAttemptId is an idempotent replay of one attempt and returns/reconciles its original admission result without another attempt or dispatch.
- Explicit user Retry after a proven pre-dispatch rejection creates a new AdmissionAttemptId with the same RequestId and identical payload/hash.
- A changed prompt/payload is a new intent and receives a new RequestId.
- Busy records the admission attempt but has no DispatchId; actual HTTP GenerationDispatchCount and ProcessStartCount both remain zero.
- HTTP DispatchId is created at admitted actual HTTP transport entry. Process-workload DispatchId is committed by HGC at `ResumeAuthorizationCommitted` after verified prepared identity and before Broker API entry; this is one-use authorization, not proof of native call/resumption. Broker API entry, API return and actual unsuspension have separate evidence. A duplicate same RequestId/payload cannot create another handoff.
- A potentially-started handoff with lost result is OutcomeUnknown and reconciles against the same DispatchId; never blindly resend. A second DispatchId requires evidence that the previous attempt had no handoff and an explicit user retry, under a new AdmissionAttemptId and unchanged RequestId lineage.

### 11.4 User-facing Busy and OutcomeUnknown presentation

- **Busy:** say the prompt was not sent to a model because the host generation lane is occupied; preserve the exact prompt/payload/hash in its originating composer/draft; say explicit retry is available after lane release. Do not show internal mutex/lease/campaign identifiers, a hidden queue, empty assistant response or a normal automatic retry. Do not imply unrelated non-generation views are blocked.
- **OutcomeUnknown:** say the request may already have been sent and is being reconciled using the same DispatchId; tell the user not to submit it again while unresolved; do not show a normal Retry action capable of creating another dispatch.

### 11.5 Open WebUI application availability and Open AI Assistant fallback

Treat two facts independently: availability of the external Open WebUI application for its own uses, and support status of its direct-runtime LocalAI generation integration. The external application may remain installed/launchable even while that integration is unsupported/unverified. Do not mark the whole external app unavailable because the protected LocalAI route is not supported; do not show an Open WebUI tile/action implying protected LocalAI direct chat when it is not.

Clearly identify the direct-runtime LocalAI integration as unsupported/unverified until actual request-level HGC mediation is proven or the supported product configuration effectively prevents the unsupported direct path and QC verifies prevention. Present **Open AI Assistant** as the explicit supported alternative for first-class LocalAI single-model chat through common HGC InteractiveRequest admission. Startup wrapper/launch/health/port checks are not request-boundary proof.

### 11.6 Historical PM05/PM06 request-lifecycle contract baseline

P6B-T37..T44 originated as the PM05/PM06 request-lifecycle group for exact prompt/payload/hash preservation; stable RequestId; new AdmissionAttemptId on explicit retry; same-pair idempotent replay; duplicate suppression; changed-payload new RequestId; Busy absent DispatchId and zero actual dispatch/process counters; OutcomeUnknown same-DispatchId reconciliation with no ordinary Retry; and proof of no prior handoff plus explicit user retry before any second dispatch. PM Decision 07 expands T37/T38/T43 and adds T45; the current proposed inventory and exact oracles are in §§4.5.3, 4.12 and 5. No tests have been executed.
