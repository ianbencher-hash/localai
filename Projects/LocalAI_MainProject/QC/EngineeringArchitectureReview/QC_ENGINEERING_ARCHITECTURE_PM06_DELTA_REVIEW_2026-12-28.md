# QC Engineering Architecture PM06 Delta Review

**Review ID:** QC-ENG-ARCH-003  
**Order:** OM-ORD-008 / OM-TRACK-009  
**Date:** 2026-12-28  
**Reviewer:** Quality Control (independent source/document and proposed-test-contract review)  
**Controlling authority:** PM Decision 2026-12-28-06, blob a077a5326556dccee28199abb454f912d27cd1d5  
**Disposition:** PARTIAL — bounded clarification/test-contract corrections remain; not final architecture acceptance.

## 1. Executive result

QC independently fetched the five PR #18 files at the exact ordered head and verified every path blob against OM-ORD-008. The revision remains PR #18 head 036816e2ca1b0b208aacc3e13b7316ef8915d175 against main@3315fc1c6925b48257605dc89e6c93b48e67915c; open, draft, unmerged, exactly five Markdown files.

The PM06 document corrections are substantially present. The two-stage resolver, request identity rules, distinct Busy/OutcomeUnknown presentation, Open WebUI availability distinction, Open AI Assistant alternative, deterministic Mutex flow, protected owner-enrollment location, internal ProcessFactory ownership, expanded process-start negative classes, process-creation-gap recovery, T19 alternatives and 75-case test inventory are all represented in the pinned documents.

The remaining issues are bounded but material:

1. P6-B does not explicitly prohibit an unsuspended process-start API on the documented Windows PowerShell 5.1/.NET Framework 4.8 host. Its “where the approved API supports it” wording does not force a suspended launch before Job Object assignment. A .NET Framework 4.8 implementation must use an explicitly approved native/suspended creation path or fail closed; it cannot assume the later .NET ProcessStartInfo.StartSuspended property.
2. P6B-T36 names the owner-death/process-creation gap but does not enumerate the exact crash injection points or all terminal evidence required by §4.5.3. The test should separately exercise the relevant create/assign/persist/resume/active-child windows and assert durable exit and interrupted-attempt evidence.
3. The request lifecycle group covers all major PM05 concepts, but T43 does not define authoritative, durable proof that no actual handoff occurred; T37/T38 do not explicitly exercise repeated Busy/retry cycles to prove a fresh AdmissionAttemptId on every attempt.
4. No proposed test directly verifies that Stage 1 intrinsic ineligibility continues to win over Busy while the generation lane is occupied.
5. The owner-enrollment and Mutex contract is materially improved, but the exact principal/object/rights matrix is not enumerated in the architecture, and integrity-key custody remains an acknowledged provisioning decision. P6A tests cannot establish an exact ACL policy until that policy is fixed.
6. Engineering slate §16.8 still presents OM-ORD-006 execution as current; §17.7 still describes OM pin/dispatch as the next control point even though OM has completed it.

No proposed test was executed. No test harness, implementation, target process, ProgramData/Mutex object, power operation, runtime/model/API/inference, qualification, benchmark, queue/campaign or RAG operation was performed.

## 2. Exact review identity and evidence boundary

Repository: ianbencher-hash/localai  
PR: #18  
Branch: engineering-architecture-slate-2026-12-27  
Head: 036816e2ca1b0b208aacc3e13b7316ef8915d175  
Base: main@3315fc1c6925b48257605dc89e6c93b48e67915c  
PR state: open, draft, unmerged; five changed Markdown files.

| Document | Exact path blob |
|---|---|
| Capability crosswalk / roadmap | ec383434e455b9a65a837b6d211186fb3fd87d17 |
| Qualification route inventory | 5f417089d32af1464784c18a972791250aa5f732 |
| Host-generation / processor-policy ADR | 25f09190b0cc05ec1389066460a10c708003334d |
| P6-A / P6-B specifications | 7078887a044770e466bb3dcdb2c0f27bcdedb048 |
| Engineering rolling slate | 940e5e994aae54750a10c16483a97756de1af088 |

QC re-fetched each changed path at the pinned PR head; all five returned blob identities match. The accepted Design baseline was not among the changed paths and remains outside this review's change set.

Evidence maturity is limited to repository contents, static cross-document inspection, structural parsing and proposed-test-contract review. The design contracts are not implementation evidence, Windows API runtime validation, target evidence or qualification.

## 3. Per-area dispositions

| OM-ORD-008 area | Disposition | QC result |
|---|---|---|
| 1. Two-stage eligibility before Busy | PASS at contract level; test gap | Crosswalk, ADR, Route Inventory and P6 consistently resolve intrinsic action eligibility before host occupancy. Busy is restricted to otherwise-executable generation actions; non-generation availability is preserved. No direct proposed test covers the full precedence matrix. |
| 2. Request lifecycle | PARTIAL | RequestId, AdmissionAttemptId, idempotent replay, explicit retry, changed payload, Busy without DispatchId and OutcomeUnknown same-DispatchId rules are consistent. T43's no-handoff proof and repeated Busy/retry uniqueness need stronger test oracles. |
| 3. Open WebUI / AI Assistant | PASS at contract level; future gate open | Application availability is separated from direct-runtime LocalAI integration support. Open AI Assistant is the explicit HGC InteractiveRequest alternative. T19 now has two concrete alternative pass paths; neither has been executed. |
| 4. ARCH-04 owner enrollment / Mutex | PARTIAL | Protected enrollment path, DACL verification, exact constructor exception transition, limited-right OpenExisting, create/open race and fail-closed branches are now explicit. Exact principal/right matrix and integrity-key custody remain unresolved for implementation. |
| 5. ARCH-03 ProcessFactory / GT-08 and GT-09 | PARTIAL | HGC/P6-B owns the production factory; route callers submit typed data only; T35 covers attempted delegate/factory injection; T31/T33 enumerate negative classes. Suspended process creation is not mandatory enough for the documented .NET Framework host. |
| 6. Abrupt owner death with active child | PARTIAL | ProcessLaunchIntent, Job Object containment, process-creation identity, unique adoption and ChildStateUnknown blocking are well specified. T36 needs discrete crash points and complete terminal evidence assertions. |
| 7. P6 test inventory | PASS on accounting; PARTIAL on coverage | 31 unique P6-A IDs and 44 unique P6-B IDs are consecutive, with no duplicate, gap or phantom ID in the enumerated packages. The specific gaps above remain. All 75 are proposed and unexecuted. |
| 8. Prior correction integrity | PASS | 46/70 traceability, 159/159 direct-pair equality, 29/10/5/2 roadmap and 25-action Qwen map remain correct. |
| 9. Documentation coherence | PARTIAL | P6 §10 is before §11 and byte-for-byte unchanged from the prior pinned P6 blob. Test totals and §17.8 external identities are consistent. Engineering slate §16.8 and §17.7 contain stale live-handoff wording. |

## 4. PM06 interaction and request lifecycle

### 4.1 Eligibility before Busy — contract PASS

Crosswalk §2.5, ADR §§4.4/15.1, Route Inventory §11.2 and P6 §11.2 consistently define Stage 1 intrinsic eligibility before Stage 2 HGC admission. The order of permission; integrity/health and durable recovery; implementation/route support; disabled state; satisfiable setup; and exact manual-versus-automatic qualification/use eligibility is consistent.

The documents correctly say that Stage 1 denials/unavailability/setup/manual-only results stop resolution and cannot be replaced by Busy. Busy is transient and applies only to an otherwise-executable generation action. The non-generation exception is explicit.

**Test gap:** P6B-T37 verifies a Busy outcome for a request, but no enumerated test directly runs the resolver against an occupied lane while injecting the Stage 1 outcomes (permission denial, health/integrity blocker, unsupported/deferred route, Disabled, Setup required and Manual use only). Add a dedicated case or expand an existing one to prove each intrinsic outcome wins over Busy. Include a check that unrelated eligible non-generation views remain available.

### 4.2 Request lifecycle — contract PASS; proposed test coverage PARTIAL

Crosswalk §2.6, ADR §§15.2–15.3, Route Inventory §§11.3/11.5 and P6 §§11.3–11.6 agree on the core state model:

- RequestId identifies the user intent and exact payload hash.
- Same RequestId + AdmissionAttemptId replay reconciles the original attempt and cannot allocate another attempt or dispatch.
- Explicit retry after proven pre-dispatch rejection creates a new AdmissionAttemptId under the same RequestId and unchanged payload/hash.
- Changed payload requires a new RequestId.
- Busy records an attempt, has no DispatchId and has zero actual HTTP generation dispatches and process starts.
- DispatchId is created only at admitted actual handoff.
- OutcomeUnknown reconciles the same DispatchId, says the request may already have been sent, tells the user not to resubmit while unresolved and has no ordinary Retry action.

P6B-T37..T44 provide a useful, logically ordered coverage group:
- T37 prompt/hash retention, user-facing not-sent state, attempt recorded, no DispatchId and both zero counters.
- T38 explicit retry identity and new AdmissionAttemptId.
- T39 same-pair replay idempotency.
- T40 duplicate same RequestId/payload suppression.
- T41 changed-payload new RequestId.
- T42 same-DispatchId OutcomeUnknown reconciliation and no ordinary Retry.
- T43 safe second-dispatch gate.
- T44 conflicting RequestId/payload or same-pair identity rejection.

**Remaining test weaknesses:**

1. T43 says that evidence must prove the prior attempt had no handoff, but does not identify the authoritative evidence. Specify durable, actual-boundary proof for both HTTP generation and process creation. Absence of a wrapper log, missing output or missing dispatch record alone must not be treated as proof; an unresolved boundary result remains OutcomeUnknown.
2. T37 and T38 cover one Busy and one explicit retry, but do not explicitly require a multi-attempt sequence such as Busy → explicit Retry → Busy → explicit Retry. The test should prove each Busy and each explicit retry gets a distinct AdmissionAttemptId while RequestId and payload hash remain stable, and that no duplicate transport replay allocates another attempt.
3. The group should assert the DispatchId creation boundary and exact relationship between the attempt record, durable handoff evidence and both actual-boundary counters. This makes the “no second dispatch” decision independently auditable.

## 5. ARCH-05 Open WebUI / Open AI Assistant

Crosswalk §2.7, ADR §15.4, Route Inventory §11.4 and P6 §11.5 make the required distinction. Open WebUI's external application may remain available for its own purposes even when its direct-runtime LocalAI route is unsupported/unverified. The UI must not describe the whole external app as unavailable or imply that its LocalAI direct route is protected. Open AI Assistant is the explicit supported alternative for LocalAI single-model chat through common HGC InteractiveRequest admission.

P6B-T19 now has two alternative pass paths, not a launcher/status-string shortcut:

1. Supported integration: observe actual completion at the real request/transport boundary, confirm InteractiveRequest admission, reject before generation during BenchmarkSession or unresolved recovery, and prove ordinary chat causes no benchmark processor-policy writes.
2. Unsupported direct-runtime path: verify supported product configuration effectively prevents LocalAI completion requests from reaching the direct runtime endpoint; independently observe/attempt the prohibited path and prove zero generation dispatch; separately report external app availability; and prove Open AI Assistant direct chat reaches generation only through HGC.

**Disposition:** PASS for the contract and proposed test design. The actual boundary/prevention gate remains open until that test is later authorized, executed and independently verified. None of T19 has been executed in this review.

## 6. ARCH-04 owner enrollment and Mutex

### 6.1 Improvements confirmed

ADR §§5.2–5.2.3 and P6 §§3.4.1–3.4.2 now define a materially stronger flow:

- The owner-enrollment record is separate from the writable journal at canonical local ProgramData path %ProgramData%\LocalAI\CoordinationEnrollment\v1\owner-enrollment.json.
- Ordinary runtime is read-only to enrollment and cannot self-elect, create, rewrite or rotate the owner SID.
- Parent path, canonical location, reparse/redirection, file type, owner, DACL, inheritance, host identity, schema, coordinator name/version, principal set and integrity fields are checked before Mutex operations.
- Existing-object probing uses Synchronize | Modify | ReadPermissions. Access-denied and missing/incompatible-name branches are distinguished; unknown errors fail closed.
- The .NET Framework constructor's existing secured-mutex UnauthorizedAccessException explicitly transitions only to limited-rights OpenExisting and actual owner/DACL readback.
- createdNew=true requires actual new-object security readback. createdNew=false disposes the constructor handle and reopens the existing object with limited rights.
- Hostile owner/DACL, denied inspection, name collision, tamper and uncertain branches prohibit acquisition, final baseline read, policy writes and generation. No FullControl retry or automatic ACL repair is permitted.
- Owner-thread identity is retained and asserted before ReleaseMutex; abandoned ownership does not mean clean/free.

The API branching is consistent with the documented Framework behavior: when a named Mutex already exists, the constructor's supplied MutexSecurity is ignored; if the existing secured object does not grant FullControl, the constructor throws UnauthorizedAccessException. OpenExisting supports the limited-rights path and distinguishes access denial from a missing/incompatible named object. Microsoft references are listed in §10.

### 6.2 Remaining specification precision

The protected source and location are now explicit, but the document repeatedly refers to an “exact approved principal/right policy” without enumerating the actual principal × object × rights matrix. The enrollment file is said to carry the exact policy, but the normative architecture does not list the complete allow-right set for:
- the Global Mutex;
- the enrollment directory and record;
- the journal directory and journal/temp files;
- SYSTEM and each approved service/provisioning principal;
- inheritance, owner-change, DACL-change, delete-child and write/delete rights.

QC is not supplying the values. Engineering/PM must make the expected matrix explicit before implementation so T25/T26/T29/T31 can assert an exact descriptor rather than a policy that exists only as an unspecified record.

The ADR and P6 explicitly leave integrity-key custody/rotation as a provisioning implementation decision. This is appropriately identified as unresolved, but it must be decided and reviewed before implementation acceptance. The ACL is described as the primary write-prevention boundary; a digest alone must not be treated as authentication where the same writer can replace content and recompute it.

### 6.3 P6-A test alignment

P6A-T25 covers pre-enrollment and new-object ACL readback. T26 covers the missing-name probe, exact constructor UnauthorizedAccessException, limited-rights OpenExisting, createdNew=true/false, denied limited-rights open, owner/DACL readback, collision/uncertain failures and zero use on unsafe branches. T27/T28 cover compatible and hostile existing objects. T29 covers separate ProgramData trust roots, parent inheritance and reparse checks. T30 covers thread identity and abandoned-owner handling. T31 adds enrollment tamper/unauthorized-write negatives.

These IDs and descriptions align with PM06. Remaining limitation: the expected principal/right matrix and integrity-key mechanism must be fixed before test implementation can have a deterministic expected result.

## 7. ARCH-03 ProcessFactory and GT-08/GT-09

### 7.1 Boundary ownership and negative classes — PASS

P6 §4.5.1 defines typed DispatchBenchmarkProcess admission, full campaign/qualification/workload identity, frozen plan/policy evidence and separate actual boundaries:
- GenerationDispatchCount at the actual HTTP completion transport;
- ProcessStartCount at the actual OS process-creation boundary.

P6 §4.5.2 makes production ProcessFactory a single internal HGC/P6-B dependency. Route interfaces accept typed workload data and do not accept delegates, callback/factory objects, ProcessStartInfo or arbitrary start actions. Only a controlled internal test seam can substitute a spy/fake. P6B-T35 directly addresses unregistered/caller-supplied factory or delegate attempts.

P6B-T31 and T33 enumerate the §4.5.1 negative classes, including origin/identity, owner/thread/lease, recovery-blocked state, enrollment/mutex/journal, policy and plan hash, route/workload, executable, arguments, working directory, environment, model/profile/runtime and cancellation/preflight failures. Both require ProcessStartCount == 0 at the actual factory/OS process-start boundary. The GT-08/GT-09 positive tests retain policy-before-start ordering and workload/attempt identity.

### 7.2 Mandatory suspended-start API clarification — PARTIAL

P6 §4.5.3 requires the child to be created suspended, assigned to a dedicated non-breakaway Job Object, durably recorded as ProcessStartedInJob, and only then resumed. That ordering is necessary to prevent the child from running outside the containment/policy lifecycle.

The same section currently qualifies suspended creation with “where the approved process-creation API supports it”, while §4.5.1 permits Process.Start or an approved native CreateProcess path as the measured boundary. This leaves an unsafe interpretation open: an unsuspended Process.Start could create a runnable child before AssignProcessToJobObject.

The documented host/runtime target is Windows PowerShell 5.1 / .NET Framework 4.8. The newer ProcessStartInfo.StartSuspended property is documented for .NET 11, not .NET Framework 4.8. Windows provides CREATE_SUSPENDED for native process creation; the primary thread does not run until ResumeThread.

**Required clarification:** select and explicitly approve a process-creation API that guarantees suspended creation on the actual target, such as native CreateProcessW with CREATE_SUSPENDED, or an equivalent supported mechanism that establishes job membership before execution. Prohibit an unsuspended Process.Start fallback. If the selected API cannot guarantee suspend → job assignment/verification → durable ProcessStartedInJob → resume, fail before process creation. Extend the positive and negative process tests to prove this exact ordering and the fail-closed unsupported-API branch.

## 8. Abrupt coordinator-owner death with active child

P6 §4.5.3 now covers the core recovery threat coherently:

- ProcessLaunchIntent is durably flushed before creation.
- The factory creates a dedicated non-breakaway Job Object with kill-on-last-handle-close semantics.
- The child is intended to be created suspended, assigned before workload execution, and durably identified before resume.
- Owner death leaves an unresolved durable host-wide blocker; AbandonedMutexException does not clear the child state.
- A child with durable ProcessStartedInJob is identified with PID plus creation identity, executable path/hash, owner SID/session, parent PID plus parent creation identity, argument hash, workload identity and Job Object membership.
- The process-creation gap is addressed by enumerating candidates in the launch-intent window and correlating parent/child creation identity, owner/session, executable, arguments, working directory/environment and unique workload/process marker. Only one exact match can be adopted; zero, multiple or incomplete matches remain ChildStateUnknown/BlockedUnresolved.
- Recovery never terminates by process name or PID alone. It does not restore power or admit new generation until the exact child is confirmed exited and the attempt is reconciled.

**T36 coverage weakness:** P6B-T36 says it injects owner termination “after launch intent and during/after process creation, including the gap”. It does not enumerate individual fault points or explicitly assert all of the terminal evidence required by §4.5.3. Expand the test contract to inject owner death at each relevant boundary: after durable launch intent; after CreateProcess returns but before Job assignment; after assignment but before ProcessStartedInJob is durable; after the record but before resume; and after resume while the child is active. Assert the child is either confirmed absent/exited or uniquely adopted and safely stopped; assert exact process creation identity; assert exit code/status and termination reason; assert stdout/stderr/output evidence references and digests; and assert an append-only InterruptedOwnerDeath outcome linked to AttemptId/ProcessExecutionId. Keep policy restoration and new generation blocked until every required item is reconciled.

The contract's “recovery checks the dedicated job object” wording should also be precise about the post-owner-death evidence source. Where kill-on-last-handle-close has already closed the job's final handle and terminated members, recovery should rely on durable process identity plus an independent process-absence/exit observation rather than assume the old handle remains available. Where a child was created in the pre-assignment gap, job membership is not proof and must not be assumed.

## 9. Test inventory and regression checks

### 9.1 Enumerated IDs

QC independently parsed the actual enumerated package lists:

| Package | Unique IDs | Range | Gaps | Duplicates |
|---|---:|---|---:|---:|
| P6-A | 31 | P6A-T01..T31 | 0 | 0 |
| P6-B | 44 | P6B-T01..T44 | 0 | 0 |
| **Total** | **75** | | **0** | **0** |

The numbers in P6 §9/§12 and Engineering slate §17.6/§17.8 are consistent: 75 proposed contracts, none executed. T19, T25/T26/T29/T31, T31/T33/T34/T35/T36 and T37..T44 exist and cross-reference the expected architecture areas.

This accounting pass does not mean every test oracle is complete. The resolver precedence test, T36 crash/evidence detail and T43 authoritative no-handoff proof remain the gaps described above.

### 9.2 ARCH-01 / ARCH-02 / ARCH-06 regression

QC independently parsed the pinned crosswalk and route inventory:

- 46 unique capability rows.
- 70 unique requirement rows: 65 directly mapped product requirements, four overlay rows (GOV-001, GOV-003, GOV-004 and NFR-005), and GOV-002 as a governance-only gate.
- 159 forward direct capability/requirement pairs and 159 reverse pairs; exact set equality; zero forward-only and reverse-only pairs; zero unmapped direct product requirements.
- Roadmap: 29 First release, 10 Later release, 5 Deferred, 2 Future possibility.
- CAP-RPG-01 through CAP-RPG-04 remain Later release and outside R1.
- Route Inventory §10.5 contains 25 distinct Qwen35Inference action options, 1 through 25, with no gap or duplicate.

These are document-level structural regressions only, not verification of runtime route behavior.

### 9.3 P6 §10 preservation and section order

The complete P6 §10 Generation-transport call-site integration baseline remains before §11. QC compared the §10 block in the current P6 blob with the previous pinned P6 blob 0bf1e9e27ba4996f3200d3dd12e0ab618c686030: the full block is byte-for-byte identical. It was moved neither, renumbered nor substantively changed in the PM06 revision; its position remains before §11.

## 10. Documentation coherence

### 10.1 Confirmed

- Engineering slate §17.8 lists the four other final document blob SHAs correctly and explicitly excludes the slate's self-blob identity.
- §17.6 and §17.8 both use 31/44/75 and zero test executions.
- P6's enumerated test package and cross-reference counts are consistent.
- PR #18 remains five Markdown files only; accepted Design baseline was not modified.

### 10.2 Stale handoff state — PARTIAL

Engineering slate §16.8 still states “The current status is Engineering is executing OM-ORD-006's documentation-only correction” and says OM must pin the new head and dispatch QC/Design next. That was true before Engineering submitted the PM06 correction, but is stale at this reviewed revision: Engineering submission is complete; OM pinned the new head; OM-ORD-007 and OM-ORD-008 are dispatched.

Engineering slate §17.7 accurately records the Engineering submission handoff, but its final sentence still says the next control point “is OM's re-fetch/pin” and separate QC/Design dispatch. Those OM actions have now happened. Mark this sentence explicitly as an as-of-submission handoff snapshot or update the live state to Design/QC review reports outstanding and PM final architecture acceptance pending. Do not alter the rest of the historical handoff evidence.

No other stale PM06 test totals or self-blob handling defects were found in the five pinned files. The route inventory's stated source-scan limitation remains an honest limitation, not a stale status.

## 11. Required bounded corrections / PM disposition

QC recommends the following narrow dispositions:

1. Engineering clarifies the only approved suspended process-creation path for the documented host, explicitly prohibits unsuspended fallback, and adds a negative unsupported-API oracle.
2. Engineering expands P6B-T36 with discrete owner-death fault points and full durable child-exit/interrupted-attempt evidence assertions.
3. Engineering strengthens T43 with authoritative actual-boundary no-handoff proof, and T37/T38 with repeated Busy/retry cycles proving unique AdmissionAttemptId per attempt.
4. Engineering adds or expands a proposed test for Stage 1 eligibility precedence while HGC is occupied.
5. Engineering/PM enumerate the exact protected principal/object/rights matrix and finalize integrity-key custody before implementation acceptance.
6. Engineering marks slate §§16.8/17.7 as historical handoff snapshots or updates their live status without erasing the prior cycle record.

PM retains final architecture acceptance and may decide whether the bounded items require another documentation revision or can be resolved in a later implementation acceptance gate. This QC report is not source approval, implementation authorization, test execution, target qualification or release authorization.

## 12. Source references

Pinned Engineering sources:
- Crosswalk: ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md, §§2.5–2.7, 5–6, 10.4–10.5.
- Route Inventory: ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md, §§10.4–10.5, 11.2–11.5.
- ADR: ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md, §§4.4, 5.2–5.2.3, 15.1–15.4.
- P6: ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md, §§3.4.1–3.4.2, 3.9, 4.5.1–4.5.3, 4.12, 4.9, 11.
- Engineering slate: ENGINEERING_ROLLING_SLATE.md, §§16.8, 17.6–17.8.

Official API references:
- .NET Framework 4.8 Mutex constructor: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.-ctor?view=netframework-4.8
- .NET Framework Mutex.OpenExisting: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.openexisting?view=netframework-4.8.1
- ProcessStartInfo.StartSuspended (.NET 11): https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.processstartinfo.startsuspended
- Windows process creation flags / CREATE_SUSPENDED: https://learn.microsoft.com/en-us/windows/win32/procthread/process-creation-flags
- AssignProcessToJobObject: https://learn.microsoft.com/en-us/windows/win32/api/jobapi2/nf-jobapi2-assignprocesstojobobject

**Final evidence boundary:** static source review and proposed-test accounting only. No P6-A/P6-B test was run. PR #18 remains open, draft and unmerged. PM final architecture acceptance remains pending.
