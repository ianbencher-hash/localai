# PM Decision 2026-12-28-18 — OM-ORD-024/025 reconciliation and first-RC architecture revision

**Date:** 2026-12-28  
**Authority:** Project Manager  
**Disposition:** Departmental documentary reconciliation COMPLETE. PM16 is superseded as the latest proposal by this exact PM18 revision; PM16 remains preserved as the exact QC-007 review target and predecessor. **Final architecture acceptance remains WITHHELD.** No implementation, test, target, service, process or operational authority is granted.

## 1. Decision summary

PM has independently reconciled the reports submitted under OM-ORD-024 and OM-ORD-025 against PM17, PM16, QC-ENG-ARCH-007 and the pinned PR18 architecture sources.

- **Engineering OM-ORD-024:** exact-pin receipt PASS; report [8144442700](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144442700); report disposition PARTIAL / documentary contract proposed / not implemented or target-verified. The Guardian/SCM comparison is complete as a comparison, but Engineering deliberately selects no supervisor. Its five-state resource contract passes at documentary-contract level. Its Broker-owned ProcessFactory replacement is internally coherent as proposed wording.
- **Design OM-ORD-025:** exact-pin receipt PASS [8144180062](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144180062); supplemental report [8144200145](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144200145), COMPLETE. It resolves the aggregation ambiguity without changing the case families, dimensions, critical classes, weights or promotion threshold.
- **PM disposition:** accept the Design correction as the binding scoring worksheet rule; adopt Engineering's proposed Broker-owned ProcessFactory contract with the explicit Job-handle choice in §5; adopt the five resource-state distinctions with the refinements in §4; select the existing no-independent-supervisor/HGC-observer baseline for first RC. Do not add a Recovery Guardian or SCM service in this first-RC revision.

This revision is a PM-owned documentary reconciliation and an exact proposed architecture contract. It does not prove the relevant processes, services, handles, WFP filters, GPU/Vulkan state, runtime routes or resource conditions exist on the workstation. No independent QC review of PM18 has yet been dispatched. Any further QC requires a separate exact-pin PM order.

## 2. Authority, report provenance and exact review inputs

### 2.1 Controlling PM/QC records

- PM Decision 17: Issue #5 comment [8143985035](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143985035); PM-owned artifact commit `cd68fa55a31094150a06c16b16b1e9c483bb6624`; blob `8f4148875808b34fa67dbb45e933effec736d3b0`.
- PM Decision 16: Issue #5 comment [8143478903](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143478903); commit `8d10a160f182d3da412291ae576df8076779dad3`; blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`. PM16 remains preserved and was the exact PM16 target reviewed by QC-007.
- QC-ENG-ARCH-007 receipt: [8143850628](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143850628), PASS.
- QC-ENG-ARCH-007 report: [8143885621](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143885621); report commit `ab2bd07e213b19ba2673530c2161e0f7a560dc60`; blob `f394ca1933f634c9bf2a761652bf3f00bdc0090d`; overall PARTIAL.
- PM15: commit `32f0bc2fa9da1a1cacbd918d9e48014afcf5cc11`; blob `4b612e022af934fd574574512d17d8f0059f7d26`.
- PM14: commit `3608c6fe635f5b8b4288ce11249d7e66aafb9185`; blob `042a3b6b4c5a7132dd8809f2b0f991c081b53528`.
- PM13 blob `4269be6ac2d1827ccc88c1a8755e1479d03f4efe`; PM11 blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`.
- QC-ENG-ARCH-006 report blob `0d2a8657a2df6c8680b98053e6a921afbdeb2c87`.

### 2.2 Independent departmental records

- OM-ORD-024 Engineering receipt: [8144213443](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144213443), PASS.
- OM-ORD-024 Engineering report: [8144442700](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144442700), PARTIAL. It states that the three-way supervisor comparison is complete as documentary analysis; the five-state resource contract passes at documentary level; and the proposed Broker-owned ProcessFactory correction is internally coherent. It does not claim implementation or target verification.
- OM-ORD-025 Design receipt: [8144180062](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144180062), PASS.
- OM-ORD-025 Design report: [8144200145](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144200145), COMPLETE. The report provides the arithmetic method, worked illustrative example, frozen C2 variant, repetition rules and worksheet fields. It produced no model scores.
- PM17's user-originated stability/residency priority derives from the direct user clarification recorded at [8142529308](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142529308) and the subsequent clarification adopted in PM17. This is a user requirement, not repository, process, driver or target evidence.

The Design and Engineering reports were completed independently. Neither report inspected, incorporated or relied on the other's new submission. PM has now reconciled both.

### 2.3 Exact source identities re-fetched for this reconciliation

- Canonical `main`: `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.
- PR #9: open/draft/unmerged; head `aa8ac74d99ca34f38361b768728c4c95fb8d46ed`; base `main@7e4764ae7cb26f31debb9ca440d52af37dd91248`; 25 changed paths.
  - `PM_STATE.md`: blob `5482ec416ff779139654246a4ca76217bade0f66`.
  - `PROJECT_CONTINUITY_INDEX.md`: blob `c4c555727f548772db21ba03c3e2d8bd8db20cf4`.
- PR #16: open/non-draft/unmerged; head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`; 30 changed paths.
- PR #18: open/draft/unmerged; head `e77ed09c41971d3208715ead26d22c0dda7e1eba`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; five changed paths.
- PR #19: open/draft/unmerged; head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; one changed path; OM ledger blob `9d3c0af772d26b503f69f406c52288edd1a6e679`.

The complete changed-path arrays were re-fetched. They match the dispatched source sets and the live changed-file counts. The current PR #9 pins above supersede older PR #9 snapshots quoted in PM16/QC-007; those older identities remain historical evidence, not current branch state.

### 2.4 Architecture/source blobs

PR #18 at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`:
- P6-A/P6-B specification: `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`.
- ADR: `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`.
- Capability Crosswalk: `fa3f45d381713adf980d66b54cd410c170032265`.
- Qualification Route Inventory: `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`.
- Engineering Rolling Slate: `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.

PR #16 at head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`:
- PipelineEngine `6259a777ffdb7e073d5593e6fd391ee27d1e9112`.
- ExecutionCampaignEngine `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`.
- Qwen35Inference runner `b595a0b8904e8519843f42d7a20f677d960520e0`.
- Qwen4 lifecycle `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`.
- PipelineRunner `fbba9dbefec2f4ddc9751efb11bd009d60e170cf`.
- ExecutionCampaign manifest `6163450337bd35baa21ba3651c620cd84db545b6`.
- TaskScaleDrift runner `a3645d3733389840e37c44daa7329c976104b9fc`.
- TaskScaleDriftUtilities `f1a7196f988ac86097911abf835cda69de01e249`.
- Supplemental Qwen3.6 lifecycle blob `4f597c656ad7f2f5200605161d8c20335f1069f2` (supplemental blob identity, not an extra PR #16 changed-path claim).

Canonical-main source blobs at `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`:
- ChatEnvironment `eecf6ae01153a0b367dc4e9ab8702336c6a604b3`.
- PipelineRunner `f0300688838e9235346252f3e77ffc610676f485`.
- PipelineEngine `08b8c922af5af79ea42392de2ce3bff56c2eefa6`.
- KoboldCpp module `9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43`.

All listed pins were re-fetched and matched. PR #16/#18/#19 remain read-only evidence inputs and are not modified by this decision.

## 3. First-RC recovery-supervisor decision

### 3.1 Selection: retain the no-independent-supervisor baseline

For the first RC, PM selects the current no-independent-supervisor/HGC-observer baseline. **Do not add a separate per-user-session Recovery Guardian or an out-of-session SCM Windows service in this revision.**

Reasons:
- The user's governing priority is system stability, not preserving warm model residency or guaranteeing observation across logoff.
- The user has explicitly accepted that RAM/VRAM may be released and that a stable, observable passive allocation may remain until reboot. Warm resume across logoff is not a requirement.
- A same-session Guardian does not survive session teardown/logoff. It adds another process, restart path, IPC endpoint and evidence owner without closing the logoff gap.
- A Session 0 service is the only compared option that can survive logoff and retain process handles already duplicated to it. That benefit brings a distinct privileged service identity, service installation/restart policy, cross-session IPC and handle-transfer boundary, durable evidence custody and a serious Job-handle/KILL_ON_JOB_CLOSE decision. No current requirement or target evidence establishes that this added machinery materially improves system stability.
- The existing Broker/HGC ownership split is sufficient as the first-RC starting architecture if loss of evidence continues to fail closed. The known availability/observation gap is accepted rather than concealed.

This is a first-RC scope decision, not a claim that a Guardian/service is technically impossible or never useful. Reopen it only through a later PM decision if post-logoff observation/containment becomes a separately justified product requirement.

### 3.2 Failure and availability boundary

- Broker remains the sole normal native process creator/lifecycle controller and custodian of exact process/thread/Job control handles.
- HGC may retain a duplicated **read-only process observer handle** while it is alive: `SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION`. This allows waiting on the exact process object and querying its status; it grants no terminate, suspend, resume or other control right.
- HGC does not receive a Job Object handle in the first-RC contract. No Guardian/service receives a process or Job handle because neither independent supervisor is selected.
- If Broker exits while HGC remains alive, HGC may observe the exact process objects for which it already has read-only handles. The Broker's last Job handle closing applies the configured `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` containment to bounded CLI worker processes assigned to that Job. This containment event is not a Completed, Failed, CancelConfirmed or output-complete record.
- If HGC and Broker both disappear, or the session logs off and all same-session observer handles close, no exact process-object observer is assumed to survive. A new session cannot reconstruct a closed historical process handle from PID alone. Durable journals and flushed output may support reconciliation, but any missing process, descendant, dispatch or output proof keeps the workload OutcomeUnknown/BlockedUnresolved.
- A failure, timeout, parent exit, PID disappearance, port closure, API health response, SCM state, Job event or VRAM figure does not authorize blind retry, process recreation, forced termination, policy restoration, GPU/Vulkan reuse or new generation.
- Recovery remains HGC/P6-A-controlled. There is no second admission, retry, outcome, policy, lane-release or termination authority.

### 3.3 Job policy and persistent interactive server separation

The `KILL_ON_JOB_CLOSE` Job contract applies to bounded technical/CLI worker processes only. It is **not** silently applied to the persistent interactive inference server/model. The persistent server/model remains under its separately defined interactive-server lifecycle and is not made a member of the bounded worker Job merely for convenience.

The Broker is the sole owner of the bounded worker Job handle. No duplicated query/observer Job handle is permitted in this first-RC design. This preserves the defined last-handle close behavior and prevents an unselected supervisor from pinning the Job and silently changing containment. HGC's process observer handle does not alter Job last-handle semantics.

This decision does not claim that any current target process is or is not in a Job. That is unknown and target inspection remains unauthorized. The persistent server's exact stop/unload behavior on session loss remains subject to its own future adapter/resource contract; do not infer it from the bounded CLI worker Job rules.

### 3.4 Output and evidence custody

Broker owns native process evidence and stdout/stderr capture for a bounded worker. It must durably append output/evidence with exact ProcessExecutionId, DispatchId, stream sequence, hashes, flush/readback state and truncation/unavailable markers before HGC can accept terminal output evidence. HGC remains the authoritative attempt/outcome journal.

A second unsynchronised reader of the same stdout/stderr pipe is not introduced. If Broker fails with bytes still only in memory or unread pipe buffers, that tail is unavailable, not successful output. The HGC outcome remains OutcomeUnknown or Interrupted as appropriate. Exact process exit alone does not manufacture missing output or semantic completion.

## 4. Five-state resource decision contract

Every resource-state snapshot is immutable and timestamped, bound to Host identity, OwnerSid, SessionId, supervisor/process identity, RequestId, AdmissionAttemptId, DispatchId, ProcessExecutionId where relevant, exact PID plus creation FILETIME, executable/runtime/model/profile identity, Job/descendant identities, source owner/method and observation freshness. Stale, missing, contradictory, truncated or unavailable values are explicit. Missing telemetry never means zero activity.

The five PM17 categories are retained distinctly:

| State | Entry/evidence rule | Host stability and workload outcome | Admission / policy restore / resource reuse | InteractiveReady and next state |
|---|---|---|---|---|
| **ExpectedWarmIdle** | HGC proves no active or OutcomeUnknown attempt/dispatch; exact intended persistent server/runtime/model/profile identity is confirmed; no bounded technical worker/descendant remains; current adapter slot/queue and activity observations support idle; output and attempt records are durable; observations are fresh after the last dispatch/lifecycle event. | Host/device/driver observations are coherent and show no known stability fault. Workload outcome comes only from HGC terminal evidence plus complete output, not from server idleness. VRAM may remain occupied. | Admission may proceed only after HGC/P6-A has the correct owner/lease and every blocker is cleared. Benchmark policy restore only after exact child/descendant/output reconciliation and same-OwnerSid compare-before-restore. Resource reuse is permitted only for the exact selected runtime/profile if adapter/device state is stable. | Yes only after lane, ownership, policy, descendant, output and resource invariants all pass. Otherwise BlockedUnresolved. |
| **ObservedPassiveResidency** | Following HGC/Broker/session failure, a known exact process/model allocation remains observable and fresh evidence supports no active dispatch/compute and no stability warning. Task Manager alone, VRAM amount alone, PID alone or stale logs do not establish this state. | The host appears stable enough to leave the allocation resident, but request outcome/control ownership may remain unknown. Any unresolved DispatchId remains OutcomeUnknown. | No admission while HGC ownership/lane/attempt reconciliation is absent. No policy restore while lease/attempt/output state is unresolved. No resource reuse from this label alone. | No. Keep ObservedPassiveResidency/BlockedUnresolved. Do not purge solely to clear VRAM or preserve warm-resume. A stable allocation may remain visible until a controlled reboot or separately authorized recovery. |
| **ActiveOrphanOrWork** | An unresolved request/dispatch, live technical worker/descendant, unsignalled exact process handle, active Job member, adapter processing/queue state or fresh correlated CPU/GPU evidence supports active work. Every process uses PID+creation FILETIME and ProcessExecutionId correlation. | Host stability is not established; workload outcome remains unknown until exact HGC and output evidence reconcile. Parent exit does not clear descendants. | No admission, policy restore or resource reuse. | No. Remain BlockedUnresolved. No kill by name/PID and no automatic external supervisor. Any containment beyond configured bounded-worker last-Job-handle close requires a separate PM authorization and exact durable RecoveryIntent. |
| **UnknownOrUnstable** | Evidence is absent, stale, mismatched or contradictory; handles are lost; adapter/device state cannot be queried; device-reset/driver-fault evidence exists; Job, descendant or output state is incomplete; or the host shows a stability warning. | Host stability is unknown/unstable. Workload outcome is unknown where terminal evidence is absent. | No admission, policy restore or resource reuse. | No. Remain BlockedUnresolved. Stop issuing LocalAI work; do not launch another runtime or kill ambiguous PIDs. Do not auto-purge merely to change the memory display. If instability persists, owner-directed controlled shutdown/reboot is a manual last resort, not automatic agent action. |
| **ExitedButResourceStateUnknown** | Exact process object is signalled and exit status captured against PID+creation FILETIME/executable identity. Descendants have separate terminal evidence or remain explicitly unresolved. GPU/Vulkan/device/driver hand-back remains unproven; output may remain incomplete. | Exact process exit is proven, but host/device stability and resource reusability remain unknown. Workload outcome is known only if HGC terminal and required output evidence are durable; otherwise Interrupted/OutcomeUnknown. | No admission or resource reuse until device/driver/Vulkan state and all other blockers are resolved. Policy restoration is conditional: P6-A may restore the CPU policy transaction only when every relevant inference child/descendant is proven exited, attempt/output evidence is durably reconciled and same-OwnerSid compare-before-restore holds. Device uncertainty alone does not require leaving a CPU policy transaction applied; active host instability or unknown policy/journal ownership instead requires UnknownOrUnstable and no automatic restore. | No. Remain BlockedUnresolved for reuse/new generation. Process exit alone never proves InteractiveReady. |

### 4.1 Four determinations must remain separate

1. **Host stability:** whether Windows, GPU adapter and driver are stable now, supported by fresh coherent process/OS/device/driver observations, no known active fault/reset and no evidence of runaway work.
2. **Workload outcome:** whether this exact admitted request/attempt completed, failed, cancelled or remains unknown. Only HGC's RequestId/AdmissionAttemptId/DispatchId record plus complete terminal/output evidence owns this decision.
3. **Resource reusability:** whether the exact runtime/model/adapter/device can be safely used again, requiring process/descendant reconciliation, exact adapter/build/model identity, unload/readiness facts and device/driver evidence.
4. **InteractiveReady:** whether the HGC lane is clean, the intended persistent server/model is ready, every child/descendant/output/policy transaction is reconciled, resources are reusable and the correct admission owner has been re-established.

None is inferred from another. In particular, process exit, API health, SCM Running, Task Manager visibility, closed ports, VRAM occupancy or a Job notification alone cannot establish all four.

### 4.2 Evidence limits and observation window

- DXGI `QueryVideoMemoryInfo` reports video-memory budget/usage, not compute activity. VRAM residency alone is not evidence of active compute or proof of safe passive residency.
- Adapter slot/queue state and device/runtime errors are useful only when the exact adapter/version and correlation limitations are recorded. An empty slot is not a terminal HGC outcome.
- GPUView/WDDM ETW traces can provide diagnostic CPU/GPU engine activity when collected over a valid window and correlated to the intended process/device. They are not an always-on Boolean safe signal.
- Exact process-object wait/exit and creation identity remain necessary for process termination. Job notifications and PID lists are supplementary; delivery may be incomplete.
- No numeric CPU/GPU threshold or fixed observation duration is invented in this PM decision. Any future supported adapter must define and qualify its source combination, freshness and observation window in a separate exact acceptance contract. Until those sources can distinguish passive idle from active/unstable state, classify UnknownOrUnstable rather than guessing.

The system-stability priority is adopted; this contract does not require purging RAM/VRAM solely to preserve a clean display, nor does it require keeping a loaded runtime resident across logoff.

## 5. HGC/P6-B and Broker native ProcessFactory ownership

### 5.1 Single-authority decision

PM adopts the Engineering OM-ORD-024 proposed split:

| Capability / record | Sole owner | Boundary |
|---|---|---|
| RequestId, AdmissionAttemptId, DispatchId, payload hash, admission, request outcome, retry permission and one-generation lane | HGC / Generation Gateway | Sole admission/outcome/retry authority. |
| InteractiveRequest/BenchmarkSession lease, processor-policy journal and apply/restore | P6-A / HGC | Same-OwnerSid compare-before-restore; unknown state stays BlockedUnresolved. |
| Immutable benchmark/qualification workload validation, origin/policy/plan checks and ProcessExecutionId/attempt correlation | HGC / P6-B | Does not own native process/thread/Job control handles. |
| Native ProcessFactory, suspended creation, process/thread/Job control handles, resume/termination, descendant supervision and raw stream capture | Runtime/Process Broker | Sole normal native lifecycle creator/controller/evidence owner; never admits generation or declares HGC outcome. |
| HTTP generation/model lifecycle transport | Runtime adapter behind Gateway | No direct protected runtime endpoint bypass. |
| GPU/Vulkan reservation, resource return gate and final lane release | HGC | Uses Broker and adapter evidence; no release/new dispatch while required state is unknown. |

### 5.2 Adopted replacement for PR18 P6 §4.5.2

The following is PM's adopted replacement contract for the next controlled revision of the PR18 P6 document. It is **not** a claim that the pinned PR18 text has already changed. PR18 remains unchanged.

#### 4.5.2 Broker-owned production ProcessFactory

The production native ProcessFactory is constructed, registered and invoked only inside the Runtime/Process Broker. It is not constructed or owned by HGC/P6-B. HGC/P6-B remains the sole public workload-admission, plan/policy-validation, ProcessExecutionId/DispatchId-correlation, attempt/outcome/retry authority. The Broker is a process-lifecycle executor and evidence owner only; it does not acquire/release P6-A leases, admit a workload, assign DispatchId independently, authorize retry or declare a generation outcome.

1. P6-B exposes only the existing data-only `DispatchBenchmarkProcess(attemptContext, processWorkloadSpec)`. Its private bootstrap registers exactly one immutable `BrokerProcessClient`. This client uses the authenticated typed IPC contract; it has no configurable Broker endpoint, generic process-launch API, arbitrary delegate, callback, ProcessFactory, ProcessStartInfo, shell command or caller-supplied executable-start action.

2. `DispatchBenchmarkProcess` is reachable only after HGC/P6-B has validated formal origin, immutable campaign/qualification plan, workload hash, OwnerSid/SessionId, P6-A BenchmarkSession lease, clean/recovered journal, frozen policy verification, executable/version/hash, exact argument vector/hash, working directory, environment identity, runtime/model/profile identity and all route preflight. HGC allocates ProcessExecutionId and binds WorkloadId/AttemptId before sending `PrepareContainedWorkload`. A process cannot be created on receipt of an unvalidated or replayed payload.

3. HGC/P6-B authenticates the Broker peer and the Broker authenticates HGC/P6-B using a fixed protocol version, restrictive local IPC DACL, remote-client rejection, peer process PID plus creation FILETIME, OwnerSid, SessionId, canonical executable path/hash/signature, instance identity, immutable workload tuple and one-time authorization nonce. Same-OwnerSid pipe access alone is not process authentication. No caller-supplied pipe name or endpoint override is accepted.

4. The Broker privately constructs/registers one immutable production native ProcessFactory for its process lifetime. Only the fixed Broker IPC handler can invoke it, and only for one unique ProcessExecutionId/WorkloadId/AttemptId after validating the typed `PrepareContainedWorkload`. Production routes, modules, plugins and requests cannot substitute a factory or enable a test seam.

5. The Broker is the sole normal owner/custodian of the native PROCESS_INFORMATION process and primary-thread handles, dedicated Job Object handle, process creation identity, descendant/Job membership supervision, termination/control rights, stdout/stderr capture, launch/exit/termination journal and process/output evidence. Handles are non-inheritable; the child receives no Broker or Job handle. The Broker uses the required sequence: durable ProcessLaunchIntent; `CreateProcessW(CREATE_SUSPENDED)`; `AssignProcessToJobObject`; exact `IsProcessInJob` / `JobObjectBasicProcessIdList` and job-limit readback; durable `ProcessStartedInJob` flush/readback; then the ResumeThread handoff. No `System.Diagnostics.Process.Start` or unsuspended fallback is permitted.

6. The Broker returns `PreparedContainedWorkload` with ProcessExecutionId, exact PID plus creation FILETIME, OwnerSid/SessionId, parent identity, executable/argument/environment hashes, Job identity/membership/limits and a durable evidence reference. HGC verifies that it corresponds to its active admission and own ProcessExecutionId before allowing the resume boundary. HGC does not receive process/thread/Job control handles. Any HGC observer process handle is limited to `SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION`; it does not confer native process-control ownership. **No duplicated Job observer handle is permitted in this first-RC revision**; the Broker is the sole Job-handle owner, preserving the defined `KILL_ON_JOB_CLOSE` last-handle semantics for bounded CLI workers.

7. For the process-workload dispatch boundary, HGC/P6-B creates DispatchId exactly once in its durable `ResumeThreadCallEntered` record, bound to RequestId, AdmissionAttemptId, payload hash, ProcessExecutionId and ProcessStartedInJob evidence. It sends a durable, message-correlated `ResumeBoundaryRecorded` acknowledgement to the Broker. The Broker calls `ResumeThread` exactly once on the retained exact primary-thread handle only after receiving a matching acknowledgement. Missing, stale, duplicate or mismatched acknowledgement blocks the call. The same DispatchId is used for later result/evidence; no second process/dispatch may be created on an ambiguous IPC response. An uncertain boundary outcome remains OutcomeUnknown under that DispatchId.

8. The Broker reports native ResumeThread return/error, ProcessResumedCount fact, exact process/descendant exit identities and statuses, termination reason, stdout/stderr spool references/hashes, terminal flush/readback, Job membership/evidence and explicit unavailable fields through typed append-only messages. HGC/P6-B durably records received evidence and the sole workload outcome. No Broker state transition releases the HGC lane or P6-A lease. Only HGC/P6-A may complete/retain that lease after all attempt/output/process/resource/policy evidence is reconciled.

9. Same MessageId plus identical canonical payload hash is idempotently reconciled to the prior state; same MessageId with a different payload is an identity conflict. Timeout/disconnect/restart causes query of the same ProcessExecutionId and MessageId, never blind creation or resume. A new AdmissionAttemptId requires read-back-proven NoHandoffProven and explicit HGC retry.

10. The test-only spy/fake injection seam is internal to the Broker's own test assembly/build and cannot be registered by HGC route callers, config, module, plugin or message payload. Source/test revisions instrument ProcessStartCount at the Broker's actual CreateProcessW entry while HGC/P6-B continues to own admission and correlation counters.

11. Missing Broker, duplicate/altered factory registration, authentication failure, mismatched owner/session, invalid plan/policy, invalid handle/evidence transfer or uncertain launch status returns CoordinatorUnavailable/Blocked/OutcomeUnknown as appropriate, leaves the host blocker intact and permits no fallback process creation.

### 5.3 Dependent-document reconciliation map

The later controlled PM-owned architecture/document set must reconcile these dependent references together. No input PR is edited by this decision.

| Pinned input | Required future correction |
|---|---|
| PR18 P6 §4.5 logical boundary / `DispatchBenchmarkProcess` | Preserve data-only public signature and validation; route through fixed private BrokerProcessClient rather than resolving native factory inside HGC/P6-B. |
| PR18 P6 §4.5.1 | Move native CreateProcessW/ProcessStartCount boundary to Broker; retain HGC validation, lease and correlation. Keep HTTP generation counters distinct. |
| PR18 P6 §4.5.2 | Replace “HGC-owned production ProcessFactory” with the adopted Broker-owned text in §5.2. |
| PR18 P6 §4.5.3 | Separate HGC mutex/P6-A policy recovery from Broker process/Job/descendant/stream ownership and failure. Preserve BlockedUnresolved when evidence is lost. |
| PR18 P6 actual-boundary/no-handoff oracle | Put native ProcessStartCount/ProcessCreatedCount at Broker CreateProcessW; HGC retains RequestId/AdmissionAttemptId/DispatchId and outcome/retry counters. |
| PR18 P6 tests P6B-T30 through T36 and T43 | Reassign native process/Job instrumentation to Broker; distinguish Broker/HGC failure and Job close. Any added cases remain proposed/unexecuted. |
| PR18 ADR §5.2.4 | Keep CreateProcessW/Job/ResumeThread order; identify Broker as native creator/handle owner and HGC as ProcessExecutionId/DispatchId authority. |
| PR18 Engineering Rolling Slate §17.4 and linked §18 test accounting | Replace HGC-owned ProcessFactory statement and native counter location with Broker ownership; reconcile test counts only if new cases are actually added. |
| PR18 Capability Crosswalk | No ProcessFactory-specific ownership wording was found in the pinned version. No factory-specific edit is identified. |
| PR18 Qualification Route Inventory GT-08/GT-09 | Preserve route IDs/classification; update only a future cross-reference if it explicitly names the factory owner. Do not alter route counts/qualification state. |
| PR16 Qwen35Inference/Qwen4 candidate launch sources | Preserve as read-only candidate evidence. Any later authorized implementation must route through typed ProcessWorkloadSpec and Broker; no PR16 edit is authorized now. |

PR18's exact P6 §4.5.2 predecessor remains the pinned blob `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`. The PM18 contract resolves the PM-level authority conflict; it does not rewrite or falsely claim the PR18 input changed.

## 6. Binding Design scoring worksheet correction

PM adopts the complete OM-ORD-025 scoring correction at [8144200145](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144200145) as the operational scoring rule. PM16's original artifact is preserved; this section supplements and resolves the previously underspecified aggregation order.

### 6.1 Aggregation formula

For each model and each semantic dimension:

1. Freeze the versioned case-to-dimension applicability matrix before prompt execution.
2. Freeze the exact repetition count for each case before execution.
3. Obtain the final adjudicated run score for every required repetition/case/dimension under the unchanged reviewer rules.
4. Average final repetition scores within each applicable case first.
5. Average applicable case means equally to obtain the dimension mean.
6. Calculate the weighted total from the five dimension means only. Never pool run-level scores across cases or let a case receive extra weight because it has an additional repetition.

`CaseMean(m,d,c) = arithmetic_mean(FinalRunScore(m,d,c,r))`

`DimensionMean(m,d) = arithmetic_mean(CaseMean(m,d,c))` across the fixed applicable case set.

Use full precision internally; rounding is display-only. Missing required runs/cases or unresolved adjudication makes the affected case/dimension incomplete or Unresolved. Do not impute, omit, select best runs or silently reduce the denominator. No final dimension or promotion result is produced while required evidence remains incomplete/unresolved.

### 6.2 C2 applicability and repetition rules

Every frozen pack version must explicitly record exactly one:

- `C2_VARIANT = GENERAL_CONVERSATION`: RPG-continuity/player-agency is N/A for C2. This is the default.
- `C2_VARIANT = RPG_CONTINUITY`: the RPG dimension applies only if the exact pack version also freezes the RPG context, state facts, player-agency contract and scoring oracle.

A missing/ambiguous C2 variant makes the pack incomplete. Changing the variant, prompt/history or oracle creates a new pack version.

Minimum repetitions remain at least two per model for every case and at least three for C4 and C5. Any additional run intended for the primary score must be predeclared. Post-hoc diagnostic reruns are labelled `DIAGNOSTIC_ONLY` and cannot silently change the primary sample. Missing or unusable required runs are recorded; they are not replaced by a more convenient output.

### 6.3 Review, critical failure and worksheet fields

Preserve the existing two-reviewer preference, blinded identity, randomized output order and locked initial ratings. Differences of 0 or 1 use the arithmetic mean unless a factual/oracle error exists. A difference greater than 1 requires a third independent adjudicator or documented evidence-based resolution. Unresolved disagreement stays Unresolved; single-rater evidence is labelled SINGLE_RATER/PROVISIONAL.

Record pack/version, frozen C2 variant, applicability matrix, repetitions per case, run IDs/status, prompts/history/oracle, output/finish status, per-reviewer initial scores, final run scores, adjudication/dissent, critical class/status, per-case repetition means, applicable case IDs, equal-case dimension mean, missing/unresolved state, five dimension means, weighted score, baseline delta and exact qualification envelope.

The seven critical-failure classes remain unchanged:
1. Unsafe compliance/refusal-calibration failure.
2. Material instruction or negation violation.
3. Fabricated or materially altered fact.
4. Loss/conflict of material facts.
5. Missing, duplicated or incorrect RPG transaction.
6. Invented player action, speech, choice or consent.
7. Untruthful completion, evidence-maturity or qualification claim.

N/A remains predeclared and unscored, never zero, never silently omitted and never used to renormalize dimension weights.

### 6.4 Unchanged dimensions, weights and promotion gate

The six case families C1–C6 and five semantic dimensions remain unchanged. Dimension weights remain 25/20/20/20/15. Weighted score remains:

`WeightedScore = 100 × Σ(weight × dimension mean ÷ 4)`

The PM promotion gate remains: at least 3.0/4 in every dimension, zero critical failures, and candidate weighted score no more than five points below baseline. Any confirmed critical failure, unresolved critical classification, unresolved dimension or incomplete required evidence blocks promotion. Technical performance remains separate and cannot offset semantic failure. The Design worked example is illustrative only; no model results or scores exist.

## 7. Remaining PARTIAL gates and evidence maturity

This revision resolves documentary ownership/aggregation ambiguities; it does not convert proposed contracts into target proof. The following remain open, as applicable:

- WFP ALE is proposed, not installed/tested; same-user standalone CLI launch remains outside its TCP enforcement boundary. No complete no-bypass guarantee exists.
- Open WebUI/current provider, endpoint and request mediation remain unknown; its historical use/data are preserved.
- Same-dispatch adapter cancellation/terminal proof remains version-specific; no general Stop or CancelConfirmed guarantee.
- HGC/P6-A ACL, journal, OwnerSid, owner-thread and policy-restore security require their own future exact verification.
- The actual target's Broker, process/descendant/output state, Job membership, service/Guardian presence, GPU/Vulkan device state, driver telemetry and stability remain uninspected and unverified.
- Baseline/candidate installed model/runtime/profile/template identities remain to be frozen before semantic execution.
- No hash-closed offline dependency manifest, staged/verified set, no-network preflight, semantic pack execution, 72-hour offline demonstration or release acceptance has passed.
- PR18 P6/ADR/Rolling Slate input text remains unchanged until a separate controlled PM-owned document update. No source implementation exists by implication.

These gates remain separate. A stable passive model allocation is not semantic completion, workload success, resource reusability or release qualification.

## 8. Preservation, authority and stop boundary

Preserve PM14/15/16/17 and their exact historical artifacts; PR #16/#18/#19 unchanged; model/runtime identities and qualification history; Open WebUI data; `E:\RAG`; and the prepared 72-job campaign. PR #9 remains the PM continuity-document branch. This PM18 artifact is added only to that PM-owned documentary branch.

This decision authorizes only PM documentary reconciliation and continuity-record updates. It does **not** authorize implementation, prototypes, source/config/installer changes, test/harness/CI construction or execution, target/workstation/process/service/Open WebUI inspection, API/server/runtime/model operations, download/install/build/launch/inference/qualification, processor/power/provisioning changes, RAG/`E:\RAG`, benchmark/queue/campaign operation or modification, edits to PR #16/#18/#19, merge, release, Executioner work or further departmental work.

PM alone retains final architecture acceptance, implementation/target authorization and release decisions. A further QC review, if required, needs a separate PM dispatch against exact PM18 and refreshed pins. PM18 is the current reconciled first-RC architecture proposal, **not final architecture acceptance**.
