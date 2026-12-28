# PM intake review — Engineering OM-ORD-013 Host Process Steward feasibility note

**Document ID:** PM-REVIEW-2026-12-28-02  
**Date:** 2026-12-28  
**Status:** Engineering feasibility note received; PM intake assessed; independent QC challenge directed through OM  
**Controlling authority:** PM Decision 2026-12-28-09, blob `40dcd6e74f34fa14c640c7e43821e7b28da4188a`

## 1. Intake disposition

Engineering's OM-ORD-013 feasibility note is received at Issue #5 comment [8137499017](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137499017). Engineering receipt of OM-ORD-013 is [comment 8137052005](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137052005). The note reports **PARTIAL overall**.

PM accepts the note as a coherent read-only feasibility submission and its limitations as appropriately disclosed. PM does **not** accept it as final architecture acceptance, target feasibility proof, or authorization to edit PR #18.

The note supports PM Decision 09's Model A direction for ordinary HGC coordinator loss, subject to substantial unresolved issues:
- the current HGC-owned ProcessFactory must move to a separate long-lived Steward service;
- the service/child security boundary is not solved by non-inherited handles, because a child created by ordinary CreateProcessW runs in the caller's primary-token security context;
- Session 0 runtime, GPU/Vulkan, model-storage and external-volume compatibility are unverified;
- steward failure, especially in the CreateProcessW-to-Job-assignment interval, can still leave an unresolved child;
- Security audit 4688/4689 is conditional OS evidence, not universal or guaranteed exact exit proof;
- process-adapter graceful-stop/cancellation contracts and descendant handling are missing;
- SYSTEM bootstrap, TPM anti-rollback and CNG key-object controls remain proposals requiring QC challenge and target validation.

Model A remains selected. Model B remains rejected. Model C remains deferred and is not being silently introduced. The conditional use of native Windows Security audit events is an OS evidence source, not a second LocalAI-managed witness service and not an automatic promotion of Model C. When the source is incomplete or ambiguous, the accepted BlockedUnresolved hold remains mandatory.

## 2. Exact source and report pins

### 2.1 Engineering feasibility note

- Engineering report: Issue #5 comment [8137499017](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137499017).
- Engineering receipt: Issue #5 comment [8137052005](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137052005).
- The report is a GitHub issue comment, not a standalone Markdown file/blob. Its immutable handoff locator is the exact comment ID and URL above. OM must fetch the full comment body and record its identity in OM-ORD-014; do not invent a report blob SHA.

### 2.2 PR #18 source revision

PM independently re-fetched PR metadata, changed-file paths and all five files. PR #18 remains open, draft and unmerged at:
- Branch: `engineering-architecture-slate-2026-12-27`
- Head: `e77ed09c41971d3208715ead26d22c0dda7e1eba`
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`
- Exactly the five existing Markdown documents; no code/config/test-harness files.

All five exact source blobs re-fetched and matched:

| Artifact | Path | Blob |
|---|---|---|
| Host-generation / processor-policy ADR | `Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e` |
| Capability crosswalk / roadmap | `Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `fa3f45d381713adf980d66b54cd410c170032265` |
| P6-A / P6-B specification | `Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a` |
| Qualification route inventory | `Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9` |
| Engineering rolling slate | `Projects/LocalAI_MainProject/ENGINEERING_ROLLING_SLATE.md` | `d7ada571d90752b7e67d478bbc4e3b6a6be0f320` |

Prior reviews:
- QC-ENG-ARCH-004 / OM-ORD-010: PARTIAL, Issue #5 comment 8136332060; report blob `fe66dc52b1d294bc76effd324419afba817f8d70`.
- Design OM-ORD-012: recommendation, Issue #5 comment 8136757191.
- PM Decision 09: [Issue #5 comment 8136839526](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8136839526).

## 3. PM assessment of substantive feasibility claims

### 3.1 Host Process Steward is a material architecture boundary change

The recommendation is not merely renaming ProcessFactory. The current P6 architecture places the production ProcessFactory in HGC; Model A requires a separately running, long-lived process-lifecycle authority that owns the Job Object, exact process/thread handles, output streams and exit observation.

Engineering's Windows-service proposal is a plausible way to outlive an ordinary HGC coordinator process. It adds service installation, token, service-SID, health, restart, upgrade and shutdown responsibilities. A restart does not recover old handles. The new instance must enter recovery-only mode until it obtains trusted evidence.

PM agrees this must be treated as a material architecture correction, not a local implementation substitution. It cannot be authorized by this intake review.

### 3.2 Child-token isolation is a primary unresolved security gate

Engineering correctly identifies that ordinary CreateProcessW launches the child in the caller's primary-token security context. Thus if the Steward service SID is granted access to a private ledger or service-only resource, a normally created child with that same service SID may inherit the same access. Non-inherited kernel handles do not remove the shared token ACL access.

AppContainer is only a candidate; model files, external storage, Vulkan/GPU drivers and runtime dependencies have not been verified under that boundary. CreateProcessAsUser/restricted-token paths would change the approved launch architecture and cannot be adopted without a new PM decision.

QC must challenge whether the AppContainer proposal is actually sufficient and whether its resource/GPU compatibility can be established without broad access. If no viable isolation boundary is shown, the process-workload path is not ready for source acceptance.

### 3.3 Session 0 / runtime / GPU compatibility remains unknown

A service-hosted child under ordinary CreateProcessW runs in the service's security context/session. Engineering has not verified that GT-08/GT-09 can run headlessly in Session 0 with access to required binaries, model files, external storage, Vulkan/GPU devices and drivers.

This is not a minor installation check. It may determine whether the selected service deployment can support the target workloads. The note appropriately records it as unknown; no claim of runtime compatibility is accepted.

QC should challenge the evidence/design plan for this gate. Target validation remains a later, separately authorized activity. The feasibility note alone does not authorize inspection or operation of the user's workstation.

### 3.4 Steward failure and creation-to-assignment window

The report correctly distinguishes HGC coordinator loss (Steward still alive with exact handles) from Steward loss (old handles disappear). It identifies a particularly serious gap: a child created suspended but not yet assigned to the Job is not protected by Job close. A surviving named Job Object is not assumed; the Job may be destroyed after last-handle closure.

`PROC_THREAD_ATTRIBUTE_JOB_LIST` is proposed as a possible way to associate the child with a Job during creation. The note does not claim it is crash-atomic or proven on the target. QC must challenge:
- exact documented semantics, supported Windows versions and Framework/native integration;
- failure and crash behavior while CreateProcessW is in progress;
- whether it actually removes or merely narrows the uncontained-child interval;
- whether any residual case must remain BlockedUnresolved.

The accepted R1 trade-off remains: if the steward fails and no independent trusted evidence proves exact child exit, no policy restore and no new generation.

### 3.5 Windows Security events 4688/4689 are conditional corroboration, not a universal witness

Engineering's proposal is sensible as a candidate OS evidence source, but only under strict conditions. Microsoft documents that 4688 records process creation with NewProcessId, image name, creator information and a command-line field that is empty by default unless separately enabled. Event 4689 records process exit with ProcessId, ProcessName and exit status. Neither includes LocalAI's RequestId/DispatchId/WorkloadId/AttemptId or an OS process-creation FILETIME. Therefore, the pair requires a defensible correlation method and a provably continuous audit interval, including PID reuse exclusion and log integrity. See Microsoft documentation: [4688](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4688), [4689](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4689), [Audit Process Creation](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/audit-process-creation), and [Audit Process Termination](https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/audit-process-termination).

The proposal must not assume:
- process auditing was enabled before launch;
- the relevant 4688 and 4689 records are retained and readable;
- no policy change, log clear, log full, event-log service interruption or rollover occurred;
- PID/image correlation uniquely identifies the same process instance;
- command-line logging is enabled (it is off by default) or is acceptable from a privacy/secrets standpoint;
- a successful process-termination API call is proof of signaled exit.

Security-log read-only access through Windows Event Log APIs and a service-SID Read ACE, without granting SeSecurityPrivilege, remains a candidate. The documented Event Logging API security warning concerns the older Event Logging API; the newer Windows Event Log infrastructure is the appropriate area to validate. The Security log's read/clear/write permissions are configurable, with write reserved to LSA/authorized audit administration; exact service-SID access must be checked against the target API and policy. See [Microsoft Event Logging Security](https://learn.microsoft.com/en-us/windows/win32/eventlog/event-logging-security) and [event-log security descriptors](https://learn.microsoft.com/en-us/troubleshoot/windows-server/group-policy/set-event-log-security-locally-or-via-group-policy).

QC must independently decide which exact 4688/4689 correlation and continuity conditions can constitute positive proof, what evidence proves the interval was intact, and which cases must remain blocked. The absence of 4689, a missing PID, a cleared/rolled log or a missing event is never positive proof of exit.

This Windows OS log is not a second LocalAI witness service and does not promote Model C. It is a conditional evidence channel. If it fails its gates, Model A's fail-closed hold applies.

### 3.6 Ctrl+C and user cancellation

**Model C does not mean Ctrl+C disappears.** A second exit witness would observe process lifecycle and exit evidence; it is not the cancellation path.

However, Model A's separate Windows-service boundary changes how cancellation must be delivered. Windows documents that Ctrl+C/Ctrl+Break signals are delivered to console processes attached to the same console; detached processes are not affected. Services run in Session 0, isolated from interactive user sessions, and cannot directly communicate with an interactive application's window/message loop. Ordinary CreateProcessW also creates the child under the service caller's primary token. Sources: [Microsoft Ctrl+C/Ctrl+Break signals](https://learn.microsoft.com/en-us/windows/console/ctrl-c-and-ctrl-break-signals), [Session 0 isolation](https://learn.microsoft.com/en-us/windows/win32/services/service-changes-for-windows-vista), [CreateProcessW security context](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw).

Therefore, do not rely on the user's terminal Ctrl+C signal reaching a service-owned child. Preserve Ctrl+C as a **front-end cancellation shortcut**: the console/UI client catches Ctrl+C and submits an authenticated typed cancellation request to the Steward over the existing IPC channel, bound to the original RequestId/DispatchId/WorkloadId/AttemptId. The Steward then asks the specific adapter to stop using its documented cooperative-stop contract, performs bounded reconciliation, and escalates only under the approved last-resort termination policy. The steward must not terminate itself because a client console received Ctrl+C.

Engineering correctly states that the currently mapped adapters have no verified generic CTRL_BREAK, console signal, stdin, RPC or adapter shutdown method. The proposed 15-second grace/reconciliation interval is not an approved setting. Until adapter-specific cancellation contracts and an end-to-end front-end-to-Steward path are specified and verified, PM cannot promise graceful Ctrl+C cancellation for service-owned process workloads. QC must review this as an explicit missing contract, not infer that service ownership automatically preserves or removes Ctrl+C behavior.

This does not change ordinary interactive LocalAI cancellation routes outside the process-workload Steward boundary.

### 3.7 SYSTEM bootstrap and TPM/CNG trust proposal

The one-shot SYSTEM-context bootstrap is a plausible resolution to QC's SYSTEM-owner/non-SYSTEM-provisioner conflict. It separates parent creation and owner assignment from the recurring non-SYSTEM Provisioner. It remains target-unverified and needs exact object-creation, token privilege and security-descriptor readback challenge. Fixed pre-created record slots and OWNER RIGHTS semantics require review.

The TPM NV counter plus signed trust-state proposal is a meaningful anti-rollback direction. It does not by itself solve same-sequence forks, TPM index availability, reset/clear threat boundaries or atomic update recovery. The note acknowledges these limits. The Microsoft Software KSP private-key DACL's minimum sign-only access mask remains unknown; if the provider cannot meet the required least-privilege policy, the design must fail closed rather than grant GenericAll. QC must challenge both trust-state protocol and key-object controls. No TPM/CNG provisioning or target access is authorized.

### 3.8 Process cancellation and descendants

The note correctly identifies absent adapter stop contracts and incomplete child-process-tree semantics. A single root-process exit is not sufficient if helper processes or descendants remain. QC must challenge whether the R1 contract will prohibit descendants or require every Job member and output stream to be reconciled. A proposed 15-second interval is not yet a PM decision and must not appear as an accepted timeout.

## 4. PM disposition and QC referral

Engineering's feasibility note is accepted as a complete submission for OM-ORD-013, but its technical result remains **PARTIAL**. The current PM Decision 09 product direction is unchanged. No source-correction order is granted.

PM directs the Order Manager to pin the exact Engineering report comment and source revision, then register and dispatch **OM-ORD-014** for an independent QC feasibility review. QC must review the full note, not only this PM summary, and independently challenge:

1. Model A service deployment versus viable user-session/other long-lived steward placements, including Session 0, service identity, process token inheritance, GPU/Vulkan, storage and adapter compatibility.
2. The HGC ProcessFactory-to-Steward IPC/authority change and actual child isolation; whether AppContainer or any alternative can isolate ledger/key/TPM resources while preserving the approved process-launch path.
3. Steward/coordinator failure matrix, especially process creation-to-Job assignment, steward restart, Job destruction and the exact conditions for BlockedUnresolved.
4. `PROC_THREAD_ATTRIBUTE_JOB_LIST` semantics and its actual effect on the uncontained creation gap; do not treat it as crash-atomic without proof.
5. Security Event 4688/4689 correlation: actual event fields, PID reuse exclusion, required audit policies, log retention/continuity, event loss/clear/full/rollover, service-SID read-only access via modern Windows Event Log APIs, and command-line logging privacy.
6. Whether audit events can prove exact exit in each steward-loss window or are only corroboration; define the no-evidence/ambiguous result.
7. Same-SID AC/DC restore separation and the original-owner-unavailable hold.
8. End-to-end cancellation semantics: Ctrl+C captured by the user-facing client and translated to typed Steward cancellation; per-adapter graceful-stop contracts; cancellation acknowledgements; last-resort termination; no assumption that console control signals reach Session 0 children. Review the unapproved 15-second proposal as a proposal only.
9. Descendant/process-tree tracking, output pipe lifecycle and what constitutes all-child-exited.
10. SYSTEM bootstrap object creation/ownership and exact DACL readback.
11. TPM high-water counter update/rollback/recovery, same-sequence fork limitation, TPM capacity/availability, CNG provider security-descriptor support, exact signing access and no-export guarantees.
12. Confirm no tests, harness, implementation, target operations or provisioning were performed; record each unverified claim as NOT DEMONSTRATED rather than PASS.

QC should provide exact subsection/evidence references, separate PASS/PARTIAL/FAIL/NOT DEMONSTRATED per area, required contract changes, test-oracle proposals (unexecuted), and overall disposition. QC delivers findings directly to PM on Issue #5. OM pins the full report and dispatch; QC must stop if any source pin or report locator differs. No repeat Design review is required unless cancellation/recovery UX materially changes.

## 5. Authorization and stop boundary

OM-ORD-014, when dispatched, is a **read-only independent QC challenge of the feasibility note and exact source revision**. It does not authorize Engineering to edit PR #18.

No source implementation, PR correction, PowerShell/BAT/configuration/service/installer/launcher changes, test or harness construction/execution, target process creation/inspection/termination, ProgramData/Mutex/ACL/key/certificate/TPM provisioning, power changes, model/runtime/API/inference, qualification/benchmark/queue/campaign/RAG, merge/release or Executioner work is authorized.

PR #18 must remain open, draft and unmerged. PM Decision 09 remains controlling for Model A/Model B/Model C direction. Only PM may issue a subsequent source-correction or implementation order.

## 6. Technical references

- Microsoft Ctrl+C/CTRL+BREAK signals: https://learn.microsoft.com/en-us/windows/console/ctrl-c-and-ctrl-break-signals
- Windows Session 0 isolation: https://learn.microsoft.com/en-us/windows/win32/services/service-changes-for-windows-vista
- CreateProcessW primary-token context: https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw
- Audit Process Creation: https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/audit-process-creation
- Event 4688: https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4688
- Audit Process Termination: https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/audit-process-termination
- Event 4689: https://learn.microsoft.com/en-us/windows/security/threat-protection/auditing/event-4689
- Event log security: https://learn.microsoft.com/en-us/windows/win32/eventlog/event-logging-security
- Event log security descriptors: https://learn.microsoft.com/en-us/troubleshoot/windows-server/group-policy/set-event-log-security-locally-or-via-group-policy

**Final evidence boundary:** source-level feasibility note and static analysis only. No target API behavior was executed. All negative test oracles remain proposed and unexecuted. PM final architecture acceptance remains pending.
