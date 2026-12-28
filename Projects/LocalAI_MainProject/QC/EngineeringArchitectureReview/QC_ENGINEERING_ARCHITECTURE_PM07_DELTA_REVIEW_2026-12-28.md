# QC Engineering Architecture PM07 Delta Review

**Review ID:** QC-ENG-ARCH-004  
**Order:** OM-ORD-010  
**Tracking:** OM-TRACK-011 (QC tracking reference)  
**Date:** 2026-12-28  
**Reviewer:** Quality Control — independent static/document and proposed-test-contract review  
**Controlling authority:** PM Decision 2026-12-28-07, blob `6bb0c01fa3049840eaddd085b118f626125248fc`  
**Overall disposition:** **PARTIAL** — process/request/test corrections pass at contract level; the Mutex rights matrix and enrollment key-custody model still need bounded correction/clarification before implementation acceptance.

## 1. Executive result

QC independently fetched and reviewed the five PR #18 files at the exact OM-ORD-010 pins. The current PR is open, draft and unmerged at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, against `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. All five changed paths and blob identities match OM-ORD-010. The source delta is one commit ahead of the preceding QC-reviewed head `036816e2ca1b0b208aacc3e13b7316ef8915d175`, zero behind, and limited to the same five Markdown files.

The PM07 process-launch sequence, repeated Busy/retry identity tests, T43 actual-boundary no-handoff model, T45 eligibility-precedence test and 31/45/76 test accounting are present and internally consistent at the architecture/test-contract level. T36 contains all six named crash windows and the requested terminal evidence fields, but its recovery oracle is incomplete after coordinator death because the sole Job Object handle's KILL_ON_JOB_CLOSE behavior can destroy the Job Object before the next coordinator can inspect it. P6 §10 remains before §11 and is byte-for-byte identical to the prior pinned P6 §10 block. The unaffected capability/requirement and roadmap regressions remain correct.

Two material security-design issues remain:

1. The ProgramData rights matrix requires the LocalAI root and Coordination/v1 parent directories to be owned by SYSTEM, while the selected `NT SERVICE\\LocalAIEnrollmentProvisioner` principal is explicitly not SYSTEM and is granted only directory add/read rights there. It is not granted `WRITE_OWNER` or assigned `SeRestorePrivilege`. Newly created objects normally take their owner from the creator's token; setting another owner requires the relevant token privilege/authority. The matrix therefore does not currently describe a realizable provisioning path for its specified owner.
2. The signed enrollment record contains an enrollment revision/sequence, but no independent trusted high-water mark or rollback-resistant revocation state is specified. A prior, still-valid signature remains cryptographically valid if an old signed record is replayed. Signature authenticity alone does not establish that the record is the newest authorized revision. The CNG private-key object's own owner/DACL/access contract and provider-specific negative tests are also not sufficiently explicit to substantiate the “signing-only” claim.

No test was executed. No test harness, implementation, target process, ProgramData/Mutex/ACL/key provisioning, power operation, runtime/model/API/inference, qualification, benchmark, queue/campaign, RAG or `E:\\RAG` operation was performed.

## 2. Exact review identity and method

Repository: `ianbencher-hash/localai`  
PR: #18  
Branch: `engineering-architecture-slate-2026-12-27`  
Head: `e77ed09c41971d3208715ead26d22c0dda7e1eba`  
Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`  
PR state: open, draft, unmerged; exactly five changed Markdown files.

| Document | Exact path blob |
|---|---|
| Host-generation / processor-policy ADR | fb7b4d364c95ef2b05f69fb5091c74deee50bb7e |
| Capability crosswalk / roadmap | fa3f45d381713adf980d66b54cd410c170032265 |
| P6-A / P6-B specifications | 1a892fc8ea41f0ad7a8c3ca6035473a506fa978a |
| Qualification route inventory | ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9 |
| Engineering rolling slate | d7ada571d90752b7e67d478bbc4e3b6a6be0f320 |

QC fetched the PR metadata, changed-file list and each changed path at the exact submitted head. All five returned blob identities match. The comparison from the prior QC-reviewed head reports one commit ahead, zero behind, with 235 additions and 58 deletions across the same five existing files.

Review method: static reading of all five pinned documents; targeted comparison with PM Decision 07 and the prior reviewed P6 section; exact test-ID parsing from the enumerated P6-A/P6-B test-package sections; structural parsing of the capability/requirement and roadmap tables; and a static check of the Qwen35Inference action map. No test harness or target was created or invoked.

Evidence maturity is limited to repository contents and proposed contracts. The document-level passes are not implementation, OS/runtime validation, target evidence or qualification.

## 3. Per-area dispositions

| OM-ORD-010 area | Disposition | QC finding |
|---|---|---|
| 1. Suspended process creation and failure ordering | **PASS** at contract level | Native CreateProcessW(CREATE_SUSPENDED), Job Object assignment/verification, durable ProcessStartedInJob readback, ResumeThread ordering, no unsuspended fallback and fail-closed behavior are explicit. T30–T33 align. Not target-validated. |
| 2. P6B-T36 owner-death recovery | **PARTIAL** | Six crash windows and terminal evidence fields are present, but the job-handle lifetime after owner death is not reconciled: KILL_ON_JOB_CLOSE closes/destroys the Job Object when the final handle closes, while no surviving recovery handle or alternative durable exit-proof path is specified. |
| 3. P6B-T37/T38 repeated Busy/retry identities | **PASS** at contract/test-design level | A1 Busy → explicit Retry/A2 Busy → explicit Retry/A3 preserves RequestId/payload/hash and allocates unique attempt IDs; replay remains idempotent. |
| 4. P6B-T43 actual-boundary no-handoff oracle | **PASS** at contract/test-design level | HTTP and process boundaries, DispatchId allocation, counters, committed bytes, NotSent, NoHandoffProven and OutcomeUnknown branches are distinguished. Not executed against an actual transport. |
| 5. P6B-T45 Stage 1 precedence | **PASS** at contract/test-design level | All requested intrinsic eligibility outcomes are tested while HGC is occupied; each returns its intrinsic outcome with zero admission/handoff and preserves eligible non-generation views. |
| 6. Mutex / enrollment security matrix | **PARTIAL** | The matrix is explicit and mostly least-privilege, but the SYSTEM directory-owner requirement conflicts with the selected non-SYSTEM provisioner identity and its granted rights. |
| 7. Integrity/key custody | **PARTIAL** | Signed-record architecture, signing principal, public-key trust anchor, rotation, backup/loss response and threat boundary are substantially described. Anti-rollback/revocation state and the CNG key-object ACL/operational proof remain incomplete. |
| 8. Inventory, document coherence and unaffected regressions | **PASS** on accounting and requested regressions | 31 + 45 = 76 consecutive unique proposed IDs; P6 section order preserved; crosswalk, roadmap and Qwen regressions pass. Open WebUI remains a future hard gate and is not runtime-demonstrated. |

## 4. Suspended process creation and failure ordering — PASS

ADR §5.2.4 and P6 §§4.5.2–4.5.3 define the mandatory R1 sequence for the declared Windows PowerShell 5.1 / .NET Framework 4.8 target:

1. Freeze the workload/process identity and durably flush ProcessLaunchIntent.
2. Create the dedicated non-breakaway Job Object and configure/read back KILL_ON_JOB_CLOSE with no breakaway flags.
3. Call native CreateProcessW with CREATE_SUSPENDED; retain the exact process and primary-thread handles, PID and process creation FILETIME.
4. Assign the still-suspended child to the Job Object.
5. Verify exact process membership and required job limits while the primary thread remains suspended.
6. Flush/read back ProcessStartedInJob with the process/workload/attempt, creation identity, job membership and limit evidence.
7. Only after successful durable readback enter the ResumeThread boundary, allocate DispatchId, invoke ResumeThread and accept a prior suspend count of exactly 1 as the valid transition to runnable.

System.Diagnostics.Process.Start and all unsuspended fallbacks are prohibited. If the native API is unavailable, process creation fails, assignment/verification fails or the durable record cannot be written/read back, the child is not resumed. Exact retained handles/creation identity must be used for termination and exit verification; otherwise ChildStateUnknown/BlockedUnresolved remains and processor restoration/new generation stay blocked.

P6B-T30/T32 specify the positive ordering. P6B-T31/T33 test pre-creation negative classes and the post-create failure cases, with zero ResumeThread calls/resumes and exact-child termination or durable blocked state. The actual Windows behavior is not verified by these proposed contracts.

The described API sequence is consistent with Microsoft's documented CREATE_SUSPENDED behavior, AssignProcessToJobObject requirements, KILL_ON_JOB_CLOSE semantics and ResumeThread return values. References are in §11.

## 5. T36 owner-death recovery — PARTIAL

P6 §4.5.3 and P6B-T36 enumerate all six PM07 fault windows:

1. After durable ProcessLaunchIntent, before CreateProcessW.
2. Immediately after successful suspended creation, before durable child identity.
3. After Job Object assignment, before membership/ProcessStartedInJob evidence is durable.
4. After durable ProcessStartedInJob, before ResumeThread.
5. Immediately after ResumeThread while the child is active.
6. After child exit, before terminal attempt evidence is durably committed.

The recovery contract keeps the process/attempt as a host-wide blocker after mutex abandonment. It requires exact candidate correlation using launch intent, parent and child creation identity, owner/session, executable/arguments, working-directory/environment and workload markers; only a unique complete match is adoptable. Ambiguous or incomplete matches remain ChildStateUnknown/BlockedUnresolved. Name-only or PID-only termination is prohibited.

The terminal InterruptedOwnerDeath record binds campaign/qualification/unit/workload/attempt and ProcessExecutionId, child creation identity, containment, exit state/code/reason or explicit unavailable values, stdout/stderr/output references and digests or explicit unavailable state, journal durability/readback, counters/DispatchId and processor-policy restoration status. No restore or new generation proceeds while child/attempt evidence remains unresolved.

QC considers the test contract aligned with PM07. It does not establish that Job Object behavior or recovery works on the target. In particular, the owner-death gap before ProcessStartedInJob must remain conservative: if the exact child cannot be correlated and confirmed exited, keep the host blocked rather than infer containment from a planned Job Object.


### 5.1 Unresolved Job Object lifetime at owner death

P6 §4.5.3 states that the ProcessFactory retains the non-inheritable Job Object handle as the sole production owner handle and does not pass it to the child. It also requires `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`. After abrupt coordinator-process termination, Windows closes that process's handles. Microsoft documents that when the last Job Object handle is closed with KILL_ON_JOB_CLOSE set, Windows terminates the associated processes and then destroys the Job Object. Microsoft also documents that only named Job Objects can be reopened by name; destruction on last-handle close means a named object does not remain available for the next coordinator to reopen.

The recovery text nevertheless instructs the next coordinator to “verify the exact job/child state” in the post-assignment/pre-`ProcessStartedInJob` gap and later reconcile Job Object identity/membership. The document does not specify any surviving broker/supervisor handle, named-job reopening path, retained process handle outside the dead coordinator, or alternate durable source that proves exact child exit after the last Job Object handle closes.

This matters particularly at T36 crash point 3: the child has been assigned to the Job Object, but membership/ProcessStartedInJob evidence is not durable. The owner process then dies. KILL_ON_JOB_CLOSE should terminate the associated child and destroy the Job Object, but the next coordinator has no documented handle by which to query membership or wait on that child. The design must not treat the documented kill-on-close action as a durable observation of exact child exit, and must not infer success merely from missing process-name/PID/output evidence.

**Required correction:** specify and test one complete recovery strategy. Options include:
- a separate trusted recovery steward that deliberately holds a non-inheritable Job Object handle and exact child process handle across coordinator-owner death, with explicit access, ownership, lifetime and cleanup rules; or
- accept that the sole-handle KILL_ON_JOB_CLOSE destroys the job, and define how the next coordinator independently rediscovers the exact child, reopens and verifies its process creation identity, and confirms its exit state/exit code without relying on the destroyed Job Object. The process-creation-gap case must be included, where PID/creation identity may not yet have been durably recorded.

A supervisor-held handle changes the “last handle closes on owner death” semantics, so its effect on KILL_ON_JOB_CLOSE and on child survival must be explicit. A named Job Object alone is not sufficient if the last handle closes and the object is destroyed. Add discrete negative outcomes where the recovery steward is unavailable, a child handle cannot be reopened, the job is already destroyed, or exact child exit cannot be confirmed: each must remain ChildStateUnknown/BlockedUnresolved with no policy restore and no new generation.

QC therefore accepts the six-window inventory and evidence-field list, but not the end-to-end recovery oracle as complete. P6B-T36 is **PARTIAL** until this lifetime/recovery handoff is made implementable and testable. Microsoft documents that KILL_ON_JOB_CLOSE terminates associated processes and destroys the Job Object on last-handle close, and that only named Job Objects can be reopened by name; see §14.


## 6. Request lifecycle — PASS at proposed-test level

P6B-T37/T38 now exercise the repeated sequence:

`A1 Busy → explicit Retry / A2 Busy → explicit Retry / A3`

The RequestId and exact payload/hash remain stable. Each of the three admission attempts has a distinct AdmissionAttemptId. Same RequestId + AdmissionAttemptId replay returns the original attempt outcome and cannot create another attempt or dispatch. Busy remains no-DispatchId and zero handoff.

P6B-T38 also explicitly states that same-pair replay of A1/A2 cannot create a new attempt or dispatch. This closes the repeated-retry uniqueness gap identified in QC-ENG-ARCH-003.

## 7. T43 actual-boundary no-handoff oracle — PASS at proposed-test level

P6B-T43 now separates HTTP and native process boundaries.

**HTTP generation transport**
- HttpGenerationDispatchCallEntered is the actual transport-entry event that allocates DispatchId and increments GenerationDispatchCount.
- HttpRequestBytesCommittedCount records bytes committed at the send boundary.
- A read-back-verified authoritative NotSent result together with zero committed bytes establishes NoHandoffProven.
- Missing/ambiguous boundary entry/result, uncertain bytes or lost outcome remains OutcomeUnknown under the same DispatchId.

**Process workloads**
- ProcessStartCount records CreateProcessW call entry; ProcessCreatedCount records successful suspended creation. Neither is itself an inference workload handoff.
- After durable ProcessStartedInJob, ResumeThreadCallEntered at the native ResumeThread boundary allocates DispatchId and increments ResumeThreadCallCount.
- ProcessResumedCount increments only when ResumeThread returns the previous suspend count exactly equal to 1.
- A child never admitted to the ResumeThread boundary has no DispatchId; exact-child termination and confirmed exit can establish no process-workload handoff.
- A return greater than 1 leaves the thread suspended; it is a lifecycle fault and requires exact-child termination/confirmed exit for NoHandoffProven. Return 0, 0xFFFFFFFF, missing result or uncertain child state remains OutcomeUnknown/BlockedUnresolved.
- A crash after durable boundary-entry evidence without a durable result retains the same DispatchId and does not permit resend.

This is materially stronger than the former wrapper/log-only contract. QC accepts the proposed oracle design; the real transport and OS boundaries still require future authorized implementation and independent runtime testing.

## 8. P6B-T45 Stage 1 precedence — PASS at proposed-test level

P6B-T45 holds HGC occupied while independently injecting permission denial, integrity/health/recovery blocker, unsupported/unavailable route, disabled action, unsatisfied setup prerequisite and an automatic request that is only ManualOnly. Each must return its intrinsic Stage 1 outcome rather than Busy; make zero HGC admissions and HTTP/process handoffs; create no DispatchId; and leave eligible non-generation read/view actions available.

This is the missing direct resolver-precedence test identified in QC-ENG-ARCH-003. It does not change the accepted product UX contract.

## 9. Mutex / owner-enrollment principal × object × rights matrix — PARTIAL

### 9.1 What is now explicit

ADR §5.2.2.1 and P6 §3.8.1 carry the same six-row matrix, covering:
- the fixed versioned Global Mutex;
- %ProgramData%\LocalAI and Coordination/v1 parent directories;
- the separate CoordinationEnrollment/v1 directory;
- owner-enrollment.json and its replacement file;
- the transaction-journal directory;
- journal/temp/replacement files.

The matrix identifies OwnerSid, SYSTEM, ProvisioningPrincipalSid and other/all remaining principals; gives required owners and explicit rights; separates enrollment from journal write rights; prohibits broad user/group ACEs; defines protected inheritance boundaries; and uses OWNER RIGHTS (S-1-3-4) on runtime-created journal files to constrain implicit owner rights. The runtime owner has read-only access to the enrollment trust root. The mutex rights correspond to the limited Synchronize/Modify/ReadPermissions open/acquire/release/readback path.

### 9.2 Blocking matrix inconsistency: SYSTEM owner vs non-SYSTEM creator

The matrix requires SYSTEM to own both:
- %ProgramData%\LocalAI root; and
- Coordination/v1 parent directories.

However, the designated ProvisioningPrincipalSid is `NT SERVICE\\LocalAIEnrollmentProvisioner`, explicitly described as a dedicated virtual service account, not LocalSystem. On those parent directories it is granted FILE_ADD_FILE / FILE_ADD_SUBDIRECTORY and limited read rights, but no WRITE_OWNER. The specification also does not grant or state that this principal holds SeRestorePrivilege.

Windows documents that a new object's default owner is drawn from the creator's token. Setting another valid owner SID requires the relevant ownership authority; SetNamedSecurityInfo documents the SeRestorePrivilege / WRITE_OWNER / SeTakeOwnership requirements. The SYSTEM SID is not the selected virtual-service identity. Therefore, as written, the provisioner can create a directory but the matrix does not provide a valid way for it to make that new directory SYSTEM-owned. The policy's required owner and the provisioner's stated token/rights do not line up.

This is not merely a missing test assertion: the provisioning procedure itself is incomplete. Engineering/PM must choose an implementable design, for example a narrowly defined SYSTEM-context creation step for those parent objects, or a revised owner policy with an equally strong protected boundary. Granting SeRestorePrivilege to the service would be a major privilege expansion and must not be assumed silently.

### 9.3 Remaining rights-matrix precision

The matrix does not include the persisted CNG private-key object as a row. The key-custody text says only ProvisioningPrincipalSid may perform private-key signing and denies ordinary key-use access to SYSTEM/OwnerSid, but the required key owner, exact security descriptor, provider-support check, DACL readback and negative access behavior are not enumerated in the matrix. Add the key container/object to the trust-material inventory and specify the actual provider-enforced security contract before implementation.

**Disposition:** PARTIAL. The matrix is much improved, but the SYSTEM-owner creation contradiction must be resolved.

## 10. Integrity and key-custody proposal — PARTIAL

### 10.1 Strengths

ADR §5.2.2.2 and P6 §3.8.2 select a signed canonical owner-enrollment record rather than ACL-only or a co-located self-hash:
- RSA-3072 / SHA-256 / RSASSA-PKCS1-v1_5;
- a non-exportable machine CNG key in the Microsoft Software Key Storage Provider;
- a dedicated ProvisioningPrincipalSid signer and runtime-only public verification;
- public-key fingerprint pinned through Authenticode-signed LocalAI release/package trust metadata;
- signature coverage of schema, host, owner/principal SIDs, complete policy revision, enrollment revision/sequence, rotation metadata and key identifier;
- explicit rotation, backup/no-private-key-export, key loss and compromise response;
- explicit exclusion of SYSTEM, privileged administrator, provisioning-service/key compromise, kernel/boot and physical/offline compromise from the threat model.

This is a sensible direction for a local machine trust anchor. The stated trust boundary is candid: it does not claim to protect against the machine's privileged administrators or the signer service itself being compromised.

### 10.2 Replay/rollback is not yet prevented

The signed record contains an enrollment revision/sequence, but the runtime has no stated independent minimum/current sequence value against which to compare it. Replaying an older, correctly signed record does not invalidate its signature. The sequence is only data inside the object being verified; it is not, by itself, an external freshness proof.

The text says the scheme detects replacement/replay across host or enrollment revision, but does not specify a SYSTEM-protected high-water mark, TPM-backed monotonic value, or rollback-resistant signed trust metadata that establishes the currently accepted minimum revision. The key revocation process likewise names a revoked key identifier and signed trust update but does not specify the authoritative revocation/version state consumed by every runtime or how rollback to an older still-trusted package is rejected.

Add a non-runtime-writable high-water/revocation authority and specify how it is updated, protected, backed up/recovered and checked before the enrollment record is accepted. If the threat model excludes local administrator/SYSTEM compromise, a properly protected SYSTEM-owned anti-rollback store may be sufficient for the stated unprivileged-runtime threat model; a hardware monotonic mechanism is another option. QC is not selecting the implementation.

### 10.3 CNG key-object access contract needs to be testable

The design describes a CNG key ACL as “private-key signing operations only” for ProvisioningPrincipalSid, but it does not specify:
- the key object's owner and exact raw security descriptor/DACL;
- the exact CNG key storage provider support response for security descriptors;
- the security descriptor creation/readback method and flags;
- the exact key usage/export policy to enforce signing-only and non-exportability;
- positive/negative operations under the real provisioner and a different runtime SID;
- how a signer service request is authorized so an unprivileged runtime cannot ask the service to sign an unauthorized owner/policy change.

Microsoft exposes `NCRYPT_SECURITY_DESCR_PROPERTY` for persistent-key access-control information and `NCRYPT_SECURITY_DESCR_SUPPORT_PROPERTY` to report provider support. However, the current document does not bind those API checks/readbacks to an expected key descriptor or define an operational negative oracle. The key-creation configuration should explicitly pin the provider, machine scope, signing usage and no-export policy; verify provider support; set and read back the key security descriptor; and prove wrong principals cannot sign or alter/delete the key under the declared provider/runtime. The key trust object should be included in T31 or another bounded P6-A test contract. The target's CNG behavior remains untested.

### 10.4 Backup, rotation, revocation and loss

The lifecycle is otherwise directionally sound:
- no private-key backup/export;
- public trust metadata and signed record history may be backed up;
- key loss fails closed and requires a separately authorized new key/trust-anchor chain;
- rotation is explicit, with new public-key trust distributed through a signed release update and old-key revocation only after supported packages accept the new trust;
- compromise/unexplained signing use blocks admission and preserves evidence.

These steps depend on the anti-rollback and authoritative revocation mechanism above. Without those, a runtime that accepts an older trust package or older signed record may continue trusting material that a newer release intended to revoke.

**Disposition:** PARTIAL. The proposed signing model and threat boundaries are coherent, but freshness/revocation and the precise CNG key-object policy are not yet complete enough for implementation acceptance.

## 11. Test inventory and unaffected regressions

### 11.1 Exact inventory

QC parsed the actual P6-A and P6-B enumerated test-package sections, rather than counting cross-references throughout the document.

| Package | Unique IDs | Range | Gaps | Duplicates |
|---|---:|---|---:|---:|
| P6-A | 31 | P6A-T01..T31 | 0 | 0 |
| P6-B | 45 | P6B-T01..T45 | 0 | 0 |
| **Total** | **76** | | **0** | **0** |

All 76 are proposed contracts. None is claimed executed. P6 §9/§12, P6 test inventories and Engineering slate §18.5–18.6 use 31/45/76 consistently. T36/T37/T38/T43 and T45 are present and reference the relevant architecture areas.

The accounting is a pass; it is not evidence that the CNG key lifecycle works or that the ProgramData owner matrix can be provisioned.

### 11.2 ARCH-01 / ARCH-02 / ARCH-06 regressions

QC independently re-parsed the pinned Crosswalk and Route Inventory:
- 46 unique capability rows and 70 unique requirement rows;
- 65 direct product requirements, four overlay requirements (GOV-001, GOV-003, GOV-004 and NFR-005), and GOV-002 as governance-only;
- 159 forward direct pairs and 159 reverse direct pairs, exact set equality, zero forward-only/reverse-only pairs and zero unmapped direct product requirements;
- roadmap 29 First release / 10 Later release / 5 Deferred / 2 Future possibility;
- CAP-RPG-01 through CAP-RPG-04 remain Later release and outside R1;
- Route Inventory §10.5 retains 25 distinct Qwen35Inference actions, options 1–25, with no gap or duplicate.

These are structural document checks only. They do not establish runtime route behavior.

### 11.3 P6 section order and unchanged baseline

P6 §10 Generation-transport call-site integration baseline remains before §11. QC compared the full §10 block at this head against the previous pinned P6 blob `7078887a044770e466bb3dcdb2c0f27bcdedb048`; the block is byte-for-byte identical. It has not been renumbered or substantively changed.

### 11.4 Rolling-slate coherence

- §16.8 is explicitly marked a historical OM-ORD-003 snapshot, superseded by later sections.
- §17.7 records completion of the OM-ORD-007/008 reports and the PM07/OM-ORD-009 successor handoff without repeating the former stale state.
- §18.5–18.6 use the correct 31/45/76 total and state that no tests were executed.
- §18.8 describes the immediate post-Engineering-submission handoff to OM and QC. It is an as-submission checkpoint; the subsequent OM-ORD-010 dispatch now supersedes that next-step instruction.

### 11.5 Open WebUI gate remains NOT DEMONSTRATED

The PM05/PM06 conditional architecture safeguard is preserved. P6B-T19's supported request-boundary and unsupported-path-prevention alternatives remain future acceptance routes. Neither was executed or independently verified. The direct-runtime Open WebUI route remains unsupported/unverified until the actual HGC request boundary or effective prevention is proven.

## 12. Required PM/Engineering disposition

QC recommends the following bounded outcomes:

1. Resolve the SYSTEM-owner / non-SYSTEM provisioner conflict. The exact provisioning context and privilege path must be explicit and least-privilege; do not assume the service can set SYSTEM as owner with only FILE_ADD_SUBDIRECTORY.
2. Add a monotonic enrollment-version floor and explicit trusted revocation state outside the signed record itself. Specify rollback handling for old signed records and old release trust metadata.
3. Add the CNG key object to the security inventory, specify the actual key owner/DACL/creation and readback contract, verify provider security-descriptor support, and bind key usage/no-export policy to the target Framework 4.8 CNG surface.
4. Expand P6A-T31 (or add a separately PM-authorized test case) for signature verification, wrong/old/revoked key, record rollback, key ACL, signing authorization, non-exportability, key rotation, loss and fail-closed recovery.
5. Resolve the owner-death Job Object lifetime/recovery proof described in §5.1; a sole handle plus KILL_ON_JOB_CLOSE must not be paired with an undefined next-process job-inspection step.
6. Keep Open WebUI request-boundary mediation/effective prevention as an explicit future hard gate.

No source implementation, P6 test execution, target provisioning, key creation, ACL change or runtime operation follows from this review. PM retains final architecture acceptance and all later implementation authorization.

## 13. Separate QC handoff-format recommendation

**QC independently recommends Option C as the default: a concise trigger that links to the authoritative GitHub records and gives exact pins.** This avoids repasting large reports while preserving immutable source identity. It is consistent with OM-ORD-011's recommendation; it is QC's separate conclusion.

Use Option B (only the relevant excerpt) when the durable record omits an important nuance or new user-only constraint. Use Option A (the entire prior report/message) only when the authoritative GitHub record is inaccessible, ambiguous or does not preserve context that materially changes the assignment. A bare one-line trigger without links or pins is not sufficient for consequential review work.

The trigger should never omit:
- the requested action and named recipient(s);
- the controlling PM decision/order and exact completion/report locator;
- PR, branch, exact head, base and all relevant changed-file blob identities (plus the prior reviewed head for a delta);
- deliverable/reporting destination;
- hard stop boundaries and any new user-only constraint or authorization;
- instruction to re-fetch live state and stop if pins moved.

**Compact example**

> QC: perform the new exact-head static delta review under [PM decision] / [OM order].  
> Submitted evidence: [Engineering completion comment] and [OM pin confirmation].  
> Source: PR #18, branch [branch], head [full SHA], base [full SHA]; exact five-file blob table: [link]. Prior QC head: [full SHA].  
> Deliver: independent per-area dispositions and remaining test/security gaps; report technical findings directly to PM at Issue #5.  
> Preserve: no implementation, test execution, target operations, key/ACL provisioning, runtime or benchmark work. Re-fetch every pin and stop on drift.

## 14. Source references

Pinned Engineering sources:
- ADR: `ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md`, §§5.2.2.1–5.2.2.2, 5.2.3–5.2.4, 15.
- Crosswalk: `ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md`, §§2.5–2.7, 5–6, 10.4–10.5.
- P6: `ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md`, §§3.8.1–3.8.2, 3.9, 4.5.1–4.5.3, 4.12, 4.9, 11.
- Route Inventory: `ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md`, §§10.4–10.5, 11.
- Engineering slate: `ENGINEERING_ROLLING_SLATE.md`, §§16.8, 17.7–17.8, 18.

Official technical references:
- Windows owner of a new object: https://learn.microsoft.com/en-us/windows/win32/secauthz/owner-of-a-new-object
- SetNamedSecurityInfo owner requirements: https://learn.microsoft.com/en-us/windows/win32/api/aclapi/nf-aclapi-setnamedsecurityinfow
- Windows SeRestorePrivilege: https://learn.microsoft.com/en-us/windows/win32/secauthz/privilege-constants
- CNG key security descriptor property: https://learn.microsoft.com/en-us/windows/win32/seccng/key-storage-property-identifiers
- NCryptSetProperty: https://learn.microsoft.com/en-us/windows/win32/api/ncrypt/nf-ncrypt-ncryptsetproperty
- NCryptGetProperty: https://learn.microsoft.com/en-us/windows/win32/api/ncrypt/nf-ncrypt-ncryptgetproperty
- CngKeyCreationParameters: https://learn.microsoft.com/en-us/dotnet/api/system.security.cryptography.cngkeycreationparameters
- NIST SP 800-63B, replay resistance: https://pages.nist.gov/800-63-3/sp800-63b.html
- NIST SP 800-52 Rev. 2, anti-replay sequence numbers: https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-52r2.pdf
- CreateProcessW: https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw
- Process creation flags / CREATE_SUSPENDED: https://learn.microsoft.com/en-us/windows/desktop/ProcThread/process-creation-flags
- AssignProcessToJobObject: https://learn.microsoft.com/en-us/windows/win32/api/jobapi2/nf-jobapi2-assignprocesstojobobject
- Job Objects / KILL_ON_JOB_CLOSE and named-object reopening: https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects
- CreateJobObjectW name/handle semantics: https://learn.microsoft.com/en-us/windows/win32/api/jobapi2/nf-jobapi2-createjobobjectw
- ResumeThread return values: https://learn.microsoft.com/en-us/windows/desktop/api/processthreadsapi/nf-processthreadsapi-resumethread

**Final evidence boundary:** static source review and proposed-test accounting only. No P6-A/P6-B test was run. PR #18 remains open, draft and unmerged. PM final architecture acceptance remains pending.
