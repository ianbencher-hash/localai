# Engineering Architecture Deliverable C — ADR: Host Generation and Processor-Policy Coordination

**ADR ID:** ADR-ENG-001  
**Document ID:** LOCALAI-ENG-ADR-HOST-COORD-001  
**Version:** 0.1.0  
**Status:** Proposed for PM review and independent QC challenge  
**Date:** 2026-12-27  
**Decision authority:** PM-DECISION-2026-12-27-04  
**Scope:** Architecture only; no implementation authorization

## 1. Decision context

PM Decision 2026-12-27-04 establishes:

1. Formal model-generation qualification is benchmark-class regardless of the launching workspace/module.
2. Ordinary interactive chat and RPG turns are not benchmark-class and must never apply benchmark processor policy.
3. Deterministic synthetic tests with zero model-generation calls are not benchmark-class and must not apply benchmark processor policy.
4. LocalAI supports one model-generation operation at a time and at most one active benchmark processor-policy lease per physical Windows host, across LocalAI roots, processes and interactive sessions.
5. Ordinary LocalAI generation must not begin while a benchmark processor-policy lease is active.
6. Existing correct transaction ordering is retained: acquire exclusive coordination before final active-scheme and AC/DC baseline reads; durably write and verify the recovery journal before any power-setting write.
7. P6-A Shared Processor Policy Coordinator and Transaction Hardening is a prerequisite to, or independently verified dependency of, P6-B Mandatory Benchmark Execution Boundary.

This ADR resolves the technical architecture for those constraints. It corrects the Design v0.1 ordering sentence without changing the helper's valid same-workspace sequence.

## 2. Decision summary

Engineering recommends one shared **Host Generation Coordinator (HGC)** with two related responsibilities:

- **Host generation admission:** serialize every LocalAI generation operation across roots, processes and interactive sessions. Ordinary chat/workflow/RPG requests acquire a short-lived interactive generation lease. A new request fails closed with a visible busy/recovery reason if another generation or benchmark session owns the host.
- **Benchmark processor transaction:** a benchmark-class session acquires the same host coordinator exclusively, then applies and verifies benchmark-only AC/DC policy before any model-generation request. It retains the host lease through all generation stages, retries/resumes within that attempt/session, runtime transitions and cooldowns until restoration is verified or a durable unresolved blocker is recorded.

The preferred Windows synchronization primitive is a **Global-namespace named Mutex with an explicit restrictive DACL**, combined with a durable per-owner-SID transaction journal under a protected machine-wide LocalAI coordination directory. The mutex coordinates live ownership; the journal survives process death and carries recovery authority. Neither replaces the other.

A second Windows SID must never adopt or restore another SID's transaction. A cross-SID attempt that cannot establish authorized ownership fails closed. No implicit administrator override or first-process-wins owner enrollment is permitted.

## 3. Critical ordering correction

The architecture must specify this sequence:

1. Acquire the shared host-level coordination lease.
2. Check for an existing or unresolved transaction; perform only recovery authorized for the recorded owner SID.
3. Read the active power-scheme identity and capture exact AC/DC baseline values.
4. Calculate AC and DC applied values independently, never raising either original value.
5. Persist the complete recovery journal and verify its readback before any setting write.
6. Recheck the exact scheme and each setting immediately before its write.
7. Apply AC and DC and read back both effective values.
8. Verify the active scheme and both applied values again before allowing the first benchmark-class generation request.
9. Execute benchmark-class work only through the owning lease.
10. Restore AC and DC independently using compare-before-restore.
11. Verify the restoration or persist an unresolved per-field conflict state.
12. Release live host coordination only after verified restoration, or after a durable blocker is recorded that makes all subsequent LocalAI generation fail closed.

**The existing helper's same-workspace sequence is already correct through steps 1–8 in principle.** It acquires its per-workspace lock before baseline reads and writes/verifies its journal before power-setting writes. The defect is that its lock and recovery discovery are rooted under each WorkspaceRoot, not shared across host roots/processes/sessions. The restoration path also aborts on the first AC/DC conflict instead of attempting the unaffected side independently.

The accepted Design v0.1 sentence that reads the baseline before acquiring the lock is the ordering error. The architecture specification must be corrected; the implementation must not regress to that sequence.

## 4. Host generation admission model

### 4.1 One serialized generation lane

The shared admission mechanism has these modes:

| Mode | Scope of ownership | Processor-policy effect | Other LocalAI generation |
|---|---|---|---|
| InteractiveRequest | One LocalAI generation request, from immediately before dispatch until response/transport completion or abort | None; never writes power settings | Rejected/busy while any other host lease is held |
| BenchmarkSession | One benchmark campaign or one formal qualification session, including all of its generation stages and cleanup | Acquires one P6-A processor-policy transaction and retains ownership until restoration/blocker handoff | Blocked for the entire active benchmark policy lease |
| DeterministicNoInference | No model-generation operation | None | Does not acquire processor policy; may execute independently only if it truly has no model-generation transport/process |

“one generation operation at a time” means no overlapping LocalAI model-generation requests. For a benchmark session, the host lease is deliberately held beyond an individual request, because the processor policy must remain exclusive and ordinary chat must not start under it.

The initial R1 admission policy should be fail-fast rather than an invisible queue: return a stable Busy/Blocked result with the current operation class and a safe retry instruction. A later explicit queue is a separate feature decision.

### 4.2 Ordinary requests are inside the coordinator

Direct chat, fixed workflow stages and ordinary future RPG turns do not acquire benchmark processor policy. They do acquire and release an InteractiveRequest host lease around each generation request.

This distinction prevents two incorrect designs:
- applying the 80% benchmark ceiling to ordinary chat/RPG;
- allowing ordinary chat to run during an active benchmark transaction merely because it is not itself a benchmark.

### 4.3 Common request ingress

Every LocalAI-controlled generation transport must be mediated by one common admission interface. The preferred architecture is a local Generation Gateway or an equivalent provable integration that:
- receives a typed request origin;
- verifies/obtains the HGC lease;
- rejects ordinary traffic during an active benchmark session;
- allows benchmark traffic only when it carries the active P6-B/P6-A lease identity;
- dispatches to the exact selected runtime adapter;
- records request dispatch/response completion against the operation identity.

A script-level wrapper alone cannot enforce this if Open WebUI or another LocalAI client calls KoboldCpp/RustingStrata directly. The current ChatEnvironment/Open WebUI and runtime routes are separate source-level components. The final P6 architecture must prove that they share admission, either by routing through the gateway or an equivalent verified hook/proxy. Direct bypass connections are not supported as a LocalAI product path.

This coordinator controls LocalAI clients. It does not claim to serialize unrelated third-party programs or a user manually calling a loopback runtime API outside supported LocalAI paths. If external runtime clients are to be supported concurrently, that is a separate coordination and security decision.


## 4.4 Two-stage requested-action eligibility and HGC admission

The user-facing resolver follows the same two-stage rule specified in the Crosswalk §2.5. Host admission is checked only after the requested action is intrinsically eligible.

**Stage 1 — intrinsic action eligibility:** resolve, in order, permission (unknown fails closed); integrity/health and durable recovery blockers; implementation/route support; explicit disabled policy; known satisfiable setup prerequisites; and exact requested manual-versus-automatic qualification eligibility. Unsupported routes, setup failures and unqualified automatic actions cannot be relabelled Busy merely because a benchmark owns the lane. A permitted manual route remains distinct from an unqualified automatic route.

**Stage 2 — host generation admission:** only a generation request that passes Stage 1 consults the host coordinator. An occupied lane returns Busy, meaning this otherwise eligible request was rejected before dispatch. Unknown coordinator/owner/journal state returns Blocked. Busy is not a capability availability/qualification state and does not disable unrelated non-generation actions such as reading records, diagnostics, settings or campaign evidence.

**Busy presentation:** state that the message was not sent to a model, retain the exact prompt/payload in the originating composer/draft, explain that the LocalAI generation lane is occupied and that the user may explicitly retry after it is released. Do not expose internal mutex, lease or campaign identifiers.

**OutcomeUnknown presentation:** state that the request may already have been sent and is being reconciled against the same DispatchId. Tell the user not to submit it again while reconciliation is unresolved. Do not present a normal Retry control. These outcomes are not interchangeable: Busy is proven pre-dispatch; OutcomeUnknown means a handoff may have started.

## 5. Synchronization options considered

| Option | Cross-root | Cross-process/session | Process-death behaviour | Access control / owner SID | Assessment |
|---|---|---|---|---|---|
| Workspace-local lock file | No | Only within one root | Handle is released, but each root has an independent file | Per-root ACL | Rejected: cannot satisfy PM host-wide scope |
| Global named Mutex without DACL | Yes | Yes, when explicitly Global-scoped | OS marks mutex abandoned if owner thread/process terminates | Default access is too broad | Rejected without restrictive ACL |
| Global named Mutex with restrictive DACL + durable journal | Yes | Yes, including separate Windows sessions | Abandoned ownership is observable; next authorized caller can inspect journal | Supports explicit owner-SID access and fail-closed foreign SID | **Recommended for current synchronous PowerShell host** |
| ProgramData exclusive file-handle/byte-range lock + durable journal | Yes | Yes on a supported local filesystem | OS releases handle lock on process termination | Filesystem ACL can constrain owner; path/DACL provisioning required | Viable alternative if thread-independent ownership becomes necessary |
| Dedicated Windows service/broker with named-pipe API | Yes | Yes | Service owns coordination/recovery lifecycle | Strong central ACL and service identity | Stronger future option, but adds deployment/service ownership and privilege complexity beyond the current narrow package |

### 5.1 Recommended Mutex contract

Use one versioned host-wide name in the Global kernel-object namespace, for example:

- Global object: Global\LocalAI.HostGenerationCoordinator.v1
- Durable state root: %ProgramData%\LocalAI\Coordination\v1\
- Journal scope: host identity plus transaction owner SID and transaction ID.

The exact final names are implementation identifiers and may be revised before implementation; the scope and versioning requirements are fixed.

Microsoft documents separate Windows session namespaces and the Global prefix for cross-session kernel objects. A named system Mutex can coordinate process ownership and reports an abandoned state when an owner terminates abruptly. On Windows it must be created with explicit MutexSecurity/ACL rather than accepting the default broad access. Sources:
- https://learn.microsoft.com/en-us/windows/desktop/TermServ/kernel-object-namespaces
- https://learn.microsoft.com/en-us/dotnet/standard/threading/mutexes
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.-ctor?view=netframework-4.8
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.openexisting?view=netframework-4.8.1
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.getaccesscontrol?view=netframework-4.8.1

The current implementation model is synchronous Windows PowerShell 5.1. Mutex acquisition and release must occur on the same owning thread. Do not introduce async/runspace migration across the lease lifetime. If later orchestration requires thread-independent ownership, select the ProgramData file-handle/LockFileEx alternative or a broker service rather than releasing a Mutex from a different thread.

### 5.2 ACL and SID rules

- The coordinator object and state root must be provisioned with a restrictive, explicit ACL.
- The authorized owner SID must be established by an explicit protected configuration/enrollment step; do not let whichever process creates the mutex first silently claim ownership.
- Routine acquisition/release and transaction restoration are permitted only to the expected owner SID.
- SYSTEM may be granted the minimum access required for OS-level management, but SYSTEM/admin status alone does not authorize routine recovery of another SID's power settings.
- No broad Authenticated Users/Everyone write access.
- If the caller SID does not match the authorized owner SID, object access is denied or the coordinator returns OwnerSidMismatch. The request fails before baseline reads, policy writes or generation.
- A process under another SID must not adopt, overwrite, restore or clear another SID's transaction. It may report that recovery is blocked by the recorded owner if a safe status record is available; otherwise AccessDenied itself is a fail-closed condition.
- A separate cross-SID emergency recovery authority is not defined by this ADR. It requires an explicit future PM/owner decision and test contract.

### 5.2.1 Windows PowerShell 5.1 / .NET Framework 4.8 create/open contract

The selected design is a Windows/.NET Framework named-mutex path, not an unspecified modern .NET ACL helper. The intended supported runtime is Windows PowerShell 5.1 on .NET Framework 4.8. The framework APIs/types that must be available and validated are:

- `System.Threading.Mutex`, including the constructor overload taking `initiallyOwned`, `name`, `createdNew` and `MutexSecurity`;
- `System.Threading.Mutex.OpenExisting(String, MutexRights)`;
- `System.Threading.Mutex.GetAccessControl()` and, only in an explicit provisioning/maintenance operation, `SetAccessControl(MutexSecurity)`;
- `System.Security.AccessControl.MutexSecurity`, `MutexAccessRule`, `AccessControlSections` and `System.Security.Principal.SecurityIdentifier`;
- `MutexRights.Synchronize`, `MutexRights.Modify`, `MutexRights.ReadPermissions` and additional provisioning rights only when required.

Do not implicitly depend on the separate `System.Threading.AccessControl` NuGet package or its `MutexAcl.Create` helper. That is a different API surface from the .NET Framework 4.8 Mutex constructor and must not be assumed installed in the user's Windows PowerShell target.

**Owner enrollment is a provisioning decision.** The expected LocalAI owner SID must already exist in a protected configuration/enrollment record before coordinator-object creation. The first process to create the mutex cannot nominate itself as owner, add its own SID to the authorized list or expand the allow-list. If owner enrollment is missing, ambiguous or inconsistent with the protected ProgramData record, fail closed before attempting a generation lease.

**New-object creation path**

1. Construct a `MutexSecurity` descriptor using the pre-enrolled expected owner SID and only the explicitly approved service/SYSTEM principals. Add explicit allow rules for the minimum runtime rights required; do not grant broad write/control access to `Everyone`, `Authenticated Users` or arbitrary interactive users.
2. Attempt atomic named-object creation through the .NET Framework `Mutex(Boolean, String, Boolean, MutexSecurity)` constructor using the fixed versioned Global name. Keep `initiallyOwned=false`; acquiring ownership is a separate operation after ACL verification.
3. Require `createdNew == true` for the new-object branch. Read the newly-created object's actual security descriptor back with `GetAccessControl()`; verify the expected owner and the complete DACL against the approved policy before using it.
4. If creation reports that the named object already exists, do not treat the supplied `MutexSecurity` as applied. Route to the existing-object verification branch below.
5. A constructor/open attempt may throw `UnauthorizedAccessException` when the named object already exists but the caller lacks the constructor's required access. Such an exception is not proof that the object is absent or safe to recreate. Attempt the explicit `OpenExisting(name, Synchronize | Modify | ReadPermissions)` path only; if it cannot open/read the descriptor with those minimum rights, return CoordinatorUnavailable/Blocked.
6. If ACL inspection or verification fails, dispose the handle and fail closed. Do not repair/relabel an existing object automatically during ordinary admission.

**Existing-object open/verification path**

The constructor's `MutexSecurity` parameter applies only when a new named object is created; when an object already exists, the supplied descriptor is ignored and does not rewrite the existing DACL. Therefore:

1. Open the pre-existing object using `Mutex.OpenExisting(name, rights)` with the minimal rights required for this lifecycle: `Synchronize` to wait/acquire, `Modify` to release ownership, and `ReadPermissions` to inspect the descriptor. Add no broader right merely to make a failing open succeed.
2. Read the actual owner and DACL through `GetAccessControl()`. Compare the complete relevant descriptor/ACE set against the approved owner-SID and access policy, including explicit/inherited rules and any broad or unexpected principals.
3. A wrong owner, unexpected write/control ACE, unsafe inheritance/ACL state, missing required rights, or inability to inspect the descriptor is a hard failure. Return `CoordinatorUnavailable` / `Blocked`; do not wait, use the object, silently rewrite its DACL, or fall back to a workspace-local lock.
4. A concurrent create/open race is resolved by the kernel's named-object creation result: exactly one process observes new creation; all others must verify the already-existing object's descriptor before trusting it. An object created by an unexpected principal is not accepted merely because its name matches.

Routine admission must not call `SetAccessControl` to make a hostile or unexpected pre-existing object appear compatible. ACL reprovisioning is a separate, owner-authorized maintenance operation that preserves evidence and verifies the result before any LocalAI generation is allowed.

**Protected ProgramData state root**

The durable state root (illustratively `%ProgramData%\LocalAI\Coordination\v1\`) is separately provisioned and verified; the named mutex DACL does not protect the journal directory/files.

- Establish the directory owner and explicit DACL from the pre-enrolled owner SID and approved OS principal set. Protect inheritance as required so an unexpected parent ACE cannot grant broad write/delete rights.
- Use Windows directory/file security descriptors and verify actual owner, DACL and inheritance after both creation and every open of the existing root. The exact APIs must be exercised on the supported Windows PowerShell 5.1/.NET Framework target before implementation acceptance.
- Reject missing roots that cannot be safely provisioned, wrong owner, broad/unexpected write or delete ACEs, redirected paths, reparse points or unexpected parent/root identity. Resolve and verify the canonical local ProgramData path; do not follow a junction/symlink to another location.
- Journal files and temp/replace operations inherit only the verified directory policy. Preserve atomic/durable write, flush/readback, prior-record retention and forensic handling of corrupt/unknown schema. Never use a workspace-local fallback if ProgramData is unavailable.
- No journal or power transaction is created merely to validate the ACL contract; actual target provisioning/tests are future gated.

**Synchronous owner-thread lifecycle**

A Windows Mutex is thread-affine. The thread that successfully acquires it must release it.

- Record `[System.Threading.Thread]::CurrentThread.ManagedThreadId` immediately before/at successful acquisition; retain the value in the in-memory lease owner record.
- Use a synchronous lexical `try/finally` lifetime. The same thread performs WaitOne/acquisition, transaction work while ownership is held, and ReleaseMutex. Assert the current ManagedThreadId equals the recorded owner thread before release.
- Do not use `Start-Job`, another runspace, async callbacks/await, thread-pool continuations, yielded control or any operation that can migrate the release path to another OS thread while the mutex is owned.
- If owner-thread identity is lost or differs, do not attempt cross-thread release. Preserve the durable transaction state, record the lifecycle fault, and enter the authorized abandoned/recovery path after the owning thread/process has actually relinquished ownership.
- `AbandonedMutexException` means the waiting thread acquired the abandoned mutex. It must inspect the durable journal while it owns the mutex; abandoned does not mean free/clean. Recover only when the recorded and current SID are the pre-authorized owner SID and the transaction state is unambiguously safe. Foreign-SID takeover remains prohibited.

These contracts are architectural requirements and future verification gates. They do not claim Windows PowerShell 5.1 runtime validation has occurred in this PR.

### 5.2.2 Pre-enrolled owner record and protected provisioning source

The owner SID is established **before** the ordinary runtime creates or opens the Global Mutex. It is not inferred from whichever process first reaches the coordinator.

**Canonical provisioning record**

- Use a separate machine-wide protected record at `%ProgramData%\LocalAI\CoordinationEnrollment\v1\owner-enrollment.json`. This is separate from the writable transaction journal directory so a runtime owner that can append journal records cannot replace or delete its own trust anchor.
- Provision the record only through a deliberate installer/owner-authorized administrative provisioning operation. Ordinary LocalAI startup/admission is read-only and must not create, enroll, rewrite or rotate the owner record automatically.
- The record contains schema/version, stable host identity, coordinator name/version, canonical owner SID, the exact approved principal SID/right set for Mutex and journal access, provisioning identity and timestamp, policy revision, and a canonical-content digest or authenticated integrity value.
- The record and its directory are owned by SYSTEM or the explicitly enrolled provisioning principal. Their protected DACL grants read-only access to the enrolled runtime owner SID and required OS services; write/delete/owner-change rights are restricted to SYSTEM and the designated provisioning principal. The runtime owner SID has no write, delete-child or DACL-modification right on this enrollment path. Do not allow inherited write/delete from parent directories, Users, Authenticated Users or Everyone.
- The journal directory has its own separately verified DACL, allowing only the enrolled owner SID and approved OS principal(s) the operational access needed to create/append/replace journal records. It must not grant those journal rights over the enrollment directory.
- Before any mutex probe/create, verify the enrollment path is the canonical local ProgramData path, that no path component/file is a reparse point or redirected location, that file type/owner/DACL/inheritance match the protected provisioning policy, that the runtime identity equals the recorded owner SID, and that schema, host, coordinator name/version, approved principals/rights and integrity value validate. Missing, malformed, stale, tampered, unreadable or mismatched enrollment is CoordinatorUnavailable/Blocked. No baseline read, mutex acquisition, policy write or generation is permitted.
- Changing the owner SID or approved-principal set requires a separate authorized provisioning/maintenance operation with preserved prior record and explicit re-verification. It is not a first-run or recovery side effect.

#### 5.2.2.1 Exact principal × protected-object rights matrix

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

#### 5.2.2.2 Enrollment integrity and key-custody proposal

Use a signed canonical enrollment record, not an ACL-only assertion and not a digest stored beside freely replaceable content. The proposed signing scheme is RSA-3072 with SHA-256 and RSASSA-PKCS1-v1_5. The private key is non-exportable in the Windows LocalMachine CNG key store using the Microsoft Software Key Storage Provider. Its key ACL permits private-key signing operations only to ProvisioningPrincipalSid; SYSTEM and runtime OwnerSid do not receive ordinary key-use ACEs. Runtime OwnerSid receives only the public verification key.

The runtime verification public key is pinned by Authenticode-signed LocalAI release/package trust metadata, not trusted merely because a public key is copied into owner-enrollment.json. The signed record covers canonical serialized bytes for schema/version, host identity, coordinator name/version, OwnerSid, ProvisioningPrincipalSid, the complete principal/object/rights/inheritance/owner policy revision, enrollment revision/sequence, creation/rotation metadata and key identifier. Runtime validates the signature against the release-pinned public-key fingerprint and then validates the protected record path, owner, DACL, inheritance, host and SID bindings before any Mutex probe. A hash may be retained for diagnostics, but a hash alone is not authentication.

Only the explicitly owner-authorized LocalAIEnrollmentProvisioner service may create/sign/rotate enrollment records. Ordinary runtime may verify the signature and read the record but cannot sign, rewrite, replace, delete, rotate or modify the verification trust anchor. The proposed service identity and CNG key are architecture prerequisites only; they have not been created or provisioned. SYSTEM retains OS-level management/recovery access but is not the ordinary signing principal in this proposal.

Provisioning creates a non-exportable machine key, records its key identifier and public-key fingerprint, signs the canonical record and verifies the saved bytes/signature by readback before admitting runtime. Rotation is explicit and owner-authorized: verify the existing record, provision a new non-exportable key, distribute/pin its public key through a signed release trust update, dual-sign the transition record with old and new keys, verify the new revision, then revoke the old key only after supported runtime packages accept the new trust anchor. No automatic rotation or first-run self-enrollment is permitted.

The recommended backup/recovery policy does not export or copy the private key. Back up signed public trust metadata and record history only. If the machine key is lost or its key store cannot be verified, fail closed and require owner-authorized re-enrollment with a newly provisioned key and signed trust-anchor update; do not accept an unsigned replacement or recreate a key silently. Compromise or unexplained use of the signing key revokes that key identifier, blocks coordinator admission, preserves forensic enrollment/journal evidence and requires a new independently authorized trust chain. Private-key escrow is not part of this proposal and would require a separate owner/PM decision.

Threat model: signature plus protected DACL prevents an ordinary runtime owner, journal writer or unprivileged local principal from silently rewriting the owner record and material used to authenticate it, and detects record replacement/replay across host or enrollment revision. It does not defend against compromise of the designated provisioning service/private key, SYSTEM, a privileged local administrator using ownership/backup privileges, kernel/boot compromise or physical/offline modification outside the stated Windows ACL/signature trust boundary. Those actors are trusted provisioning/host administrators in this proposal. QC/PM must review this trust model and the exact target .NET Framework 4.8 CNG verification surface before any implementation authorization.

### 5.2.3 Deterministic Mutex probe/create/open decision flow

All branches below execute only after the owner-enrollment record and ProgramData security policy have passed verification. The Global name is fixed, canonical and versioned; do not accept a caller-supplied mutex name.

**A. Probe for an existing named Mutex using minimum operational rights**

Call `Mutex.OpenExisting(name, MutexRights.Synchronize | MutexRights.Modify | MutexRights.ReadPermissions)`.

- **Success:** this is an existing-object candidate. Immediately read the actual owner and complete relevant DACL with `GetAccessControl()`; validate exact owner and approved ACE/right policy before acquiring/waiting. Successful limited-rights open alone is not proof of trusted ACL.
- **`UnauthorizedAccessException`:** the named Mutex exists but the caller does not have the requested limited rights. This is access denial, not absence. Fail closed immediately; do not try the secured constructor, request broader rights or rewrite ACL.
- **`WaitHandleCannotBeOpenedException`:** documented missing-name candidate (or same-name incompatible synchronization-object type/invalid name). The fixed name/namespace is validated before this probe. Proceed to the secured creation attempt only as a candidate; the creation result/exception must resolve the race and type-collision case.
- **Other exception** (including invalid name/namespace, path, I/O or argument errors): treat as invalid/unknown coordinator state and fail closed. Do not interpret these as missing.

**B. Attempt secured creation only after the validated missing-name candidate**

Call the .NET Framework `Mutex(Boolean, String, Boolean, MutexSecurity)` constructor with `initiallyOwned=false`, the fixed Global name, the prebuilt restrictive descriptor and an output `createdNew` flag.

- **Returns with `createdNew == true`:** a new object was created. Read the real owner/DACL back and verify the actual descriptor against enrollment before any WaitOne/acquisition. A failed readback or mismatch disposes the handle and blocks.
- **Returns with `createdNew == false`:** another process won the create/open race after the missing-name probe. The constructor-supplied MutexSecurity was ignored for that existing object. Dispose this constructor handle, then call OpenExisting with exactly `Synchronize | Modify | ReadPermissions`; read back and verify the actual owner/DACL. If that limited open or verification fails, block. Do not use the constructor handle as proof of descriptor or rights.
- **Throws `UnauthorizedAccessException`:** per the .NET Framework constructor contract, the named mutex already exists with access-control security but the caller lacks `MutexRights.FullControl`. Treat this as the concurrent-existing-object/access branch, not absence. Call OpenExisting with exactly `Synchronize | Modify | ReadPermissions`; if it succeeds, inspect the actual owner and full relevant DACL and accept only the exact enrolled policy. If it fails, including limited-rights `UnauthorizedAccessException`, fail closed. Never retry with FullControl or broader rights.
- **Throws `WaitHandleCannotBeOpenedException`:** the name is not a usable Mutex (for example, a different synchronization-object type occupies it) or is invalid. Fail closed as a name collision/invalid coordinator; do not retry creation.
- **Any other exception:** fail closed as an uncertain create/open result. Preserve evidence; do not retry with broader permissions or infer that the mutex is absent.

**C. Final pre-acquisition invariant**

After either an existing-object or newly-created-object branch, the actual owner SID and full relevant DACL must match the pre-enrolled policy. Only then may the owning thread wait/acquire the Mutex, capture its ManagedThreadId, inspect the durable journal and proceed to the lock-before-final-baseline transaction sequence. An object name, `createdNew` result, successful OpenExisting call or successful wait alone is insufficient without the security-descriptor check.

**D. Create/open race and uncertainty**

The initial missing-name probe is not a reservation. Another process may create the name before the secured constructor. Both `createdNew == false` and the constructor's documented FullControl `UnauthorizedAccessException` route explicitly back to limited-rights OpenExisting plus real DACL verification. If the object disappears, changes type, produces an ambiguous result or cannot be opened/inspected during that transition, stop and require a new independent admission attempt after the state is understood. Do not loop, silently recreate, use an unverified object or perform a final baseline read/policy write/generation on an uncertain branch.

### 5.2.4 Broker-owned process creation, explicit handle inheritance and resume authorization

The declared host runtime is Windows PowerShell 5.1 on .NET Framework 4.8, with native Windows process creation used for GT-08/GT-09. The production native ProcessFactory is owned and invoked only inside the Runtime/Process Broker. HGC/P6-B remains the sole workload-admission, plan/policy-validation, ProcessExecutionId/DispatchId-correlation, attempt/outcome/retry and P6-A lease authority. A public route accepts typed workload data only; it does not accept a factory, delegate, callback, ProcessStartInfo or executable-start action.

Every GT-08/GT-09 process workload uses a dedicated unnamed, non-inheritable Job Object configured/read-back with JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE. Neither JOB_OBJECT_LIMIT_BREAKAWAY_OK nor JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK may be enabled; CREATE_BREAKAWAY_FROM_JOB and every unsuspended process-start fallback are prohibited.

1. HGC/P6-B validates immutable origin/plan/workload, OwnerSid/SessionId, P6-A BenchmarkSession lease, clean/recovered journal, frozen processor policy, executable path/hash/build, exact argument vector/hash, working directory, environment and runtime/model/profile identity. It allocates ProcessExecutionId and binds it to WorkloadId/AttemptId before authenticated Broker prepare.
2. Broker creates/configures the dedicated Job, then initializes one STARTUPINFOEX process-thread attribute list containing the exact Job handle in PROC_THREAD_ATTRIBUTE_JOB_LIST and the explicit child standard-handle list in PROC_THREAD_ATTRIBUTE_HANDLE_LIST. Attribute-list storage, Job array and handle-list array remain valid through the complete CreateProcessW call.
3. Broker uses STARTF_USESTDHANDLES. The child inheritance allowlist contains only stdout/stderr capture write handles and an adapter-defined stdin handle when required. The selected child-side handles are inheritable and are the only listed handles. Broker-side pipe read ends remain non-inheritable. The Job handle, Broker process/thread/control handles, IPC handles, journal handles and unrelated handles remain non-inheritable and excluded. bInheritHandles=TRUE is used only with the exact allowlist. Unsupported or failed allowlist/attribute setup is a pre-CreateProcessW hard failure; there is no broad-inheritance or alternate-launch fallback.
4. Broker invokes CreateProcessW with EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED. The creation-time Job-list association replaces the separate post-return AssignProcessToJobObject step. Published Microsoft guidance describes the listed Job association as occurring before the initial thread is allowed to run. The primary thread remains suspended until the HGC/Broker authorization and acknowledgement sequence completes.
5. After successful API return, Broker retains exact process and primary-thread handles, PID and creation FILETIME; verifies exact process identity, IsProcessInJob membership and Job limit readback; then durably flushes/readbacks the Broker-authored ProcessStartedInJob record before returning PreparedContainedWorkload. The record contains exact PID and creation FILETIME, parent Broker identity, OwnerSid/SessionId, executable identity, Job identity/membership evidence, argument-vector hash, working-directory identity/hash, environment identity/hash and ProcessExecutionId/WorkloadId/AttemptId. It is operational evidence, not a self-authenticating recovery credential; HGC validates it only over live authenticated Broker IPC against its durable ProcessLaunchIntent and active lineage.
6. HGC receives only the exact duplicated read-only process observer handle over that live authenticated Broker IPC session, after matching the record to its intent. Rights remain SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION; HGC has no PROCESS_VM_READ, terminate/suspend/resume or Job rights. The held exact handle permits continued process-object observation after Broker exit while that HGC instance retains it. A persisted record alone never authorizes PID reopening after Broker exit. If HGC restarts while Broker remains alive, it may reattach only by authenticating the same Broker instance, reconciling the same ProcessExecutionId/MessageId and receiving a fresh exact observer handle. If Broker has exited before transfer, or HGC restarts after Broker exit without the handle, no PID reopen or candidate scan is permitted; remain UnknownOrUnstable/BlockedUnresolved. Limited-rights observations remain wait/signal, image path and owner-token identity only.
7. HGC durably commits ResumeAuthorizationCommitted and ResumeAuthorizationCommitCount with the single DispatchId bound to RequestId, AdmissionAttemptId, payload hash and ProcessExecutionId. This records one-use authorization only, not entry into native ResumeThread or process resumption. HGC sends a durable, message-correlated ResumeBoundaryRecorded acknowledgement. Broker validates the exact ProcessExecutionId, MessageId and acknowledgement before invoking ResumeThread exactly once on the retained primary-thread handle.
8. Broker records ResumeThreadApiEntered / BrokerResumeThreadApiEntryCount at actual native API entry and ResumeThreadApiReturned / BrokerResumeThreadApiReturnCount with exact native result/error. ProcessResumedCount increments only when the return's previous suspend count is exactly 1. Missing or ambiguous API-entry/return proof after authorization remains OutcomeUnknown / BlockedUnresolved under the same DispatchId; no new DispatchId, attempt or retry is authorized.
9. If HGC exits, Broker accepts no new prepare/launch or new resume authorization without a live authenticated HGC. Before a validated acknowledgement, Broker must not resume; it may clean only the exact suspended child through retained exact handles and must await confirmed exit, else ChildStateUnknown/BlockedUnresolved. If the one-use acknowledgement was already validated, that already-authorized ResumeThread may proceed exactly once despite HGC loss. An already-resumed bounded CLI child remains under Broker's existing supervision and is not killed merely because HGC exited. Broker retains append-only process/descendant/stdout/stderr/API/exit/termination evidence but cannot declare workload outcome, release HGC/P6-A, authorize retry or restore policy. Relaunched HGC reattaches only if the same Broker instance remains alive and can be authenticated over the fixed IPC protocol; it reconciles the same ProcessExecutionId/MessageId and receives a fresh exact restricted observer handle. If Broker has exited and HGC does not already retain that handle, the persisted record cannot authorize PID reopening. No new admission, retry, policy restoration, resource reuse or InteractiveReady is permitted while unresolved.
10. Broker reports exact process/descendant exit identities/statuses, termination reason, stdout/stderr spool references/hashes, terminal flush/readback, Job evidence and unavailable fields through typed append-only messages. HGC/P6-B durably records the evidence and alone determines workload outcome. Broker does not release the HGC lane or P6-A lease.
11. Timeout, disconnect or restart queries the same ProcessExecutionId and MessageId only through the same live authenticated Broker. If Broker has exited and HGC lacks an already-transferred exact observer handle, persisted records cannot authorize PID reopening. A new AdmissionAttemptId for a retry of the unchanged RequestId and payload/hash is permitted only when all of the following are independently satisfied: (a) read-back-proven NoHandoffProven; (b) the prior child-creation/child-state is separately resolved, including exact child-creation and termination reconciliation; and (c) the user explicitly initiates the retry and HGC accepts/processes it through ordinary admission and authorization. No autonomous HGC retry is permitted. No new AdmissionAttemptId, DispatchId or retry is permitted while any required evidence or prior child state remains unresolved.

**Creation-time Job and interrupted-call limit**

PROC_THREAD_ATTRIBUTE_JOB_LIST is documented for Windows 10 or later and Windows Server 2016 or later. Exact target OS/build and nested-Job compatibility remain unverified and require a future authorized preflight. Unsupported OS, incompatible Job hierarchy, failed Job-list/handle-list construction/update, standard-handle validation or security/preflight failure blocks before CreateProcessW; there is no fallback to create suspended then assign, broad handle inheritance or unsuspended process creation.

The public CreateProcessW/UpdateProcThreadAttribute contract does not document transactional rollback or a complete child/Job outcome if Broker terminates while CreateProcessW is still executing before a durable result or usable PROCESS_INFORMATION exists. Record CreationOutcomeUnknown/ChildStateUnknown; do not infer no child, successful Job association, KILL_ON_JOB_CLOSE containment, process exit or retry permission from missing PROCESS_INFORMATION, an empty Job list or a lost API result. No new attempt, DispatchId, admission, policy restoration, resource reuse or InteractiveReady while unresolved.

**Resource and session-exit semantics**

The five resource categories remain ExpectedWarmIdle, ObservedPassiveResidency, ActiveOrphanOrWork, UnknownOrUnstable and ExitedButResourceStateUnknown; PreResumeSuspendedOrphan is a lifecycle substate only. Host stability, workload outcome, resource reusability and InteractiveReady remain separate determinations. Stable, observable passive RAM/VRAM occupancy may remain until controlled reboot but does not prove workload completion or permit reuse.

Planned exit requires same-session admission stop, attempt drain/resolution, graceful adapter stop/unload of the persistent interactive server/model outside the bounded CLI Job, exact process wait, descendant/output/outcome/P6-A policy and device/resource reconciliation, and a durable clean boundary. Unplanned logoff/session loss remains UnknownOrUnstable/BlockedUnresolved without post-logoff observer, automatic process-name/PID kill, automatic VRAM purge or restart. No new admission, policy restore, resource reuse or InteractiveReady while unresolved. No independent per-user Guardian or Session 0 SCM service is added for first RC.



**Documented Windows API references for this access boundary**

- Microsoft, [UpdateProcThreadAttribute](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-updateprocthreadattribute).
- Microsoft, [Inheritance (Processes and Threads)](https://learn.microsoft.com/en-us/windows/win32/procthread/inheritance).
- Microsoft, [QueryFullProcessImageNameW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew).
- Microsoft, [OpenProcessToken](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-openprocesstoken).
- Microsoft, [GetTokenInformation](https://learn.microsoft.com/en-us/windows/win32/api/securitybaseapi/nf-securitybaseapi-gettokeninformation).

This is proposed architecture, not implementation or target API validation.

### 5.3 Durable journal and lease identity

The mutex is transient. The journal is durable and must identify:

- schema version and coordinator revision;
- host identity (prefer opaque/stable local identity, not a display name alone);
- transaction ID and coordinator lease ID;
- owner Windows SID;
- owner PID plus process creation timestamp/stamp (PID alone is insufficient);
- Windows session ID;
- normalized workspace root identity/hash and originating entry point;
- origin kind: InteractiveRequest, BenchmarkCampaign or FormalQualification;
- campaign ID when applicable; qualification run ID when applicable;
- job/case/scene/attempt/stage/generation identity as applicable;
- active power-scheme GUID;
- original AC and DC values;
- requested ceiling percentage and frozen policy revision;
- independently applied AC and DC values;
- write/readback timestamps and results;
- independent restoration current value, result, restored value or conflict for each side;
- active-scheme checks and any detected scheme change;
- recovery owner and recovery attempts;
- final state and unresolved blocker reason.

PID reuse is controlled by pairing PID with process creation identity and owner SID. A session ID helps diagnose interactive-session origin but does not replace SID or process identity.

## 6. Windows power API scope and active-scheme handling

PM Decision 04 records that Microsoft documents PowerSetActiveScheme as setting the active power scheme for the current user. PowerGetActiveScheme retrieves the active scheme and documents UserRootPowerKey as reserved/required NULL. The host-level lock scope must not be misrepresented as a machine-global power scheme. Sources:
- https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powersetactivescheme
- https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powergetactivescheme

Architecture implications:

1. The host coordinator is machine-wide for LocalAI serialization.
2. The recorded power transaction is bound to the owning user SID and that user's active scheme GUID.
3. The same SID in multiple workspaces, processes or interactive sessions contends through the same host object.
4. A different SID cannot restore the first user's transaction.
5. Active scheme changes during an operation are treated as a policy-integrity failure.

### 6.1 Scheme-change response

- Capture the exact active scheme GUID after acquiring the host lease.
- Bind setting reads/writes to that scheme GUID, not to a later unqualified “current scheme” reference.
- Recheck active scheme identity immediately before each write and before each generation dispatch.
- If the active scheme changes, stop issuing further benchmark generation requests.
- Never reactivate the original scheme merely to make cleanup appear successful.
- If the original scheme remains addressable by its recorded GUID, inspect and restore its AC/DC values independently using compare-before-restore.
- If the scheme was deleted, is no longer addressable, or the implementation cannot safely address it directly, preserve an unresolved journal and block all new LocalAI generation.
- Do not write settings to whichever scheme happens to be active after the change.
- The active-scheme check/write interval is still subject to an external race; Windows does not provide an atomic compare-and-swap across active scheme identity and AC/DC setting mutation.

## 7. Processor transaction invariants

1. Acquire host coordination before baseline reads.
2. Validate ceiling percentage within the existing 20–99 range. Initial default is 80%. Do not imply 100% behaviour or change the accepted range.
3. Compute AC and DC independently as the lower of configured ceiling and original side.
4. Never raise a stricter original side.
5. Durably persist and read back the recovery journal before any power setting is modified.
6. Recheck the captured scheme and each side against its baseline immediately before each write.
7. Verify AC and DC application by readback before generation.
8. Restore AC and DC independently.
9. Restore one side only if its current value still equals the exact value LocalAI applied.
10. Preserve any externally changed side; do not overwrite it.
11. An AC conflict must not prevent a safe DC restore, and a DC conflict must not prevent a safe AC restore.
12. Keep a journal until every changed side is verified restored or a defined terminal recovery decision is made under explicit authority.
13. A partial restore is not success.
14. Any unresolved transaction blocks every subsequent LocalAI generation request from every LocalAI root.
15. Cancellation, model/runtime failure, process exit, crash, retry and resume preserve transaction and evidence lineage.
16. No ordinary chat/RPG request may be admitted while a benchmark policy lease is active or unresolved.

### 7.1 Field-level restoration record

Each side records its own:
- original value;
- requested ceiling;
- applied value;
- pre-write comparison;
- write attempt/result;
- applied readback;
- current value during restoration;
- restore comparison;
- restored value/readback;
- status: NotApplied, AppliedVerified, RestoreVerified, ExternalConflict, WriteUnknown, RestoreFailed or NotNeeded.

If AC is ExternalConflict and DC is RestoreVerified, the journal says exactly that. The transaction remains unresolved because one side is still under external ownership. No later LocalAI generation is allowed until the blocker is resolved by the authorized owner.

## 8. State machine

| State | Meaning | Permitted next actions |
|---|---|---|
| Free | Host coordinator acquired and no unresolved transaction exists | Admit one interactive request or begin one benchmark transaction |
| InteractiveHeld | One ordinary generation operation owns the host lane; no processor writes | Complete/abort request, append operation evidence, release |
| BenchmarkAcquiring | Benchmark/qualification owns host coordinator; old journal checks/recovery in progress | Continue only after authorized clean recovery |
| BaselineCaptured | Active scheme and AC/DC baseline recorded | Compute effective values, prepare journal |
| JournalPrepared | Durable journal readback verified; no setting write yet | Pre-write rechecks and apply |
| PolicyAppliedVerified | Both AC/DC values and active scheme verified | Permit generation only for this lease |
| BenchmarkActive | One benchmark/qualification session owns policy and host generation | Run its authorized generations serially; no interactive generation |
| RestoreInProgress | Generation stopped/cancelled/completed; per-side cleanup executing | Restore independent sides and verify |
| RestoredVerified | Both sides safely restored and journal terminal state durable | Release host coordinator to Free |
| BlockedUnresolved | Partial restore, external conflict, unknown write or inaccessible recovery state | Persist blocker, release live lock only when blocker is durable; reject every later LocalAI generation |
| AbandonedOwner | OS reports the owning Mutex was abandoned | Acquire as recovery contender; inspect journal; recover only if owner SID is authorized |
| OwnerSidMismatch | Current SID cannot own or restore the recorded transaction | Fail closed; preserve journal; require original owner SID or separately authorized recovery procedure |
| CoordinatorUnavailable | Mutex/ACL/state root unavailable, corrupt or inconsistent | Fail closed before generation; no fallback to workspace-local locks |

Unknown/corrupt state never transitions to Free by timeout or deletion. A lock-file/object's existence alone is not proof of an active owner; live kernel ownership and durable transaction state are distinct facts.

## 9. Residual race and reliability limitation

This architecture serializes LocalAI's own supported processes. It cannot atomically serialize Windows settings against unrelated external utilities or user actions unless those external actors also use the same coordinator, which they do not.

Windows power APIs do not expose one atomic compare-and-swap operation combining active-scheme identity and AC/DC writes. LocalAI can:
- hold a host coordinator that excludes other LocalAI processes;
- validate SID, scheme and values;
- recheck each field immediately before a write;
- read back after writes;
- detect later third-party changes;
- stop generation on detected scheme change;
- preserve third-party values and journal unresolved conflicts.

It cannot honestly promise that an unrelated power utility can never race between a final comparison and a write. The design must document the residual interval and test detection, safe abort, and non-overwrite recovery. A passing test demonstrates handling of controlled injected races, not elimination of every external race.

## 10. Consequences

### Positive

- Enforces one host generation lane across roots, processes and interactive sessions.
- Preserves correct same-workspace transaction ordering.
- Blocks ordinary chat while benchmark policy is applied.
- Provides one host journal discovery/recovery point.
- Makes owner SID, process identity, scheme and policy transaction explicit.
- Keeps benchmark-only settings out of ordinary interactive chat/RPG.
- Separates live ownership from persistent recovery state.

### Costs and constraints

- Requires a shared coordinator object and protected host state location, not a WorkspaceRoot lock.
- Needs explicit SID enrollment/ACL provisioning and safe first-creation semantics.
- Current synchronous mutex owner thread must be preserved.
- Open WebUI/direct-runtime request path must be routed through admission or equivalently proven.
- Cross-SID recovery remains unsupported without a separately authorized procedure.
- External non-LocalAI power utilities remain capable of races that can only be detected and safely handled, not atomically prevented.
- Qwen RustingStrata and KoboldCpp remain distinct runtime adapters under the same host admission policy.

## 11. Required independent QC acceptance matrix

| QC test ID | Challenge | Required result |
|---|---|---|
| ADR-QC-01 | Two roots, same SID, same session compete | One owner only; second cannot read baseline/write policy/start inference |
| ADR-QC-02 | Two roots, same SID, different Windows sessions compete | Same global coordinator; no independent session locks |
| ADR-QC-03 | Two independent processes under same SID compete | One host owner; loser fails/waits per contract |
| ADR-QC-04 | Different SID attempts to access active/stale owner transaction | No adoption or restoration; zero generation; owner-SID blocker visible or access denied |
| ADR-QC-05 | Owner thread/process is terminated during an active benchmark | Abandoned state detected; journal preserved; same SID recovery required |
| ADR-QC-06 | PID is reused by another process | PID plus creation identity prevents false owner match |
| ADR-QC-07 | Journal missing, unreadable, corrupt or write/readback fails | No settings writes and zero generation; state remains blocked |
| ADR-QC-08 | AC external conflict, DC unchanged | AC preserved; DC restoration still attempted and verified; journal remains partial |
| ADR-QC-09 | DC external conflict, AC unchanged | DC preserved; AC restoration still attempted and verified; journal remains partial |
| ADR-QC-10 | Apply AC succeeds and DC write fails | No generation; safe rollback of AC if still owned; record actual field states |
| ADR-QC-11 | Active scheme changes during transaction | Stop next generation; never switch user's active scheme; safe restore by recorded scheme GUID or remain blocked |
| ADR-QC-12 | Third party changes one AC/DC value during run | Changed value not overwritten; unaffected side restored |
| ADR-QC-13 | Third party races a write between compare and mutation | Test demonstrates residual race can be detected where observable; no claim of atomic prevention |
| ADR-QC-14 | Policy percentage, applied value or readback mismatch | Zero generation requests |
| ADR-QC-15 | Ordinary request arrives during active benchmark lease | Rejected/busy; zero ordinary generation request reaches runtime |
| ADR-QC-16 | New benchmark request arrives while unresolved journal exists | Blocked across roots; zero generation |
| ADR-QC-17 | Interactive requests compete without benchmark lease | One generation request at a time |
| ADR-QC-18 | Gateway/Open WebUI direct path attempts bypass | Request is rejected or serialized by the same host admission |
| ADR-QC-19 | Current PowerShell path attempts release from another thread | Contract prevents thread switch or uses approved alternative coordinator |
| ADR-QC-20 | Repeated open/close/crash/recovery loops | No false Free state, leaked ownership or journal deletion |
| ADR-QC-21 | New Global mutex provisioning | Only pre-enrolled owner/SYSTEM principals receive approved rights; createdNew is true and read-back owner/DACL exactly match; no self-enrollment or broad write ACE |
| ADR-QC-22 | Concurrent create/open race | One creator owns provisioning; every opener verifies the existing descriptor before waiting; unexpected ACL means fail closed |
| ADR-QC-23 | Existing object with compatible DACL | OpenExisting uses only Synchronize/Modify/ReadPermissions as needed; actual owner and DACL are inspected and accepted |
| ADR-QC-24 | Existing object with hostile, broad or mismatched DACL | Admission returns blocked/unavailable; no silent SetAccessControl repair, no wait, no generation, no workspace-lock fallback |
| ADR-QC-25 | ProgramData root provisioning and reopen | Verified expected owner, protected inheritance and approved ACEs; reparse/redirect/broad-write conditions fail closed before journal/policy/generation |
| ADR-QC-26 | Mutex release occurs on a different ManagedThreadId | Cross-thread release is not attempted; state is preserved and recovery/blocker handling remains fail-closed |
| ADR-QC-27 | Abandoned mutex observed | Waiting thread owns the mutex; it inspects journal and permits recovery only for the pre-enrolled same SID; foreign SID cannot take over |

## 12. External technical references

- Microsoft, Kernel object namespaces: https://learn.microsoft.com/en-us/windows/desktop/TermServ/kernel-object-namespaces
- Microsoft, .NET Mutexes and abandoned ownership: https://learn.microsoft.com/en-us/dotnet/standard/threading/mutexes
- Microsoft, .NET Framework 4.8 Mutex constructor and MutexSecurity overload: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.-ctor?view=netframework-4.8
- Microsoft, .NET Framework named Mutex OpenExisting and rights: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.openexisting?view=netframework-4.8.1
- Microsoft, Mutex.GetAccessControl: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.getaccesscontrol?view=netframework-4.8.1
- Microsoft, WaitHandleCannotBeOpenedException (named synchronization object not found/incompatible): https://learn.microsoft.com/en-us/dotnet/api/system.threading.waithandlecannotbeopenedexception?view=netframework-4.8
- Microsoft, MutexRights enumeration: https://learn.microsoft.com/en-us/dotnet/api/system.security.accesscontrol.mutexrights?view=netframework-4.8
- Microsoft, Mutex.SetAccessControl (provisioning/maintenance only): https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.setaccesscontrol?view=netframework-4.8.1
- Microsoft, PowerSetActiveScheme (current-user scope): https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powersetactivescheme
- Microsoft, PowerGetActiveScheme: https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powergetactivescheme
- Viable file-lock alternative, Microsoft LockFileEx: https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-lockfileex

## 13. Decisions not made by this ADR

- No cross-SID recovery authority is created.
- No 100% processor ceiling semantics are approved.
- No target OS power setting is read or changed.
- No source implementation or helper replacement is authorized.
- No UI technology is selected.
- No multi-account concurrent LocalAI operation is supported.
- No claim is made that the current target or PR #16 is installed or runtime-qualified.


## 14. PM Decision 2026-12-28-05 — R1 state and request-admission contract

The ADR adopts the product-facing contract detailed in the Engineering Crosswalk §§2.5–2.6 and Route Inventory §11. It does not claim implementation or target validation.

### 14.1 Visible workspace alias

The visible R1 label is **Tools**; its stable internal workspace identity remains **Other**. Existing persisted workspace IDs and source identities are not renamed. Tools is a display alias only, not a sixth workspace.

### 14.2 Action-specific headline state

The HGC/capability facade preserves implementation, availability, permission, qualification, use eligibility, roadmap and functional disposition as independent data. A universal `Ready` flag is not authoritative. For each requested action, derive the headline state with this precedence: Not permitted; Blocked (unknown/unverifiable state, failed integrity/health or durable recovery blocker); Busy (temporary generation-lane exclusion); Disabled; Unavailable/deferred; Setup required; Manual use only; Available. Qualification cannot override permission, Blocked, Busy, Disabled or Setup required. Manual direct chat may remain permitted even when automatic model routing lacks an exact qualified envelope.

### 14.3 Busy and duplicate-safe request lifecycle

Busy rejects before dispatch and is not queued. Preserve the exact unsent payload/hash and require an explicit user retry. `RequestId` remains stable for the same submitted intent and preserved payload; each admission decision has a unique `AdmissionAttemptId`. For HTTP generation, HGC allocates `DispatchId` at actual HTTP transport entry. For process workloads, HGC commits the single `DispatchId` in durable `ResumeAuthorizationCommitted` only after verified `ProcessStartedInJob` and `PreparedContainedWorkload`; that event records one-use authorization, not native API entry or process resumption. Broker separately records `ResumeThreadApiEntered`, `ResumeThreadApiReturned` and `ProcessResumedCount` (incremented only when the returned previous suspend count is exactly 1). Busy has no DispatchId and proves zero generation dispatch/process starts. A dispatch that may have started or has committed process resume authorization but lacks conclusive API/terminal evidence becomes `OutcomeUnknown`; reconcile against that same DispatchId and never blindly resend. Duplicate reconnect/submission for the same RequestId and payload returns/reconciles the recorded outcome. A new process-workload attempt requires read-back-proven no-handoff, resolved prior child state and explicit user retry; HGC authorization or uncertain Broker API entry/return does not permit a second DispatchId.

### 14.4 Open WebUI status

Open WebUI direct-runtime generation remains unsupported/unavailable as a protected LocalAI route until the actual generation request path is proven to pass this HGC or the unsupported direct path is prevented in the supported product configuration and independently verified. Startup wrappers and pre-checks are not admission. AI Assistant direct single-model chat remains a supported first-class route through ordinary HGC InteractiveRequest admission.

## 15. PM Decision 2026-12-28-06 — action eligibility, replay and Open WebUI presentation

### 15.1 Two-stage resolver

The host coordinator does not decide whether a capability is intrinsically supported. Evaluate the requested action first: permission; unknown/integrity/health and durable recovery blockers; implementation/route support; disabled state; known setup prerequisites; and the requested manual-versus-automatic qualification/use eligibility. Only an otherwise executable generation action checks live host admission. An occupied lane returns Busy; intrinsic denial, Blocked, unsupported/unavailable, Disabled, Setup required or Manual use only remains the visible controlling state. A benchmark lease cannot mask a setup, support, permission or qualification problem. Busy only affects generation and does not blanket-block unrelated non-generation actions.

### 15.2 Replay and explicit retry

The same `RequestId + AdmissionAttemptId` replay is idempotently reconciled and cannot create another admission attempt or dispatch. Explicit user Retry after a proven admission rejection creates a new AdmissionAttemptId with the same RequestId and unchanged payload/hash. A changed payload gets a new RequestId. Busy records the admission attempt but has no DispatchId and proves zero actual generation dispatches/process starts. DispatchId is created only for an admitted actual handoff. A possibly-started handoff with lost outcome becomes OutcomeUnknown and is reconciled using the same DispatchId; no resend is allowed without proof of no prior handoff plus explicit user Retry.

### 15.3 Distinct Busy / OutcomeUnknown copy and actions

- Busy says the prompt was **not sent**, preserves the exact prompt in its composer/draft, explains that the host generation lane is occupied, and offers explicit retry after release. It does not expose campaign/lease internals or imply unrelated non-generation work is unavailable.
- OutcomeUnknown says the request **may already have been sent**, that the same DispatchId is being reconciled, and **not to submit it again while unresolved**. It does not offer an ordinary retry action.

### 15.4 Open WebUI application and LocalAI route are separate

The external Open WebUI application may be installed/launchable for its own uses even when its direct-runtime LocalAI integration is unsupported/unverified. UI must represent those as independent status facts. Do not mark the entire external app unavailable because the LocalAI route is unsupported, and do not present an Open WebUI tile/action as protected LocalAI chat while that route lacks actual HGC request-level proof. Explain the unprotected integration and provide the explicit supported **Open AI Assistant** action for LocalAI single-model chat through common HGC `InteractiveRequest` admission. The future actual-transport mediation/effective-prevention gate remains mandatory and requires independent QC proof.

