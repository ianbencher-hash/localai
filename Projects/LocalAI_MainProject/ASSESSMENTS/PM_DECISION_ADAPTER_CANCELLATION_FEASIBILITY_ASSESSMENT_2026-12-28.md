# PM Decision 2026-12-28-12 — bounded adapter-cancellation feasibility assessment

**Document ID:** PM-DECISION-2026-12-28-12  
**Status:** Read-only Engineering assessment authorized through OM; no implementation, tests or target operations authorized.  
**Controlling architecture direction:** PM Decision 2026-12-28-11, blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`, Issue #5 comment 8138003573.

## 1. QC report received and disposition

PM has received and reviewed QC-ENG-ARCH-005, delivered under OM-ORD-014 at Issue #5 comment 8138483411. The canonical report is `Projects/LocalAI_MainProject/QC/EngineeringArchitectureReview/QC_ENGINEERING_STEWARD_FEASIBILITY_OMORD014_REVIEW_2026-12-28.md`, branch `qc-source-inventory-2026-12-27`, blob `c9aa5d10076266e9348247d9a3ac06c6c0f56b3b`. QC receipt is comment 8138384898; OM-ORD-014 is comment 8138355822.

PM accepts QC-ENG-ARCH-005 as the completed, independent static/document challenge required by OM-ORD-014. Its overall **PARTIAL** disposition is accepted as a QC finding, not as final architecture acceptance. Same-OwnerSid AC/DC restoration is PASS at architecture-boundary level only. The remaining areas are PARTIAL, with target/runtime behaviour NOT DEMONSTRATED where applicable. All negative-test oracles remain proposed and unexecuted.

The material unresolved matters remain:
- P6 still places ProcessFactory inside HGC and does not encode the later F/D authority/lifecycle boundary.
- Broker/service placement, child isolation, user logoff, process-creator-death and independent Broker/Steward recovery are not proven.
- Security 4688/4689 records are conditional corroboration, not standalone LocalAI exact-exit proof.
- The SYSTEM bootstrap/fixed-slot/Provisioner rights matrix needs reconciliation; TPM/CNG signing and anti-rollback details remain provider- and target-unverified.
- No adapter has a verified graceful-stop/cancellation contract. A disconnected HTTP stream alone is not proof that a generation stopped.

No source or target validation is implied by the QC report.

## 2. Decision

PM authorizes OM to register and dispatch a **separate, bounded, read-only Engineering assessment**, using the next available order identifier (expected OM-ORD-017). Engineering must acknowledge the exact dispatch pins before beginning and report directly to PM.

The assessment is sequenced **before** the next broad F/D architecture-refinement order. It will establish what the existing interactive adapters can actually promise about request-specific cancellation, so Design and Engineering do not encode an unsupported Stop contract into the next architecture revision.

This decision does not expand or reopen OM-ORD-014. It does not select an adapter, prove a runtime feature on the target, accept the F/D design as final, or authorize any source correction or implementation. After Engineering delivers its note, PM/OM will decide the scope and departments for the broader architecture-refinement order and its later targeted QC review.

## 3. Required Engineering assessment

The assessment is limited to repository source, exact upstream source/version material and public technical documentation. It must distinguish verified source behaviour, documented API capability, inference and target-unverified assumptions.

### A. RustingStrata v1.8.9

Assess the exact v1.8.9 request path, including:
- How HTTP client disconnect is detected and where the normal Runner path observes it during prefill and decode.
- What happens when disconnect occurs during a long prefill, during decode, after the final token, or while a request is waiting for a slot/queue.
- Whether Qwen3.6 and Qwen4 model routes use the normal Runner or a Runner::Own/backend path. Do not generalize normal Runner behaviour to Runner::Own without source evidence.
- The distinction between a client-side HttpClient cancellation/disposal, server-observed disconnect, generation-loop termination, GPU slot release and an authoritative terminal outcome.
- Whether the available slot/status endpoints can reconcile the exact active generation, and what identity limitations remain.

Assess whether a PowerShell 5.1 / .NET Framework 4.8 adapter can reliably close/abort the active HTTP exchange, how asynchronous cancellation and response/stream disposal behave, and what can be observed by the server. A transport disconnect must not be relabelled as CancelConfirmed.

### B. KoboldCpp

Assess exact-version API support for:
- Native `POST /api/extra/abort` using `genkey`, and the native generation/check request identity contract.
- Whether a `genkey` can be sent and preserved through `/v1/chat/completions` or the compatible `/chat/completions` route, rather than assuming that support from the native endpoint applies to the OpenAI-compatible route.
- If native API fallback is required, the prompt, chat-template, system/user-message, tool-call, reasoning, stop-sequence, JSON/grammar, streaming and usage consequences for current LocalAI workflows.
- Whether a request-specific abort can be safely mapped to HGC DispatchId without affecting another request.

The user's installed KoboldCpp version is not currently established by the reviewed evidence. Do not claim installed-version compatibility or inspect the target workstation under this order. Pin the exact official release/source and API documentation used for each candidate compatibility conclusion. Do not assume an unkeyed global abort is safe merely because the architecture intends one lane; identify all isolation/no-bypass/no-hidden-queue prerequisites and residual races.

### C. Cancellation outcome contract

Recommend an adapter-neutral contract bound to the full request identity (RequestId, AdmissionAttemptId and DispatchId), with at least:
- `CancelRequested`: authenticated cancellation accepted for the exact dispatched generation.
- `CancelConfirmed`: only after adapter-specific, authoritative evidence and reconciliation establish that the exact generation has stopped and its server-side resources/slot are released.
- `OutcomeUnknown`: the request may have stopped, but the exact terminal state cannot be established. No blind retry or new admission may be derived from socket closure alone.

Keep request cancellation, model unload, server shutdown and forced process termination as distinct operations and outcomes. Identify when `CancelPending` is necessary as an intermediate UI state. Preserve HGC as the sole admission/outcome authority and the one-generation lane.

### D. Compatibility and future proof requirements

Provide:
- A runtime/backend/endpoint/version compatibility matrix, including explicit unknowns for installed target versions.
- A route map for the current PipelineEngine/KoboldCpp path and Qwen/RustingStrata paths in the pinned implementation snapshot.
- The minimum decisive future test oracles for prefill cancellation, decode cancellation, Runner::Own, Qwen model route mapping, slot release, late response, repeated cancellation, request identity, adjacent-request isolation, queue/bypass rejection, KoboldCpp genkey isolation and native-API prompt/feature parity.
- Every test clearly labelled **PROPOSED / UNEXECUTED**, with the evidence needed to pass or fail. Do not build or execute a harness.

The note must state whether an adapter-only solution appears feasible, whether a runtime API extension appears necessary, or whether neither conclusion is established. Do not presume a RustingStrata modification or custom runtime API is required or unnecessary.

## 4. Exact review inputs and pins

### Controlling PM/QC records
- PM Decision 11: Issue #5 comment 8138003573; decision blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`.
- QC-ENG-ARCH-005 report: Issue #5 comment 8138483411; canonical report blob `c9aa5d10076266e9348247d9a3ac06c6c0f56b3b`.
- QC receipt: Issue #5 comment 8138384898.
- OM-ORD-014 dispatch: Issue #5 comment 8138355822.
- Engineering OM-ORD-013 note: Issue #5 comment 8137499017.

### Implementation candidate source snapshot

PR #16 remains open, non-draft and unmerged at head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`. It is candidate source, not proof of installed target state. Relevant blobs:
- `LocalAI/Launcher/Engine/PipelineEngine.ps1`: `6259a777ffdb7e073d5593e6fd391ee27d1e9112`
- `LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1`: `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`
- `LocalAI/Launcher/Modules/Qwen35Inference/run.ps1`: `b595a0b8904e8519843f42d7a20f677d960520e0`
- `LocalAI/Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1`: `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`

### RustingStrata source

RustingStudio/RustingStrata tag `v1.8.9`, tag commit `ed5371e77f34721dbcc9ad2bb9c1689fd6be7d8a`:
- `src/main.rs`: `cb74e7a5c4bba040606098dfe64332b8b3dc5ce8`
- `src/serve.rs`: `cc912fda9ff8758d9150bbd99b41b7aac08f3b63`

These are review leads, not a PM conclusion that any route is safe to advertise.

### Architecture baseline

PR #18 remains open, draft and unmerged: branch `engineering-architecture-slate-2026-12-27`, head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. Five blobs:
- ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`
- Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`
- P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`
- Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`
- Engineering Rolling Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`

OM must re-fetch PR states, heads, bases, changed paths and each required blob at dispatch and Engineering must independently re-fetch before beginning. Stop if any pin differs; do not substitute a newer PR head or source snapshot without PM/OM re-pinning.

## 5. Preserve / stop boundary

This is read-only source/documentation feasibility work only. No:
- source edits to PR #16, PR #18 or any other branch;
- implementation, adapter prototype, API/server modification, test harness, test execution or benchmark;
- target workstation/runtime inspection, process/API operation, server launch/stop, model load/inference or runtime install/build/download;
- provisioning, power policy, ProgramData, Mutex, ACL, CNG, TPM, key or service/session operation;
- queue/campaign/qualification change or execution, RAG/\`E:\RAG\` modification, merge, release or Executioner activity.

Preserve the F-via-D architecture-refinement direction without final acceptance. HGC remains the sole host-wide admission and outcome authority; no direct runtime bypass, hidden queue or parallel server slot may override it. No per-request Stop promise is permitted until the exact adapter can cancel and reconcile the request. A disconnected HTTP stream is not proof of cancellation. Keep same-OwnerSid power restoration and benchmark-only processor policy unchanged.

**Next control point:** Engineering delivers one concise evidence-led note directly to PM under OM-ORD-017 (or the next identifier OM assigns). PM then decides the architecture-refinement order. A targeted QC review remains mandatory after the revised architecture documents are submitted.