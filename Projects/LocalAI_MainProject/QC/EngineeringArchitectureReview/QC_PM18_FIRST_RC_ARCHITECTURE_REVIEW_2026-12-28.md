# QC-ENG-ARCH-008 — independent review of PM Decision 18
Date: 2026-12-28
Disposition: **PARTIAL**
Authority: PM Decision 18 [Issue #5 comment 8144576273]; QC-ENG-ARCH-008 dispatch [8144836032].
Exact-pin receipt: **PASS**, posted and re-fetched as Issue #5 comment [8144920683].
Primary target: PM18 commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, exact blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`.
This assessment is documentary/source review only. No implementation, test execution, target/workstation/process/service inspection, runtime operation, RAG/campaign activity, merge or release was performed.

## 1. Executive disposition

PM18 is a materially coherent reconciliation of PM17, QC-ENG-ARCH-007, Engineering OM-ORD-024 and Design OM-ORD-025. It preserves the prior decisions as history, adopts the deterministic scoring correction, explicitly chooses the no-independent-supervisor/HGC-observer baseline for first RC, defines five distinct resource states, and provides a detailed Broker-owned ProcessFactory replacement for the next controlled architecture-document revision. It consistently states that it is a proposal, not final architecture acceptance or implementation/target evidence.

**Overall PARTIAL.** Areas 1, 4, 6, 7 and 8 pass at documentary-contract level. Areas 2, 3 and 5 remain PARTIAL. No area fails outright.

The main unresolved issue is not the choice of supervisor by itself. PM18 is clear that no Guardian or Session 0 service will be added in this first-RC revision, and it does not claim post-logoff observation or recovery. The remaining concern is whether the no-supervisor choice provides an adequate system-stability policy when the same-session Broker/HGC and their observer handles disappear. PM18 correctly leaves the state unknown and blocks reuse, but the persistent server's stop/unload behavior on session loss is still a future adapter contract, not a proven safety outcome.

A second, specific lifecycle gap exists in the existing P6 crash model: the Broker can die after `CreateProcessW(CREATE_SUSPENDED)` succeeds but before the child is assigned to its Job Object and before HGC receives its read-only observer handle. The last Job handle closing cannot contain a process that never joined that Job. The child is still suspended at this failure point, so QC does **not** infer active compute, but it can remain an unobserved, uncontained orphan process and the attempt must remain unresolved. PM18's fail-closed posture prevents new work, but its adopted first-RC contract does not explicitly resolve this creation-to-assignment window.

## 2. Per-area results

| # | Area | Result | QC conclusion |
|---|---|---|---|
| 1 | Authority and reconciliation | **PASS** | PM18 accurately reconciles PM17, PM16/QC-007, Engineering and Design provenance, and direct user input. It does not convert proposal or source evidence into implementation or target proof. |
| 2 | Supervisor decision | **PARTIAL** | The no-independent-supervisor choice and its logoff/observer gap are explicit. The stability consequences after session loss remain unverified; the persistent server's logoff stop/unload behavior is still open. |
| 3 | Process and Job handle custody | **PARTIAL** | Broker-only control handles, HGC read-only process observer, no duplicate Job handle, last-handle semantics and CLI-only Job scope are clear. The pre-Job-assignment Broker-death window leaves a created suspended process without a surviving observer/control owner. |
| 4 | Five-state resource contract | **PASS** | All five states and four determinations are distinct. Passive memory residency is not equated with compute, completion or resource safety; DXGI and diagnostic evidence limits are accurately stated. |
| 5 | HGC/Broker ProcessFactory split | **PARTIAL** | The ownership split, ProcessExecutionId/DispatchId sequence, authenticated IPC, durable acknowledgement and no-blind-retry rules are coherent as a proposal. The pre-assignment crash gap remains unresolved in the selected no-supervisor architecture. |
| 6 | Dependent-document coverage | **PASS** | PM18 maps the five unchanged PR18 documents and preserves GT-08/GT-09 and PR16 source provenance. The predecessor P6 conflict is explicitly retained until a future PM-controlled document revision. |
| 7 | Scoring worksheet | **PASS** | The per-case repetition mean followed by equal case weighting, frozen C2 variant, repetition minimums, diagnostic exclusion, reviewer/adjudication, N/A, weights and promotion threshold are preserved. |
| 8 | Open gates and truthfulness | **PASS** | WFP/no-bypass, CLI residual, Open WebUI, cancellation, P6-A, installed identities, resource return, offline manifest/preflight, semantic pack, 72-hour demonstration and release acceptance remain open at the correct evidence maturity. |
| 9 | Overall recommendation | **PARTIAL** | PM18 is coherent as the current documentary proposal, but final architecture acceptance should remain withheld pending explicit disposition of the session-loss stability policy and pre-Job-assignment crash window. |

## 3. Detailed findings

### Area 1 — authority and reconciliation: PASS

PM18 §§1–2 correctly identifies PM17 [8143985035], PM16 [8143478903], QC-ENG-ARCH-007 [8143850628 / 8143885621], Engineering OM-ORD-024 [8144213443 / 8144442700], Design OM-ORD-025 [8144180062 / 8144200145], and the user-originated clarification [8142529308]. It distinguishes the Engineering report's PARTIAL documentary contract from Design's completed scoring supplement and treats the user input as a requirement, not repository or target evidence.

PM18 explicitly supersedes PM16 only as the latest proposed architecture revision, preserves PM16/QC-007 as historical inputs, and withholds final acceptance. Its §§7–8 preserve the no-implementation/no-target/no-test boundary. No claim in PM18 converts the proposed Broker IPC, Job behavior, telemetry or scoring method into an executed result.

### Area 2 — supervisor decision: PARTIAL

PM18 §3.1 makes an explicit first-RC selection: no independent Recovery Guardian and no out-of-session SCM Windows service; retain the Broker/HGC observer baseline. The reasoning is internally consistent with the reported trade-offs:
- a same-session Guardian would share the logoff/session-teardown boundary;
- a Session 0 service could survive logoff only for process handles transferred before failure, but adds a privileged service identity, cross-session IPC, handle custody, restart policy and a Job-handle decision;
- neither choice may become a second HGC admission, retry, outcome or lane-release authority.

PM18 §3.2 is appropriately candid: when Broker and HGC both disappear or logoff closes the session's observer handles, no exact process observer is assumed to survive. A later session cannot reconstruct the old process object or its exit evidence from PID alone. Durable journal/output may support reconciliation, but missing evidence remains OutcomeUnknown/BlockedUnresolved. It does not claim post-logoff observation, automatic termination or safe resource reuse.

**Remaining stability gap:** PM18 §3.3 expressly excludes the persistent interactive server/model from the bounded CLI worker Job and states that its exact stop/unload behavior on session loss remains subject to a future adapter/resource contract. Thus the no-supervisor baseline does not establish what happens to an interactive server or model at logoff, nor prove that an unobserved server cannot continue holding device/driver resources. The no-warm-resume requirement makes retaining it unnecessary, but does not itself prove the process stops. Under PM18, once fresh observation is lost, the correct state is unknown/BlockedUnresolved, not ObservedPassiveResidency. This is honest but remains a release-level stability/availability gate.

QC does not recommend adding a service merely because it can survive logoff. PM18 has made a legitimate scope choice; PM must decide whether the explicitly accepted loss of observation, coupled with fail-closed blocking and owner-directed recovery, is sufficient for first-RC, or whether a separate session-loss lifecycle requirement is needed before acceptance.

### Area 3 — process and Job handle custody: PARTIAL

PM18 §§3.2–3.4 and §5.1 clearly separate:
- Broker ownership of the native process, primary-thread and Job control handles, process creation, resume/termination, descendants and raw output streams;
- HGC's limited duplicated process observer handle, `SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION`, with no terminate/suspend/resume rights;
- no HGC or independent-supervisor Job handle in this first-RC design;
- HGC/P6-A ownership of admission, outcome, retry, policy, lane and resource-release decisions.

The decision not to duplicate a Job handle is technically important. Under `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`, the last Job handle closing terminates the processes **associated with that Job**; an extra query-only Job handle would keep the Job open and change the last-handle behavior. Microsoft documents both the associated-process scope and last-handle rule in [Job Objects](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects) and [JOBOBJECT_BASIC_LIMIT_INFORMATION](https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-jobobject_basic_limit_information). PM18's prohibition on a duplicate Job observer handle is therefore consistent with its stated containment policy.

The CLI-only boundary is also explicit: the KILL_ON_JOB_CLOSE Job applies to bounded technical/CLI workers, not the persistent interactive server/model. This avoids silently changing interactive server lifetime to match benchmark-worker cleanup.

**Blocking lifecycle edge:** PR18 P6 §4.5.3 requires fault injection immediately after a successful suspended `CreateProcessW` and before durable child identity / Job assignment (P6B-T36 crash point 2). PM18 §5.2 item 5 orders process creation before `AssignProcessToJobObject`; item 6 returns `PreparedContainedWorkload` and the prepared identity to HGC only after the Broker has created, assigned, verified and durably recorded the child. Accordingly, if the Broker dies in the gap after successful suspended creation but before Job assignment:
- the child has not yet joined the Job;
- the HGC observer handle has not yet been returned;
- the Broker's process handle is lost with the Broker;
- closing the last Job handle does not terminate this child, because it is not yet associated with the Job.

Microsoft's Job Object documentation states that a new Job has no associated processes until assignment and that KILL_ON_JOB_CLOSE applies to processes associated with it. See [CreateJobObjectW](https://learn.microsoft.com/en-us/windows/win32/api/jobapi2/nf-jobapi2-createjobobjectw), [AssignProcessToJobObject](https://learn.microsoft.com/en-us/windows/win32/api/jobapi2/nf-jobapi2-assignprocesstojobobject), and [Job Objects](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects).

The child was created with CREATE_SUSPENDED, so QC does **not** claim it is computing or consuming GPU resources at that point. The precise defect is narrower: the process can remain suspended, unassigned and unobservable by HGC after Broker loss. It cannot be cleaned up by last-Job-handle close. The host must remain blocked and the attempt unresolved; PM18 does not state a specific owner recovery/disposition for this pre-assignment orphan. The current P6 T31/T36 contracts require exact child termination/reconciliation, but the selected no-supervisor topology has lost the only exact process handle in this crash window.

This is a high-severity process-lifecycle/availability gap, not evidence of a currently running target process. PM should require a documentary disposition for this crash window before final architecture acceptance. No particular new API mechanism is presumed or recommended by this QC report.

### Area 4 — five-state resource decision contract: PASS

PM18 §4 gives each state an entry/evidence rule and separately determines host stability, workload outcome, resource reuse and InteractiveReady:
- ExpectedWarmIdle;
- ObservedPassiveResidency;
- ActiveOrphanOrWork;
- UnknownOrUnstable;
- ExitedButResourceStateUnknown.

This directly honors the user's stability-over-warm-residency requirement. Stable, observable passive memory occupancy is not itself an active-compute signal or a reason to purge. It also does not release an unresolved lease, prove request completion, permit a new generation or prove InteractiveReady. Active or unobservable work blocks admission and reuse. Exact process exit does not prove GPU/Vulkan/device/driver hand-back. CPU policy restoration remains separately subject to P6-A process/descendant/output/OwnerSid checks.

PM18 §4.2 correctly distinguishes DXGI memory budget/usage from compute activity. Microsoft documents `DXGI_QUERY_VIDEO_MEMORY_INFO` as memory-budget/current-usage information, not execution telemetry: [DXGI_QUERY_VIDEO_MEMORY_INFO](https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_4/ns-dxgi1_4-dxgi_query_video_memory_info). PM18 also treats GPUView/ETW as diagnostic evidence rather than an always-on Boolean signal and declines to invent CPU/GPU thresholds or observation windows. Unknown or stale evidence maps to UnknownOrUnstable instead of a guessed zero.

The contract is PASS as a documentary design. The actual RX 6600M/Vulkan driver, process-attributed telemetry, observation freshness and resource hand-back remain explicitly unverified.

### Area 5 — HGC/Broker ProcessFactory split: PARTIAL

PM18 §§5.1–5.2 supplies a coherent proposed ownership and identity flow:
1. HGC/P6-B validates immutable workload, origin, lease, policy, executable, arguments, working directory, environment and model/runtime/profile.
2. HGC allocates ProcessExecutionId and binds it to the workload/attempt before Broker prepare.
3. A fixed authenticated typed IPC client submits the data-only workload; callers cannot supply factories, delegates, ProcessStartInfo, arbitrary commands or Broker endpoints.
4. Broker alone constructs/invokes its ProcessFactory and owns native process/thread/Job control handles and raw stream evidence.
5. Broker returns prepared identity/evidence; HGC checks it against the active attempt.
6. HGC creates DispatchId exactly once in durable ResumeThreadCallEntered and sends a matching durable ResumeBoundaryRecorded acknowledgement.
7. Broker calls ResumeThread only after that acknowledgement. Ambiguous/lost responses are reconciled against the same ProcessExecutionId/DispatchId, without fallback or blind retry.
8. Broker evidence is appended to HGC's authoritative attempt/outcome record; only HGC/P6-A may release the lease/lane after reconciliation.

The split correctly prevents Broker from becoming a second admission/outcome/retry authority. The PM18 change map also correctly acknowledges that pinned PR18 P6 §4.5.2 still says HGC-owned ProcessFactory. It does not claim that the predecessor source has already changed.

The pre-Job-assignment crash window in Area 3 means the full creation/ownership contract is not yet closed. In addition, the next P6 replacement should carry forward the explicit PR18 §4.5.3 constraints: dedicated Job creation, KILL_ON_JOB_CLOSE readback, no BREAKAWAY_OK or SILENT_BREAKAWAY_OK flags, and no CREATE_BREAKAWAY_FROM_JOB fallback. PM18 §3.3 adopts the kill-on-close behavior and §5.2 item 5 requires job-limit readback, but the adopted replacement paragraph does not enumerate all of these no-breakaway invariants. The unchanged P6 §4.5.3/ADR §5.2.4 source still contains them; this is a carry-forward precision requirement for the future controlled document delta, not a claim that the pinned source was edited.

### Area 6 — dependent-document coverage: PASS

PM18 §5.3 provides an explicit cross-document change map:
- P6 §4.5 changes to fixed BrokerProcessClient while preserving the data-only public interface;
- P6 §4.5.1 moves native process creation and ProcessStartCount to Broker;
- P6 §4.5.2 replaces the HGC-owned ProcessFactory wording;
- P6 §4.5.3 separates HGC/P6-A journal/policy recovery from Broker process/Job/descendant/output custody;
- the no-handoff oracle and P6B-T30–T36/T43 move native process instrumentation to Broker while HGC retains request/attempt/DispatchId/outcome ownership;
- ADR §5.2.4 retains the suspended-create/Job/ResumeThread order but identifies Broker as native creator/handle owner;
- Engineering Rolling Slate §17.4 and linked §18 test accounting are identified;
- the pinned Crosswalk has no ProcessFactory-specific ownership statement;
- GT-08/GT-09 route IDs/classification are preserved, with only future cross-reference changes if they explicitly name the factory owner.

The source readback supports the map. Pinned PR18 P6 §4.5.2 (blob `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`) still registers the production ProcessFactory inside HGC/P6-B. Pinned Engineering Rolling Slate §17.4 repeats that predecessor ownership. PM18 accurately labels both as unchanged inputs pending a future PM-controlled revision; it does not silently follow or mutate PR18.

The PR16 Qwen35Inference source remains a candidate implementation input, not an already protected Broker route. Its pinned runner calls `Start-Process` in `Invoke-LoggedCommand` (PR16 blob `b595a0b8904e8519843f42d7a20f677d960520e0`, around line 161); the pinned Qwen4 lifecycle also calls `Start-Process` (blob `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`, around line 222). The Route Inventory correctly classifies GT-08 and GT-09 as process-based inference benchmarks requiring future P6-B/Broker interception. PM18 does not claim these sources are already protected or alter PR16.

This PASS is for the completeness and truthfulness of PM18's proposed change map. It does not mean the dependent PR18/Engineering documents are already reconciled; their old text remains an open predecessor until PM authorizes a controlled documentary revision.

### Area 7 — scoring worksheet: PASS

PM18 §6 adopts the complete Design OM-ORD-025 rule [8144200145]. It specifies repetition means within each applicable case first, then equal averaging of applicable case means within each dimension. It rejects run-level pooling and repetition-count weighting. It freezes exactly one C2 variant before execution, keeps the minimum two repetitions per case and three for C4/C5, predeclares additional primary repetitions, excludes post-hoc DIAGNOSTIC_ONLY runs, and blocks results where required runs or adjudication are missing/unresolved.

The adopted Design report also supplies the fixed six-case/five-dimension N/A matrix, 0–4 anchors, seven critical-failure classes, blinded two-reviewer process, initial-score retention, adjudication/disagreement rules and worksheet evidence fields. A one-reviewer result is labelled SINGLE_RATER/PROVISIONAL and is not represented as independently adjudicated promotion-grade evidence. PM18 keeps the 25/20/20/20/15 weights and the existing promotion gate unchanged: every dimension at least 3.0/4, zero critical failures, and candidate weighted score no more than five points below baseline. No scores were generated and no model was promoted.

### Area 8 — open gates and truthfulness: PASS

PM18 §7 is explicit that this revision does not close:
- WFP ALE installation/testing and the same-user standalone CLI residual;
- current Open WebUI provider/endpoint/request mediation;
- adapter/version-specific cancellation proof;
- P6-A ACL/journal/OwnerSid/owner-thread/policy restoration;
- actual target Broker/process/descendant/output/Job/GPU/Vulkan/driver state;
- installed baseline/candidate model/runtime/profile identity;
- the hash-closed offline dependency manifest, staged set, no-network preflight, semantic pack, 72-hour offline demonstration and release acceptance.

The offline dependency manifest and the 72-hour demonstration remain separate release gates inherited from the predecessor decisions. PM18 does not claim either has executed. PR16/18/19, target state and runtime qualification remain untouched.

### Area 9 — overall recommendation: PARTIAL

PM18 is internally coherent as the current first-RC documentary proposal, provided its remaining recovery gap is not mistaken for a solved safety or lifecycle guarantee. QC recommends:
1. Preserve PM18 as the current proposal; keep final architecture acceptance withheld.
2. Make an explicit PM disposition for the Broker-death window after suspended CreateProcessW but before Job assignment and before HGC receives an observer handle. State whether that outcome is a permanently blocked/manual-recovery case until owner-directed restart, or whether PM requires a different independently auditable containment/observation boundary in a later proposal. Do not claim that Job-close will kill a process not yet assigned to the Job.
3. State the first-RC session-loss policy for the persistent interactive server/model. If no independent supervisor remains selected, specify that loss of all same-session observers results in Unknown/BlockedUnresolved and define the operator-facing safe recovery boundary. Do not assert post-logoff observation or device safety.
4. In the next PM-owned P6/ADR/Engineering document revision, preserve the exact no-breakaway Job requirements from pinned P6 §4.5.3 and ADR §5.2.4, alongside the new Broker ownership.
5. Keep all target, implementation, test, cancellation, offline, qualification and release gates behind separate PM authorization.

## 4. Evidence and exact pins

### PM/QC authority
- PM18 comment [8144576273](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144576273), commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`.
- PM17 [8143985035](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143985035), commit `cd68fa55a31094150a06c16b16b1e9c483bb6624`, blob `8f4148875808b34fa67dbb45e933effec736d3b0`.
- PM16 [8143478903](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143478903), commit `8d10a160f182d3da412291ae576df8076779dad3`, blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`.
- PM15 [8142358485](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142358485), commit `32f0bc2fa9da1a1cacbd918d9e48014afcf5cc11`, blob `4b612e022af934fd574574512d17d8f0059f7d26`.
- PM14 [8141971808](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141971808), commit `3608c6fe635f5b8b4288ce11249d7e66aafb9185`, blob `042a3b6b4c5a7132dd8809f2b0f991c081b53528`.
- QC-007 receipt [8143850628](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143850628); report [8143885621](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143885621), commit `ab2bd07e213b19ba2673530c2161e0f7a560dc60`, blob `f394ca1933f634c9bf2a761652bf3f00bdc0090d`.
- QC-008 dispatch [8144836032](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144836032); PM post-dispatch audit [8144860795](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144860795); QC independent receipt PASS [8144920683](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144920683).
- Engineering OM-ORD-024 receipt/report [8144213443](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144213443) / [8144442700](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144442700), PARTIAL documentary contract only.
- Design OM-ORD-025 receipt/report [8144180062](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144180062) / [8144200145](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144200145), COMPLETE as the bounded scoring supplement.

### Live refs and continuity
- Main `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.
- PR #9 open/draft/unmerged head `651f7a292fe3a5cda03d51d078fd64a778e86785`, base `7e4764ae7cb26f31debb9ca440d52af37dd91248`; PM_STATE `f61cd49b7b620a6a14b7adfe560992ae6a7e816a`; Continuity Index `c6497fbf9f66ec02b96c251b2c89e9eeb743a211`; Continuity Context `798182b0335d863588e621149ba1f6e7db9a3437`.
- PR #16 open/non-draft/unmerged head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, base `64e15eebab04608872ad076198a9189541f9000f`, 30 changed paths.
- PR #18 open/draft/unmerged head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`, five changed paths.
- PR #19 open/draft/unmerged head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`, ledger blob `9d3c0af772d26b503f69f406c52288edd1a6e679`.

### Reviewed dependent source blobs
- PR18 P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`; ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`; Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`; Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`; Engineering Rolling Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.
- PR16 PipelineEngine `6259a777ffdb7e073d5593e6fd391ee27d1e9112`; ExecutionCampaignEngine `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`; Qwen35Inference runner `b595a0b8904e8519843f42d7a20f677d960520e0`; Qwen4 lifecycle `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`; PipelineRunner `fbba9dbefec2f4ddc9751efb11bd009d60e170cf`; ExecutionCampaign manifest `6163450337bd35baa21ba3651c620cd84db545b6`; TaskScaleDrift runner `a3645d3733389840e37c44daa7329c976104b9fc`; TaskScaleDriftUtilities `f1a7196f988ac86097911abf835cda69de01e249`; supplemental Qwen3.6 lifecycle `4f597c656ad7f2f5200605161d8c20335f1069f2`.
- Canonical main ChatEnvironment `eecf6ae01153a0b367dc4e9ab8702336c6a604b3`; PipelineRunner `f0300688838e9235346252f3e77ffc610676f485`; PipelineEngine `08b8c922af5af79ea42392de2ce3bff56c2eefa6`; KoboldCpp `9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43`.

## 5. Scope and preservation

This assessment is limited to the exact PM18 revision and pinned documentary/source set above. No implementation, prototypes, tests/harness/CI construction or execution, target/workstation/process/service inspection, Open WebUI data/config/log/endpoint inspection, API/server/runtime/model operation, download/install/build/launch/inference/qualification, power/provisioning, RAG/`E:\RAG`, benchmark/queue/campaign activity or modification, PR #9/#16/#18/#19 or canonical-main edits, merge, release or Executioner work was performed or authorized.

Preserve PM14/15/16/17/18, PR #9/#16/#18/#19, model/runtime identities and qualification history, Open WebUI data, `E:\RAG`, and the prepared 72-job campaign. PM alone retains final architecture acceptance and all subsequent implementation/target/release authorization.
