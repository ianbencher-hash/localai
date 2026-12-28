# QC Engineering Steward Feasibility Review — OM-ORD-014

**Review ID:** QC-ENG-ARCH-005  
**Order:** OM-ORD-014 (Issue #5 comment 8138355822)  
**Controlling authority:** PM Decision 2026-12-28-11, blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`  
**Engineering submission:** OM-ORD-013 feasibility note, Issue #5 comment 8137499017  
**Prior QC:** QC-ENG-ARCH-004, report blob `fe66dc52b1d294bc76effd324419afba817f8d70`  
**Date:** 2026-12-28  
**Disposition:** **PARTIAL** — the feasibility note is a useful and appropriately fail-closed architecture proposal, but does not fully resolve the steward-loss/process-creation recovery proof, adapter-specific cancellation, audit-log sufficiency, child isolation, or the provisioning/key details. The current PR documents also predate PM Decision 11's change from a service-first Steward to a same-user-session Broker hypothesis. No implementation or test is accepted or demonstrated by this review.

## 1. Executive result

QC completed the bounded, read-only static challenge required by OM-ORD-014. The Engineering note describes a viable separation between request/coordinator authority and process-lifecycle authority, sets out the native suspended-create / Job Object / durable-readback / ResumeThread sequence, identifies the Session 0 and child-token constraints, and correctly treats kill-on-close as containment rather than exit proof. It proposes a broad failure matrix and negative-test oracles. These are architecture proposals, not proof that the service, a user-session broker, process isolation, audit recovery, TPM/CNG configuration or any adapter behaves this way on the target.

The material findings are:

1. **The note's process-lifecycle separation is not yet reconciled into the pinned architecture.** Engineering says the current P6 production ProcessFactory is HGC-owned and must move behind a separate Steward boundary. P6 §4.5.2 still makes the production factory an internal HGC/P6-B dependency. A separate process owner is an authority and lifetime change, not a naming adjustment. PM Decision 11 subsequently supersedes the service-first default: Option F deployed initially via Option D, with a same-user-session Runtime/Process Broker as the preferred placement hypothesis. That is not final architecture acceptance or target verification.
2. **Neither deployment placement is validated.** Session 0 service execution offers process lifetime beyond the coordinator, but the CLI/runtime's headless GPU/Vulkan, external model-storage, profile, driver and filesystem compatibility is unknown. A user-session broker better matches the current desktop-session hypothesis but does not automatically survive user logoff or prove child recovery. Ordinary CreateProcessW makes the child use the caller's primary-token security context; service-SID ACLs alone do not isolate a service-launched child from Steward-protected resources.
3. **The suspended process contract is sound at the stated API boundary, but the creation-to-assignment crash gap remains.** PROC_THREAD_ATTRIBUTE_JOB_LIST is a relevant Windows 10 / Server 2016+ candidate. Microsoft documents the attribute and its supported OS versions; published Microsoft guidance describes assignment before the initial thread runs. The public API contract does not specify every outcome if the creator dies while CreateProcessW is still in progress. No target OS/API evidence exists.
4. **Security events 4688/4689 are conditional corroboration, not a stand-alone guaranteed exact-exit witness.** Their documented fields do not contain LocalAI's WorkloadId/ProcessExecutionId or the process creation FILETIME. Event 4688 command-line capture is disabled by default and, when enabled, logs command-line arguments in plaintext. Security-channel access, audit policy, log retention/continuity and exact correlation all remain unverified.
5. **The Steward's own death is not independently tested by P6B-T36.** The six enumerated T36 injections are coordinator-owner-death points. The Engineering note separately describes Steward failure, but the P6 package does not enumerate a distinct Steward-death matrix proving each failure window and the no-exit-proof blocked outcome. Last-handle KILL_ON_JOB_CLOSE destroys the Job Object; it does not leave the next process a handle with which to inspect membership or wait on the child.
6. **No process adapter has a verified graceful-stop contract.** Engineering expressly states that the mapped CLI adapters do not yet define an agreed per-executable stop protocol. The proposed 15-second grace/reconciliation period is not approved. Exact-handle termination is correctly distinguished from API-call success, but descendant and output reconciliation still need an adapter-specific contract. PM Decision 11 says no per-request Stop promise without a tested request-specific cancellation contract and authoritative acknowledgement.
7. **The same-OwnerSid AC/DC restoration boundary is coherent at architecture level.** HGC remains the sole power-policy authority; a Steward/Broker must not gain cross-SID restore rights. Restoration and blocker release are gated on exact child/attempt evidence. This is not target or test evidence.
8. **The SYSTEM bootstrap resolves the earlier owner-creation contradiction in principle, but the pinned matrix still needs reconciliation.** A one-shot LocalSystem bootstrap can create SYSTEM-owned parents and set/read back protected descriptors using the applicable authority. The recurring Provisioner should not receive SeRestorePrivilege or parent WRITE_OWNER. However, the ACL matrix still grants it directory add-file/add-subdirectory rights on protected parent paths while the note also describes pre-created fixed record slots. The matrix and fixed-slot sequence must be made consistent and least-privilege.
9. **The TPM/CNG proposal materially improves anti-rollback but remains partial.** A TPM monotonic counter with pre-written signed double slots can reject ordinary older-sequence replay. A single counter does not independently detect all same-sequence forks; serialized single-writer and previous-hash binding are assumptions. TPM NV availability, access, key ACL and provider-specific sign-only permission are untested.
10. **All negative tests remain proposed and unexecuted.** The current source set also does not demonstrate Open WebUI request-boundary mediation or effective prevention of its direct-runtime path. The future hard gate remains intact.

The outcome is not a refusal and not a finding that Windows cannot support the design. It is a scoped **PARTIAL** because the proposal still has material unclosed lifecycle/security/cancellation conditions. PM retains final architecture acceptance and any next order.

## 2. Exact review identity and method

Repository: `ianbencher-hash/localai`  
PR: [#18](https://github.com/ianbencher-hash/localai/pull/18)  
Branch: `engineering-architecture-slate-2026-12-27`  
Head: `e77ed09c41971d3208715ead26d22c0dda7e1eba`  
Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`  
PR status at receipt and report: **open, draft, unmerged**; exactly five existing Markdown paths.

| Pinned source | Exact blob SHA | Exact document sections examined |
|---|---|---|
| ADR / host-generation and processor policy | `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e` | §§4.3–4.4, 5.2.2–5.2.4, 7–9, 11–15 |
| Capability crosswalk / roadmap | `fa3f45d381713adf980d66b54cd410c170032265` | §§2.5–2.7, 3–4, 5–8 |
| P6-A / P6-B specifications | `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a` | §§2–4, 3.8.1–3.8.2, 4.5.1–4.5.3, 4.10–4.13, 5–11 |
| Qualification route inventory | `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9` | §§1–10.5, 11 |
| Engineering rolling slate | `d7ada571d90752b7e67d478bbc4e3b6a6be0f320` | §§16–18, especially §18 |

The five source documents were independently fetched at the exact PR head during the receipt process. Each returned blob SHA matched the OM-ORD-014 pin. PR metadata and the five changed paths also matched.

**Submission / controlling records**
- PM Decision 11: [Issue #5 comment 8138003573](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138003573), decision blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`.
- PM referral: [Issue #5 comment 8137577465](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137577465).
- OM-ORD-014: [Issue #5 comment 8138355822](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138355822).
- QC receipt: [Issue #5 comment 8138384898](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138384898).
- Engineering OM-ORD-013 feasibility note: [Issue #5 comment 8137499017](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137499017). This is a GitHub comment, not a separate source blob.
- Prior QC-ENG-ARCH-004: [Issue #5 comment 8136332060](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136332060), report blob `fe66dc52b1d294bc76effd324419afba817f8d70`.
- Design OM-ORD-012 context: [Issue #5 comment 8136757191](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136757191).

Method: static reading of the complete Engineering note and the five exact pinned documents; comparison with PM Decisions 09 and 11 and the previous QC/Design findings; focused review of Windows API/audit documentation for the disputed process, job, event-log, token and owner semantics. No harness or target was invoked. No test was executed, no Windows API was called on the target, and no service, broker, process, ACL, TPM, CNG key, power setting or runtime was provisioned or operated.

## 3. Per-area dispositions

| OM-ORD-014 area | Disposition | QC finding |
|---|---|---|
| 1. HGC / ProcessFactory / Steward separation and deployment placement | **PARTIAL** | Typed IPC and one trusted process owner are coherent proposals, but the pinned P6 still owns ProcessFactory inside HGC. Service-first is superseded by PM11's same-user-session Broker hypothesis; no final broker/service selection or implementation exists. |
| 2. Session, identity, child isolation and target compatibility | **PARTIAL** | Service Session 0 and CreateProcessW token semantics are relevant and correctly recognized. AppContainer/restricted-token isolation and GPU/Vulkan/storage/runtime compatibility are unknown; a user-session Broker also has an unresolved logoff/failure boundary. |
| 3. Suspended creation, Job assignment and JOB_LIST | **PARTIAL** | The suspended-create / assign / verify / durable-readback / ResumeThread order is coherent. The standard post-create/pre-assign crash gap remains. JOB_LIST is a supported candidate, not a validated or complete process-creator-death guarantee. |
| 4. Security audit 4688/4689 as exit evidence | **PARTIAL** | Events provide useful PID/image/time/record metadata and exit status, but not LocalAI workload identity or creation FILETIME; correlation and audit continuity are conditional. Command-line auditing creates plaintext privacy exposure. Security-channel read access is unverified. |
| 5. Steward loss, Job destruction and recovery | **PARTIAL** | Fail-closed ChildStateUnknown/BlockedUnresolved is correct. The Job is destroyed on final-handle close; no surviving handle provides next-process Job inspection. P6B-T36 injects coordinator death, not a separate Steward-death lifecycle. |
| 6. Cancellation, termination, process trees and output | **PARTIAL** | StopRequested, TerminateRequested, API return, confirmed exit and terminal evidence are correctly distinguished. No adapter has a verified graceful-stop contract; 15 seconds is only a proposal; descendant/output completion criteria are not yet executable. |
| 7. Same-OwnerSid power restoration | **PASS at architecture boundary** | HGC remains sole AC/DC restoration authority; Steward/Broker receives no cross-SID restore right; unresolved process/evidence state blocks restoration and new generation. No target validation. |
| 8. SYSTEM bootstrap and owner/DACL provisioning | **PARTIAL** | The SYSTEM-bootstrap direction addresses the earlier creator/owner conflict in principle. The pinned matrix still grants directory creation rights to the recurring Provisioner on protected parents, inconsistent with a fixed-slot/pre-created-object model unless explicitly justified and bounded. |
| 9. TPM anti-rollback and CNG key security | **PARTIAL** | TPM high-water counter, double slots, state-hash linkage and CNG descriptor/property readback are useful proposals. Same-sequence fork detection, TPM resource availability, provider-specific sign-only ACL and actual Framework 4.8 behavior remain unproved. |
| 10. Failure matrix and proposed negative-test oracles | **PARTIAL** | The note contains useful unexecuted oracles, but Steward-failure injection is not separate from coordinator-failure T36; the service/session broker logoff cases, audit-read path and adapter cancellation remain unresolved. No test is executed. |

## 4. Detailed findings

### 4.1 HGC, ProcessFactory and process-lifecycle ownership — PARTIAL

Engineering's §3 proposes an Owner-SID HGC Coordinator as the admission/power-journal owner, a separate Host Process Steward as sole production ProcessFactory and exact process/Job/pipe-handle owner, and a child with restricted/AppContainer isolation. §4 requires authenticated local typed IPC, immutable workload identity and an internal allowlist. It correctly rejects a route-supplied executable path, ProcessStartInfo, delegate, process factory or arbitrary process-start action.

The problem is the difference between the proposal and the pinned contract. P6 §4.5.2 explicitly says the production ProcessFactory is constructed/registered once by HGC/P6-B bootstrap and is an internal HGC dependency. The current document set does not specify the source-level ownership transfer, HGC/Broker IPC authority, process-evidence ownership, broker health protocol or complete new failure semantics. This is a material authority/lifetime redesign, not a refactor or component rename. It cannot be treated as already incorporated merely because OM-ORD-013 describes the intended boundary.

The deployment recommendation also changed after the Engineering note was written. PM Decision 11 accepts Option F deployed initially via Option D: persistent local inference servers for interactive generation, separately supervised bounded CLI/process workers for formal workloads, one authoritative HGC/Generation Gateway, and a **same-user-session Runtime/Process Broker as the preferred initial placement hypothesis**. A Windows service becomes conditional, not the default. PM11 expressly says this is architecture direction only, not final acceptance, runtime selection, or implementation authorization. It retains the process ownership, exact identity, containment, descendant, evidence and recovery guarantees for CLI workers.

Therefore:
- The note's Windows service remains a feasibility comparator required by OM-ORD-014, not the current default.
- The same-user-session Broker is the preferred hypothesis, not a proven selection. PM11 says it does not automatically survive user logoff or recover a destroyed Job Object.
- HGC remains the sole admission authority. The Broker cannot become an alternate admission lane or accept hidden queued work.
- The next architecture revision must distinguish UI/request coordinator, HGC/Generation Gateway, Runtime/Process Broker, persistent server processes and bounded CLI workers. The Broker may own process lifecycle, but cannot be given HGC power-restoration, enrollment-signing or arbitrary route authority.
- This OM-ORD-014 review does not approve the Option F/D architecture or the adapter-cancellation addendum.

### 4.2 Session, identity, child isolation and resource compatibility — PARTIAL

Engineering §5.A correctly identifies a Windows service as a separate lifetime domain from a transient HGC process and correctly warns that SCM restart does not preserve old process or Job handles. It also correctly identifies Session 0 isolation and that a normal CreateProcessW child runs in the service caller's security context/session. That makes service-side GPU/Vulkan, external-SSD model access, configuration, profile, working directory, runtime and driver compatibility material—not a detail to assume from service installation success.

Engineering §5.B correctly identifies the more subtle token issue: ordinary CreateProcessW does not create a lower-privilege child principal. A child launched under the Steward's primary token shares the service SID identity used by ACLs. Not inheriting the Job/process/thread handles does not prevent the child from accessing service-SID-protected files or IPC objects. AppContainer through PROC_THREAD_ATTRIBUTE_SECURITY_CAPABILITIES is a plausible candidate while retaining CreateProcessW; the note correctly leaves external storage, Vulkan/GPU driver, filesystem and runtime compatibility unverified. Restricted-token/CreateProcessAsUser is a different launch contract and requires separate PM direction.

PM Decision 11 now prefers the same-user-session Broker hypothesis to avoid making interactive GPU/runtime access depend on an assumed Session 0 arrangement. That does not make session compatibility proven. User logoff is a lifecycle boundary: a user-session broker may terminate or become unavailable while persistent servers or CLI children remain active. The next architecture must specify drain/stop/reconciliation before logoff and test broker termination during each active process state. Where exact exit or attempt status cannot be proven, it remains BlockedUnresolved.

**Disposition rationale:** the security boundaries are reasoned about candidly, but no child token isolation or target resource compatibility is verified. Do not infer support for the HP OMEN / RX 6600M / Vulkan path, the external SSD, or any specific runtime from the proposal.

### 4.3 Suspended creation, Job assignment and PROC_THREAD_ATTRIBUTE_JOB_LIST — PARTIAL

Engineering §§4 and 5.C; P6 §4.5.3; P6B-T30–T36 and T43 define the baseline sequence:

1. Persist and flush ProcessLaunchIntent.
2. Create a dedicated non-breakaway Job Object; set and read back KILL_ON_JOB_CLOSE and no breakaway flags.
3. Call native CreateProcessW(CREATE_SUSPENDED); retain exact process and primary-thread handles and process creation FILETIME.
4. Assign the still-suspended child to the Job Object.
5. Verify exact process membership and Job limits.
6. Durably persist/read back ProcessStartedInJob.
7. Only then enter the native ResumeThread boundary, allocate DispatchId and call ResumeThread once. A prior suspend count exactly equal to 1 is the accepted transition to runnable.

This sequence is internally coherent and protects the workload from running before ordinary assignment/readback completes. System.Diagnostics.Process.Start and unsuspended fallback remain prohibited. The process-workload DispatchId is correctly tied to the ResumeThread boundary, not admission or suspended creation.

The remaining weakness is the creator-death interval during CreateProcessW and before successful Job assignment. Under the two-call sequence, the child may be created suspended but not yet belong to the Job. If the process owner dies there, KILL_ON_JOB_CLOSE cannot contain a process that was never assigned. The note acknowledges this and does not falsely claim otherwise.

Windows documents PROC_THREAD_ATTRIBUTE_JOB_LIST as a list of Job handles to which a child is assigned during process creation, supported on Windows 10 and newer / Windows Server 2016 and newer. Microsoft-published guidance describes assignment before the initial thread is allowed to run. This is a credible candidate to reduce or remove the ordinary post-create/pre-assign interval while retaining CreateProcessW(CREATE_SUSPENDED). However, the API reference does not spell out a complete recovery guarantee if the process creator dies while CreateProcessW itself is still in progress. It also does not replace durable child identity, process-exit evidence, or broker/steward lifetime design.

QC therefore accepts JOB_LIST only as a **candidate for a later exact OS/build-specific contract and fault test**. It must not be described as crash-atomic, already implemented, or proven on the target. The target OS/build check and API exercise were not authorized here.

### 4.4 Security event 4688/4689 exact-exit corroboration — PARTIAL

Engineering §2.5, §5.C, §5.D and §6 proposes Windows Security auditing as a conditional recovery source where a Steward has died and the original process/Job handles are gone. The note correctly treats the log as conditional and requires fail-closed handling when it cannot uniquely prove the child state.

Microsoft's documented 4688 fields include the new process ID and image path, creator process ID/name, subject information, and (on applicable event versions) target subject fields. The process command line is empty by default; enabling the "Include command line in process creation events" policy records process command-line arguments in plaintext. Event 4689 supplies process ID, image path, exit status and subject/logon information. Both event XML records expose event time and EventRecordID metadata.

These fields can assist correlation. They do **not** provide LocalAI's RequestId, AdmissionAttemptId, WorkloadId, ProcessExecutionId or the process creation FILETIME returned from GetProcessTimes. A PID can be reused. A 4689 exit record by itself is insufficient: QC would require a unique, unbroken linkage to the exact 4688 creation record and the recorded intent, matching image, PID, creator/parent, expected security subject/session where available, correct event ordering and intact channel history. A coincidentally matching name/PID or an isolated exit event cannot close the blocker.

There are additional limits:
- Audit Process Creation and Audit Process Termination must be enabled for the required period; changes to audit policy (including 4719) invalidate the corresponding interval.
- A cleared log (1102), full log (1104), event logging shutdown/error (1100/1108), dropped/overwritten records, missing creation or exit records, bookmark/record discontinuity, or ambiguous PID reuse means no exit proof. Audit continuity must be evidenced, not presumed from a readable log.
- The proposed Security-log read path is a modern Windows Event Log/EvtQuery route plus a read-only service-SID permission. Microsoft documents EvtQuery as the Windows Event Log query mechanism and exposes read/write/clear rights for event channels. Separately, the legacy Event Logging API security page warns that Security-log reading through that older API requires SeSecurityPrivilege. The note must pin the exact modern API and channel-access descriptor semantics; it must not grant SeSecurityPrivilege to the Broker/Steward as a shortcut. Actual read-only access without clear/manage-audit rights is target-unverified.
- Enabling 4688 command-line capture can expose plaintext arguments for every process to Security-log readers. Do not put passwords, key material, bearer tokens or user secrets in command lines. Prefer non-secret argument identity/hash and protected secret references; if command-line audit is used, document the privacy impact and tightly restrict readers.
- The 4688 creator process identity in the record is useful but does not alone prove the expected LocalAI parent instance; exact PID plus parent creation identity and the LocalAI intent linkage still matter.

**Oracle:** any missing event, disabled subcategory, policy change, clear/full/shutdown/error, untrusted retention interval, no read access, ambiguous PID/image/subject/creator/time pairing, or inability to exclude PID reuse must produce no recovered-exit claim and remain ChildStateUnknown/BlockedUnresolved. Do not treat audit events as an unconditional replacement for a surviving exact process handle.

### 4.5 Steward loss, Job destruction and recovery — PARTIAL

The Engineering note is correct that KILL_ON_JOB_CLOSE is an emergency containment action, not proof of exit. Microsoft documents that when the final Job Object handle closes with this limit set, Windows terminates associated processes and then destroys the Job Object. Only named Job Objects can be opened by name; a Job destroyed on last-handle close cannot be reopened by a later Steward. The pinned P6 contract has a sole production Job Object handle owned by its process factory and gives no surviving handle to HGC or another recovery authority.

The note acknowledges:
- a Steward can fail after assigning a child but before ProcessStartedInJob is durable;
- an unassigned child may survive the Job close in the creation-to-assignment gap;
- a restarted Steward has new handles and cannot query the destroyed old Job;
- only uniquely verified independent exit evidence may allow recovery; otherwise keep BlockedUnresolved.

This is the correct conservative policy. But the recovery path is not complete as an automatic procedure: the next process cannot inspect the destroyed Job, and an audit record may be unavailable or insufficient. That availability cost may be an explicitly accepted R1 trade-off, but the release decision must state it plainly.

A second gap is test coverage. P6B-T36 identifies six **coordinator-owner-death** injection points (after intent; after suspended creation; after assignment; after ProcessStartedInJob; after ResumeThread; after child exit but before terminal commit). Engineering's note additionally lists Steward failure, Steward restart and the process-creation/assignment gap, but there is no separate P6B-T36 or equivalent enumerated **Steward-process-death** sequence asserting the effects of last-handle close, destroyed Job, absent process/thread handles, audit recovery and permanent/unresolved blocker outcomes. The coordinator can die while Steward survives; those tests do not prove the Steward can die safely. The distinction must be preserved.

PM Decision 11 shifts the preferred lifecycle owner to a same-user-session Broker hypothesis. Its failure and user-logoff cases are not covered merely by reusing the service-Steward coordinator-loss table. The next architecture must separately inject Broker crash, forced termination, session logoff/shutdown, service/broker restart and process/pipe/descendant survival. If exact child exit and attempt reconciliation cannot be proven, no AC/DC restore and no new generation.

### 4.6 Cancellation, termination and process-tree/output reconciliation — PARTIAL

Engineering §5.D usefully distinguishes containment; StopRequested; TerminateRequested; termination API return; process-signaled/exit observed; exit status/time; output and streams; terminal InterruptedOwnerDeath evidence; and only then same-SID restore. It also correctly states that TerminateProcess and TerminateJobObject success do not themselves prove that all processes exited. Exact retained process handles or verified Job membership are required; name/PID-only termination is prohibited.

The remaining operational contract is missing:
- The note states that current Qwen35Inference/PolyStrata and RustingStrata CLI workloads do not yet have a defined, tested per-executable cooperative shutdown protocol. CTRL_BREAK, console events, stdin commands, RPC or adapter hooks cannot be assumed.
- The 15-second grace/reconciliation interval is expressly a candidate proposal, not an approved setting. It cannot appear as a guaranteed Stop response, an accepted product timeout or a universal shutdown promise.
- A stop acknowledgement must be adapter-specific and tied to the exact RequestId + AdmissionAttemptId + DispatchId. It must be followed by authoritative proof that that request stopped; a disconnected HTTP stream, a UI event, model unload or a generic server signal is not enough.
- A Job may contain descendants. Root-process exit or a completion-port message alone is not a complete process-tree/output proof. The adapter must either prove it is single-process/no-descendants or define exact descendant identities, exit evidence, remaining-active-member check, stdout/stderr drain and output digest/unavailable markers.
- No test demonstrates a graceful stop or exact cancellation for any adapter.

PM Decision 11 makes the distinctions normative:
- **Cancel this request:** exact request-specific authenticated typed cancellation, bound to RequestId, AdmissionAttemptId and DispatchId; only return CancelConfirmed after verified stop.
- **Unload model:** release GPU/RAM/KV state after active work drains; it is not request cancellation and does not stop the listener.
- **Stop server/runtime:** reject new work, resolve or explicitly cancel active requests, persist interrupted evidence, stop the exact server and confirm exit.
- **Forced child termination:** a separate last-resort process lifecycle outcome; it is not a successful model response or a graceful cancellation.
- No runtime may advertise reliable per-request Stop without a tested adapter-specific contract and authoritative acknowledgement. Where unavailable, UI remains CancelPending/OutcomeUnknown or offers whole-server shutdown with an explicit warning that all server work is affected.

The adapter-cancellation addendum is **intake only, not an order**. QC therefore does not review or approve a specific adapter-cancellation implementation here. It records that cancellation is not established by OM-ORD-013 and that further adapter-specific feasibility work requires a separate bounded PM/OM order after this report.

### 4.7 Same-OwnerSid AC/DC restoration — PASS at architecture boundary

Engineering §5.E separates the HGC power journal from the process-evidence ledger and the enrollment trust store. HGC running as the originally authorized OwnerSid remains the only actor that may restore that owner's AC/DC values, independently, with compare-before-restore and durable readback. The Steward's process-lifecycle role gives it no power API, cross-SID restore, HGC journal owner or replace authority. If the original owner is unavailable/logged off, the host remains blocked rather than inventing a SYSTEM, administrator, Steward or other-user override.

This respects the PM owner-SID boundary and PM Decision 11's requirement that the Broker not acquire power-restoration authority. No implementation, descriptor, or actual power operation was examined; PASS means the architecture boundary is internally coherent only.

### 4.8 SYSTEM bootstrap and parent/child ACL sequence — PARTIAL

The prior QC-ENG-ARCH-004 finding was that the matrix required SYSTEM ownership of ProgramData parents but granted creation rights to a non-SYSTEM `NT SERVICE\\LocalAIEnrollmentProvisioner` without WRITE_OWNER or SeRestorePrivilege. Engineering now proposes a one-shot LocalSystem bootstrap to create the fixed ProgramData parent directories with SYSTEM as their creator-token owner, set the final child owner/DACL where required using an applicable verified authority, and read back the full descriptor. The ordinary Provisioner is not granted SeRestorePrivilege, SeTakeOwnershipPrivilege or parent WRITE_OWNER. That is a valid correction direction under the Windows owner rules; it is not target proof.

However, the pinned ADR §5.2.2.1 / P6 §3.8.1 matrix still gives the recurring Provisioner FILE_ADD_FILE / FILE_ADD_SUBDIRECTORY on protected LocalAI / Coordination parent directories. The note's proposed fixed-slot strategy says SYSTEM bootstrap creates the parent tree and pre-creates two enrollment slots A/B, while the Provisioner writes only the inactive pre-created slot. The matrix does not yet explain why the recurring Provisioner still needs general directory creation rights, nor does it fully reconcile the rights for each parent, enrollment directory, fixed record slot and CNG key object with the actual write/replace sequence.

Required documentation correction before implementation:
- Show the one-shot SYSTEM bootstrap token, exact parent/child creation sequence, owner assignment authority and descriptor readback for each object.
- Keep SYSTEM-owned parents SYSTEM-owned; do not have the ordinary Provisioner create objects that are required to be SYSTEM-owned.
- Remove or justify the Provisioner's general FILE_ADD_FILE / FILE_ADD_SUBDIRECTORY parent grants. Fixed-slot write should not silently imply general create/delete/rename or parent DACL rights.
- Specify the security descriptor and owner for both fixed slots, the temporary/pending record protocol, interrupted-write handling and old-slot retention.
- Include the persistent CNG key object owner/DACL and provider descriptor readback in the same security inventory.
- Test denied parent creation, unauthorized owner/DACL changes, inherited broad ACE, reparse/redirect path, malformed SID, descriptor mismatch and any absent required privilege. No automatic privilege broadening or ACL self-repair.

### 4.9 TPM anti-rollback and CNG key-object security — PARTIAL

Engineering §5.G proposes a TPM 2.0 NV monotonic counter outside the replaceable file trust domain; signed state at sequence n; two pre-created record slots; signing and readback of n+1 before TPM2_NV_Increment; exact counter/manifest match at startup; explicit crash recovery after increment; and fail-closed response to missing, cleared, redefined, unreadable or mismatched TPM state. This is materially stronger than a revision number stored only in the signed record.

Remaining limitations:
- A single monotonic counter prevents acceptance of an older sequence below the current high-water value. It does not, by itself, distinguish two competing signed state forks at the same sequence. The note acknowledges this and relies on a serialized sole Provisioner writer, one transition per sequence and previous-state-hash linkage. Those are assumptions requiring a concurrency/rollback fault test and durable anti-fork decision. A second NV extend/index is a possible enhancement, not a guaranteed PC TPM resource.
- Target TPM NV space/index availability, authorization values, hierarchy state, TBS access, increment behavior, reset/clear detection and supported OS/provider behavior are unknown. No TPM operation was performed.
- The Microsoft Software KSP CNG key proposal includes owner/DACL readback, security-descriptor support property, signing-only usage and zero private export flags. However, the note itself says it cannot name the exact minimum access mask that permits Provisioner signing while denying key-object/DACL/owner mutation. That restraint is correct; a guessed mask or GenericAll fallback would not be acceptable.
- The design must define how the signed service decides what content it is authorized to sign. Restricting the CNG key operation to the Provisioner process is not alone proof that untrusted callers cannot ask it to sign arbitrary enrollment/trust-state content. The typed provisioning authorization, allowed state transitions, approval/source of new key IDs/revocations and audit evidence need an explicit oracle.
- Framework 4.8/CNG interop, Microsoft Software KSP property readback after close/reopen, true non-exportability, unauthorized caller use, interrupted key rotation and loss/compromise recovery are all untested.

**Required negative outcomes:** old/revoked-key replay; counter rollback/mismatch; same-sequence fork; interrupted pending-slot write; crash before/after increment; TPM missing/unavailable/full/cleared/redefined; CNG descriptor unsupported; wrong owner/DACL; unauthorized sign request; write/owner/descriptor mutation; private export; key loss and rotation interruption. Any unprovable state blocks admission; no software sequence or automatic key recreation fallback.

## 5. Proposed negative-test oracles — ALL UNEXECUTED

These are QC recommendations for later authorized test design, not an instruction to create or run a harness. Every line below is **PROPOSED / UNEXECUTED**.

| Test family | Injection / challenge | Required oracle |
|---|---|---|
| HGC / Broker / Steward authority | Route caller supplies factory, delegate, executable path, process-start info, fake SID, duplicate Broker or stale/unhealthy instance | Reject before process or generation boundary; actual IPC peer token and service/session identity determine authority; HGC alone admits generation; no alternate route. |
| Service vs user-session deployment | Service Session 0; user-session Broker; wrong session/token; no profile/storage/GPU/Vulkan access; Broker killed/logged off/restarted | No admission until exact identity/session and resources pass. User logoff drains/reconciles or leaves a host-wide blocker. Restart cannot claim old handles. |
| Child isolation / handle inheritance | Child attempts access to Steward/Broker ledger, key, TPM auth, control pipe, Job/process/thread handles or secrets | Access denied; only explicit pipe handles cross process boundary. AppContainer or other approved boundary retains only necessary model/config/GPU resources; otherwise route remains blocked. |
| Suspended creation | ProcessLaunchIntent flush failure; CreateProcessW failure; suspended creation succeeds; Job create/limit/assign/readback failures; ProcessStartedInJob write/readback failure | No resume before durable verified membership. Pre-creation failure: ProcessStartCount=0. Post-creation failure: zero ResumeThread, exact-child termination/signaled exit or BlockedUnresolved; no unsuspended fallback. |
| JOB_LIST | Supported/unsupported OS; invalid Job handle/limit; listed Job assignment; caller failure during CreateProcessW; creator terminated before API return | Verify documented assignment-before-initial-thread behavior on the exact supported build. Never infer API-call crash atomicity. If child identity/containment/exit cannot be established, BlockedUnresolved. |
| Coordinator death | Inject each existing P6B-T36 coordinator-owner crash window | Preserve same RequestId/AttemptId/DispatchId semantics; reconcile exact child and terminal evidence; no restore/new generation until proven exit and same-OwnerSid restore. |
| Steward/Broker death | Separate crashes at ProcessLaunchIntent, during/after CreateProcessW, before/after Job assignment, before/after ProcessStartedInJob, before/after ResumeThread, while active, during output drain, after child exit before terminal journal; forced stop, restart and logoff | Explicitly record whether exact handles survive. Kill-on-close is containment only. Destroyed Job cannot be reopened. Missing exact exit or audit proof means ChildStateUnknown/BlockedUnresolved; no restore/new generation. |
| Audit evidence | Audit subcategory disabled; 4719 policy change; 1100 service shutdown; 1102 clear; 1104 full; 1108 logging error; overwrite/retention gap; missing 4688/4689; PID reuse; wrong image/creator/subject; event order ambiguous | Reject audit proof and remain blocked. Must prove continuous interval and exact creation/exit pairing. No name/PID-only correlation. |
| Audit access/privacy | EvtQuery under intended service SID with read but no write/clear/manage-audit right; legacy API path; command-line auditing disabled/enabled with synthetic non-secret args | Exact supported API/channel descriptor works read-only without broad audit privilege; no sensitive arguments exposed; inability to read or verify descriptor means audit recovery unavailable and blocker retained. |
| Cancellation | Exact request cancellation with valid/invalid RequestId, AdmissionAttemptId, DispatchId, adapter stop support, repeated cancel, disconnect and late response | CancelPending/OutcomeUnknown until the exact request is proven stopped. CancelConfirmed only after adapter-specific authoritative acknowledgement plus reconciled terminal request state. No blind retry. |
| Termination / process tree | API reports success but process not yet signaled; descendants alive; pipe writers open; output incomplete; Job active-process count nonzero; output digest unavailable | Keep TerminateRequested/ExitUnverified distinct; wait on exact handles and reconcile every descendant/stream or remain blocked. Cleanup kill is not successful generation. |
| Server lifecycle | Persistent HTTP server active request; request cancellation; model unload; whole-server shutdown; multiple outstanding streams | Prove separate transitions: cancel exact request, unload only after active work drains, shutdown rejects new work and confirms exact server exit. No per-request Stop from a disconnected stream or unload response. |
| Same-OwnerSid restore | Steward/Broker/foreign SID attempts AC/DC restore; owner logs off; AC conflict with DC safe or converse | Reject cross-SID restore; independently restore only the unaffected side through original OwnerSid; unresolved owner/child state keeps host blocked. |
| SYSTEM bootstrap / ACL | Bootstrap lacks required owner authority; Provisioner attempts parent add/owner/DACL rights; inherited broad ACE; reparse path; wrong owner; fixed-slot interruption | Exact token, object owner, protected DACL and inheritance readback; routine Provisioner cannot create general parent children or modify owner/DACL; bootstrap fails closed on mismatch. |
| TPM / CNG | Same-sequence fork; old manifest/key replay; pending slot with counter n/n+1; missing/cleared/full TPM; CNG provider/descriptor mismatch; unauthorized sign; export; interrupted rotation | No fallback to a software counter or broad ACL; exact signed state/counter/provider contract or blocked re-enrollment. |
| No-bypass / route completeness | Open WebUI direct runtime, direct loopback API, nested adapter, retry/resume, alternate server/CLI route | Actual requests enter HGC or the unsupported route is effectively prevented; measure at actual request/process boundary. Startup wrappers and documentation alone do not pass. |

## 6. Document coherence and PM Decision 11 relationship

The five PR #18 documents predate PM Decision 11 and retain the HGC/P6-owned ProcessFactory contract; they do not encode the later HGC / Runtime-Process Broker / persistent-server separation. The service-Steward deployment proposal appears in the OM-ORD-013 Engineering note, not as a selected component in the pinned PR documents. The pinned text remains valid evidence of what OM-ORD-014 challenged; it must not be silently rewritten or described as incorporating PM Decision 11.

Specific control points:
- ADR §4.3 requires common request ingress and says a script-level wrapper is insufficient where Open WebUI can call a runtime directly.
- P6 §4.5.2 keeps production ProcessFactory inside HGC/P6-B; §4.5.3 specifies the owner-death protocol; §4.12/T36 is a coordinator-owner failure suite.
- Route Inventory §§2–6 and §10 enumerate repository GT/IR/NR routes and note external Open WebUI is not source-inspected. This is a constrained repository scan, not complete proof against all direct clients or local scripts.
- Crosswalk §§2.5–2.7 correctly specify Stage 1 before Busy, stable RequestId/new AdmissionAttemptId on explicit retry, actual-boundary DispatchId, no hidden queue, and Open WebUI unsupported/unverified until mediation/prevention is proven.
- Engineering slate §18.8 was the post-OM-ORD-009 handoff checkpoint; it is now superseded by the later OM-ORD-014 receipt/report and PM Decision 11 records. It remains an accurate historical snapshot, not the current next action.

PM Decision 11 explicitly:
- supersedes PM Decision 09's service-Steward default;
- selects F via D as the next architecture-refinement direction;
- prefers a same-user-session Runtime/Process Broker as the initial placement hypothesis, not a verified choice;
- preserves bounded CLI process lifetime/identity/containment/recovery requirements;
- makes user logoff an explicit lifecycle boundary;
- preserves HGC sole admission and same-OwnerSid power restore;
- distinguishes request cancellation, model unload and server shutdown;
- prohibits reliable per-request Stop without tested adapter cancellation and authoritative acknowledgement;
- leaves adapter-cancellation addendum intake-only / not yet an order under the user's current assignment;
- requires a targeted QC review of the next revised architecture after submission.

This review does not approve PM Decision 11's architecture direction as final; it records the effects that Decision 11 has on interpreting the older service-first Engineering note.

## 7. Prior QC findings — disposition

| QC-ENG-ARCH-004 finding | OM-ORD-013 response | QC-ENG-ARCH-005 assessment |
|---|---|---|
| Job Object sole-handle / next-coordinator recovery gap | Adds long-lived Steward plus conditional audit log recovery | **PARTIAL remains.** Steward itself may die; Job destroyed on last-handle close; audit is conditional; no separate Steward-death T36. |
| SYSTEM-owned parent created by non-SYSTEM Provisioner | Adds one-shot LocalSystem bootstrap | **Directionally resolved, not fully closed.** Parent-add rights and fixed-slot matrix still need reconciliation; no target readback. |
| Signed sequence lacks independent rollback floor | Adds TPM NV monotonic counter and two-slot transition protocol | **Improved / PARTIAL.** Ordinary old-sequence replay addressed in proposal; same-sequence fork and target TPM/CNG semantics unverified. |
| CNG private key object ACL/provider details | Adds descriptor support/property/owner/DACL/readback/usage/export requirements | **PARTIAL remains.** Actual minimum KSP sign-use access mask and authorized signer-request policy unproved. |
| Open WebUI actual request boundary | No target/runtime integration proof | **NOT DEMONSTRATED.** Retains future hard gate. |

## 8. Overall QC disposition and remaining gates

**Overall: PARTIAL.**

The note provides enough detail to make the next architecture refinement evidence-led. It does not provide enough proof to accept a service Steward or same-user-session Broker implementation, to claim recovery after the process owner itself dies, to promise request cancellation, or to approve the TPM/CNG/ACL setup.

The following remain gates, not implementation tasks issued by this QC report:
1. PM/OM decides the next bounded source-correction/review work after QC receipt/report.
2. The next architecture must explicitly align HGC, Generation Gateway, persistent servers, bounded CLI workers and the Runtime/Process Broker; it must show who owns every process handle and every request cancellation boundary.
3. Decide and document the tolerated availability case when Broker/Steward death or user logoff leaves no exact exit observer. The safe outcome remains BlockedUnresolved.
4. Define per-executable cancellation/stop contracts before advertising per-request Stop; adapter addendum work requires its own order.
5. Complete the process-creator-death / JOB_LIST and separate Steward/Broker death matrix.
6. Define a verifiable exact Security-log read/integrity/correlation contract or reject audit records as exit proof.
7. Reconcile SYSTEM bootstrap, fixed slots, parent ACEs, CNG key owner/DACL/signing policy and TPM transition assumptions.
8. Preserve no-bypass request-boundary enforcement, no hidden queue, and the Open WebUI hard gate.
9. Any later target or API validation requires separate PM authorization.

**Evidence boundary:** this is independent static/document and public-API-documentation review only. No negative oracle was executed. No source code, test harness, test, target process, Windows API, security descriptor, service, broker, Job Object, audit policy, power setting, model, runtime, API request, inference, benchmark, queue, campaign, RAG corpus/index, or `E:\\RAG` was touched. The 72-job prepared campaign remains untouched. PR #18 remains open, draft and unmerged. PM final architecture acceptance and all implementation/test/target authorizations remain withheld.

## 9. Technical references

**Windows process, Job Object and token APIs**
- [CreateProcessW](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw)
- [UpdateProcThreadAttribute / PROC_THREAD_ATTRIBUTE_JOB_LIST and SECURITY_CAPABILITIES](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-updateprocthreadattribute)
- [Windows Job Objects, KILL_ON_JOB_CLOSE and named Job reopening](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects)
- [Microsoft guidance on PROC_THREAD_ATTRIBUTE_JOB_LIST ordering](https://learn.microsoft.com/en-us/answers/questions/6066036/documented-job-list-guarantees-when-the-createproc)
- [CreateProcessW and caller-token security context](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw)
- [Windows service Session 0 changes](https://learn.microsoft.com/en-us/windows/win32/services/service-changes-for-windows-vista)

**Security auditing and event-log access**
- [Event 4688 — process created](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4688)
- [Event 4689 — process exited](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4689)
- [Audit Process Creation](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/audit-process-creation)
- [Command-line process auditing and plaintext privacy implications](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/component-updates/command-line-process-auditing)
- [Windows Event Log EvtQuery](https://learn.microsoft.com/en-us/windows/win32/wes/querying-for-events)
- [Event-log SDDL Read/Write/Clear rights](https://learn.microsoft.com/en-us/troubleshoot/windows-server/group-policy/set-event-log-security-locally-or-via-group-policy)
- [Legacy Event Logging API Security warning](https://learn.microsoft.com/en-us/windows/win32/eventlog/event-logging-security)
- [Event 1100 — event logging service shutdown](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/other-events)
- [Event 1102 — audit log cleared](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-1102)
- [Event 1104 — Security log full](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-1104)
- [Event 1108 — event logging service error](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-1108)

**Windows security descriptors / owner**
- [Owner of a new object](https://learn.microsoft.com/en-us/windows/win32/secauthz/owner-of-a-new-object)
- [SetNamedSecurityInfoW owner/DACL requirements](https://learn.microsoft.com/en-us/windows/win32/api/aclapi/nf-aclapi-setnamedsecurityinfow)

**Authorization and architecture**
- [PM Decision 11](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138003573)
- [Engineering OM-ORD-013 feasibility note](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137499017)
- [OM-ORD-014](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138355822)
- [QC-ENG-ARCH-004](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136332060)

---

**QC report complete.** Findings are reported to PM at Issue #5. This report does not request an Engineering correction by itself. A subsequent adapter-cancellation assessment or revised-architecture review requires separate PM/OM direction.
