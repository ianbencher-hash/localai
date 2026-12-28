# PM Decision 2026-12-28-11 — runtime topology reconciliation and R1 architecture direction

**Document ID:** PM-DECISION-2026-12-28-11  
**Status:** Architecture direction selected for refinement; final architecture acceptance and implementation remain withheld.  
**Controlling predecessor:** PM Decision 2026-12-28-10, runtime and execution-architecture alternatives review.

## 1. Decision

PM has independently reconciled:
- Engineering OM-ORD-016 assessment, Issue #5 comment 8137878754;
- Design OM-ORD-015 assessment, Issue #5 comment 8137926638;
- Engineering receipt 8137845841;
- Design receipt 8137799117;
- the exact PR #18 architecture revision and the implementation-source snapshot identified by Engineering.

**PM accepts the convergent recommendation to refine R1 around Option F deployed initially through Option D:**
- persistent local inference server(s) for interactive generation and fixed conversational workflows;
- separately supervised bounded CLI/process workers for formal benchmark, qualification and other process-based workloads;
- one authoritative HGC / Generation Gateway for eligibility, host-wide generation admission, request identity, dispatch and outcome reconciliation;
- a same-user-session Runtime/Process Broker as the preferred first ownership/deployment hypothesis for this single-user Windows desktop, separate from the UI/request coordinator.

This is a **direction for architecture refinement**, not final architecture acceptance, not a runtime selection, and not implementation/migration authority. Design/Engineering have identified a better fit to the actual workload topology; target compatibility, process recovery, request cancellation and the exact broker design remain open.

This decision supersedes PM Decision 09's assumption that a Windows-service Host Process Steward should be the default owner of all process/runtime activity. It does **not** discard the process-lifecycle guarantees established in PM Decision 09/PM04. Exact ownership, containment, crash reconciliation and terminal evidence remain mandatory wherever a CLI worker or server child is process-launched.

## 2. Independent reconciliation and source evidence

The departments independently reached the same central diagnosis:
- Engineering: the complexity is not primarily caused by the inference engine. It arises from different execution classes sharing generation capability without one enforceable admission/ownership boundary.
- Design: the process-lifecycle problem is being applied too broadly across interactive persistent-server requests and formal CLI workloads.

The source evidence supports that diagnosis. In Engineering's identified PR #16 candidate snapshot at head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, the shared PipelineEngine adapter makes HTTP requests to a persistent KoboldCpp-compatible server; it does not create a new inference process per interactive generation. The inspected snapshot also contains separate direct paths for Qwen HTTP, campaign, TaskScale/qualification and CLI benchmark work. Exact source blobs independently fetched during PM review:
- PipelineEngine.ps1 — `6259a777ffdb7e073d5593e6fd391ee27d1e9112`
- ExecutionCampaignEngine.ps1 — `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`
- Qwen35Inference/run.ps1 — `b595a0b8904e8519843f42d7a20f677d960520e0`
- Qwen4RustingStrataLifecycle.ps1 — `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`
- TaskScaleDrift/run.ps1 — `a3645d3733389840e37c44daa7329c976104b9fc`
- StandaloneBenchmarks/run.ps1 — `672633e149384e72056e2292ac0de63ff3d73076`

**Important evidence limitation:** PR #16 is open, non-draft and unmerged. It is a candidate source snapshot, not proof that these exact implementation paths are currently installed or merged into canonical main/the target workstation. This assessment must not be used as a target-state claim.

Engineering further found that the pinned architecture documents describe a shared HGC/Generation Gateway/P6 chain, but the inspected candidate implementation call sites still include direct HTTP and process routes. The intended common admission boundary is not yet proven to exist or to cover every route.

## 3. Architecture responsibilities

1. **Interactive inference:** ordinary chat, RPG and supported fixed conversational stages use persistent local runtime server processes. No per-message CLI launch. Existing KoboldCpp and RustingStrata server paths are the first compatibility candidates; llama.cpp server/router is conditional on exact installed-build capability. A different inference engine is not selected.
2. **Request admission:** one HGC/Generation Gateway remains authoritative across interactive server HTTP and formal process workloads. It performs intrinsic eligibility before Busy, enforces one host-wide generation lane, allocates RequestId/AdmissionAttemptId/DispatchId at the defined boundaries, rejects Busy fail-fast, prevents hidden queues and reconciles OutcomeUnknown without blind retry. No direct server port or alternate route may bypass it.
3. **Runtime/process ownership:** evaluate a same-user-session Runtime/Process Broker as the separate long-lived lifecycle owner for persistent servers and bounded CLI workers. It is separate from the UI/request coordinator. The Broker receives authenticated typed requests; callers cannot supply arbitrary executables, delegates or runtime secrets.
4. **Formal CLI work:** GT-08/GT-09 and other process-based benchmark/qualification operations remain bounded, immutable-identity process workloads. They require exact process ownership, suspended creation where required, containment, descendant tracking, durable evidence, actual handoff identity, confirmed exit and fail-closed recovery. A persistent chat server does not remove these requirements for CLI workers.
5. **Processor policy:** preserve one active benchmark processor-policy lease and the existing benchmark/qualification classification. Ordinary chat/RPG never applies benchmark-only processor settings. AC/DC restoration remains restricted to the originating authorized OwnerSid. The Broker does not gain additional power-policy authority merely by owning runtime processes.
6. **Resources:** a persistent interactive model can occupy GPU/CPU/RAM while a CLI workload begins. The architecture must specify and verify an explicit model unload/stop or frozen resource prerequisite before formal benchmark/qualification work. Runtime queueing/parallel slots cannot override host admission or introduce hidden waiting.

## 4. Broker placement and unresolved recovery

The same-user-session Broker is the **preferred hypothesis to refine**, not a verified or unconditional selection. It is proportionate to a single-user Windows/GPU desktop and avoids making interactive GPU/runtime access depend on an assumed Session 0 service arrangement. A Windows service remains a conditional alternative only if a demonstrated requirement exists for unattended operation across user logoff, cross-session ownership or a security boundary that the user-session Broker cannot satisfy.

The user-session Broker is not a cure for its own failure:
- it does not automatically survive user logoff/session termination;
- it can fail while a server or CLI child is active;
- moving the Broker to the interactive session does not itself prove exact process exit, recover a destroyed Job Object, or close the create-to-assignment evidence gap;
- where exact child/attempt state cannot be proven, the host remains BlockedUnresolved. No new generation or processor-policy restoration is permitted until the defined recovery conditions are met.

Design/Engineering must specify user logoff as an explicit lifecycle boundary and prove how in-flight work is stopped/reconciled before the Broker exits. Do not silently assume processes die cleanly at logoff. Retain independent-exit-witness Model C as deferred, not mandatory by this decision; if the Broker cannot provide sufficient recovery, bring alternatives back to PM rather than quietly adding another trusted component.

## 5. Cancellation, Ctrl+C and server lifecycle

The following remain distinct:
- **Cancel this request:** Ctrl+C/UI Stop becomes an authenticated, typed cancellation request bound to RequestId, AdmissionAttemptId and DispatchId. The adapter must cancel that exact generation and prove it stopped before returning CancelConfirmed.
- **Unload model:** releases model GPU/RAM/KV state after active work drains; it does not cancel a request and does not stop the listener.
- **Stop server/runtime:** rejects new work, resolves or explicitly cancels active requests, persists interrupted evidence, stops the exact server process and confirms exit.

No runtime may advertise reliable per-request Stop without a tested request-specific cancellation contract and authoritative acknowledgement. Until then the UI must use CancelPending/OutcomeUnknown semantics, or explicitly offer whole-server shutdown with a warning that all work on that server is affected. A disconnected HTTP stream is not proof of cancellation.

Version-specific known gaps from the two assessments remain:
- KoboldCpp documents a native request-abort route with genkey, but the inspected existing PipelineEngine adapter uses non-streaming OpenAI-compatible chat completion and does not send/use that genkey. Integration and exact installed-version proof are absent.
- RustingStrata v1.8.9 documentation does not establish an equivalent per-request abort route; model unload is not request cancellation.
- llama.cpp upstream has relevant cancellation/router facilities, but upstream master documentation does not prove they exist in the project's installed b13604 build.
- The proposed Ctrl+C flow is front-end capture → authenticated typed IPC → Broker/adapter stop; do not assume a console signal reaches a service-owned child. No universal graceful-stop interval is approved.

## 6. Runtime migration disposition

**No inference runtime migration is selected or authorized.**
- First investigate and close the common gateway/cancellation/ownership gaps using the existing local server paths.
- KoboldCpp and RustingStrata remain candidates, each with version-pinned capability limits.
- llama.cpp server/router remains conditional on exact installed build support and model lifecycle behavior.
- Ollama is a possible later compatibility study, not an R1 replacement decision. Its Windows/Vulkan documentation does not prove this exact RX 6600M, model, sidecar, template, reasoning, helper-model or semantic compatibility.
- vLLM is excluded from the current Windows-native candidate set absent a concrete supported Windows/WSL + AMD RX 6600M path.
- No desktop-GPU proxy numbers, generic GGUF support claims or vendor statements substitute for the exact target evidence.

The target remains Windows-first, HP OMEN RX 6600M mobile / Vulkan. Quality and semantic behavior are primary; speed is secondary. A runtime change requires exact model/workflow requalification, not transfer of existing qualifications.

## 7. Mandatory conditions for the next architecture revision

The next Design/Engineering revision must contain:
1. One complete route map showing every interactive, fixed-workflow, campaign, qualification, Qwen and CLI generation path and its admission authority; identify and close all direct bypasses.
2. A clear separation of UI/request coordinator, HGC admission, Runtime/Process Broker, persistent server(s), and CLI worker lifecycle.
3. A broker/service/user-logoff and crash matrix; exact server and child process identity/exit evidence; Job Object/descendant strategy; all pre/post-handoff uncertainty states.
4. Adapter-specific cancellation contracts, including Ctrl+C, request cancellation, unload and server shutdown as separate transitions.
5. No-hidden-queue / no-parallel-slot bypass policy and authoritative Busy/OutcomeUnknown oracles.
6. One-generation lane and benchmark-only processor policy across all supported routes, with same-OwnerSid restoration unchanged.
7. Broker IPC authentication and child privilege/resource isolation, protected runtime admin endpoints and model-storage access.
8. Exact-version capability matrix for KoboldCpp, RustingStrata and any llama.cpp router candidate; do not use current upstream master to assert features in installed binaries.
9. User-session GPU/Vulkan/storage/logoff compatibility proof plan, with explicit target unknowns for RX 6600M.
10. Resource arbitration between persistent interactive model residency and CLI benchmark/qualification.
11. Migration/coexistence/requalification/rollback strategy that preserves model/sidecar hashes, historical evidence, runtime IDs, qualification envelopes and the prepared 72-job campaign.

## 8. QC and existing OM-ORD-014

The already-directed OM-ORD-014 QC review of the OM-ORD-013 service-Steward feasibility note remains in force and unchanged. It is still useful for the service-vs-user-session comparison and the exact process-lifecycle issues that remain for CLI workers. It does not constitute QC acceptance of the F/D user-session Broker architecture; a targeted QC review of the next architecture revision will be required after that revision is submitted.

OM must re-fetch the note and exact source pins before dispatch and obtain the QC receipt. No repeat Design or Engineering assessment of the already-submitted OM-ORD-015/016 reports is required to reconcile this decision.

## 9. Exact source and report pins

PR #18 is independently verified at issuance: open, draft, unmerged; branch `engineering-architecture-slate-2026-12-27`; head `e77ed09c41971d3208715ead26d22c0dda7e1eba`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; exactly five changed Markdown files:
- ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`
- Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`
- P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`
- Route inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`
- Engineering slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`

Reports:
- PM Decision 10 and dispatch: Issue #5 comment 8137693674.
- OM-ORD-015 dispatch: 8137758520; Design receipt: 8137799117; report: 8137926638.
- OM-ORD-016 dispatch: 8137759036; Engineering receipt: 8137845841; report: 8137878754.
- Previous QC-ENG-ARCH-004 / PM07 service-Steward review: 8136332060.
- PM Decision 09 / previous Model A direction: 8136839526.
- Engineering OM-ORD-013 feasibility: 8137499017.
- PM referral for OM-ORD-014: 8137577465.

The PR #16 implementation snapshot cited by Engineering is open, non-draft and unmerged at `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; do not confuse it with canonical main or the target-installed state.

## 10. Authorization and stop boundary

This decision authorizes only the architecture-direction change and further documentation/review planning. It authorizes no source correction, implementation, test/harness construction or execution, runtime download/install/build/launch, target inspection/experimentation, API/process operation, model load/inference, service or user-session provisioning, Windows power operation, ProgramData/Mutex/ACL/CNG/TPM/key work, benchmark/qualification/queue/campaign execution or changes, RAG or E:\\RAG changes, state migration/reset, merge, release or Executioner work.

PR #18 remains open, draft and unmerged. The accepted Design v0.1 goal-line remains unchanged. Existing model/runtime identities, qualification results and benchmark plans remain unchanged. The prepared 72-job campaign is untouched.

**Stop point:** OM records this PM disposition and maintains the outstanding OM-ORD-014 QC track. PM will issue the next bounded correction/review order after the QC evidence and the next architecture refinement are available.
