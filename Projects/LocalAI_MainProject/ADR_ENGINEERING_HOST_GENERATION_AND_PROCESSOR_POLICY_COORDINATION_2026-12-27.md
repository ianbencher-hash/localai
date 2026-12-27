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
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutexacl.create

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

## 12. External technical references

- Microsoft, Kernel object namespaces: https://learn.microsoft.com/en-us/windows/desktop/TermServ/kernel-object-namespaces
- Microsoft, .NET Mutexes and abandoned ownership: https://learn.microsoft.com/en-us/dotnet/standard/threading/mutexes
- Microsoft, MutexAcl.Create and explicit MutexSecurity: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutexacl.create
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
