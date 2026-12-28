# PM Decision 2026-12-28-13 — requirements-led F/D architecture refinement for the first offline release candidate

**Document ID:** PM-DECISION-2026-12-28-13  
**Status:** Bounded Design and Engineering architecture/documentation refinement authorized through OM. No implementation, tests or target operations authorized.  
**Controlling architecture direction:** PM Decision 2026-12-28-11, Option F deployed initially via Option D.  
**Predecessor feasibility assessment:** OM-ORD-017, completed Engineering report, Issue #5 comment 8139501418.

## 1. Decision and strategic correction

PM has reviewed Engineering's completed OM-ORD-017 report, delivered at [Issue #5 comment 8139501418](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8139501418). The report's disposition is **PARTIAL FEASIBILITY**.

The report establishes:
- RustingStrata v1.8.9 routes the candidate Qwen3.6 and Qwen4 architectures through its normal shared Runner, not Runner::Own. Disconnect is observable, but long prefill is not interrupted; non-streaming decode checks periodically; exposed slot/health state is not directly correlated to HGC DispatchId.
- KoboldCpp v1.127.1 source preserves an opaque genkey through its OpenAI-compatible chat route and exposes a keyed abort endpoint in a strictly serialized, non-batched mode. Its abort response is not durable request-terminal proof; queued abort state is a single pending key, and batch/TLS/disconnect paths have important limits.
- The installed KoboldCpp version is not established. The report is source/documentation evidence, not target proof.
- A cancellable .NET Framework 4.8 / PowerShell 5.1 HTTP adapter appears technically feasible to initiate cancellation, but no common adapter can yet truthfully promise CancelConfirmed across the current runtime routes. CancelPending and OutcomeUnknown must remain real states; neither a socket close nor an abort acknowledgement alone proves terminal completion.

PM accepts this report as the completed OM-ORD-017 deliverable. It does not authorize implementation, API extension, tests, target validation or per-request Stop claims.

**PM now changes the next work priority:** stop broad searches for alternative inference software. The next architecture refinement must begin with the product and operating requirements of the first offline release candidate, then specify the smallest F/D architecture that can satisfy them. We will not redesign the whole future platform before delivering a usable chat/RPG and benchmark workflow.

This is not a rejection of PM Decision 11. Option F via Option D remains the architecture-refinement direction. This decision narrows and product-anchors the next refinement.

## 2. First release-candidate objective

Define the first RC as a **single-user, Windows-first, offline-capable LocalAI workstation** that can:

1. Open a supported local chat interface and conduct useful multi-turn conversations through the actual supported product pipeline.
2. Expose at least one of the user's already-held Qwen candidates as a selectable interactive chat model, using a pinned current local runtime path; retain the existing decent baseline as a fallback.
3. Run one coherent, stateful RPG workflow through the same supported conversational route, preserving the agreed session facts/state across turns.
4. Run a compact and representative quality benchmark pack through the same generation route used by chat/RPG, so the measurements reflect the actual product.
5. Run separate technical/throughput benchmarks that require CLI or exclusive GPU resources without overlapping an interactive generation or leaving the machine in an ambiguous server/model state.
6. Operate for several days without Internet access after all required artifacts have been staged and verified locally.

"At least early-days ChatGPT" is the user's product-quality aspiration, not an assertion that any current model already achieves equivalence. Design must turn this aspiration into observable behavioural criteria and a compact evaluation rubric, not a marketing label.

The RC does **not** require a full RPG engine, every model/runtime option, every future route, all 72 prepared campaign jobs, cross-session/service availability, a universal per-request Stop feature, or final TPM/CNG/independent-witness recovery architecture.

## 3. Required First-RC product contract

Design and Engineering must jointly preserve these outcomes and make any disagreement explicit.

### 3.1 Interactive model and chat

- Use the existing local runtime families first. Do not recommend a runtime migration or broad alternative-software survey as part of this order.
- Map the existing chat entry point and the current KoboldCpp-compatible route to one supported request/admission path.
- Bring one exact Qwen candidate into that ordinary chat path. Engineering must compare the available Qwen3.6 and Qwen4 candidate routes from the pinned source and recommend the smallest credible RC candidate. Do not claim the candidate binary/model is installed or target-validated merely because repository source contains a route.
- Keep the current decent baseline available as a fallback; do not discard, overwrite or silently change its model/runtime identity or historical qualification.
- Chat and RPG responses should leave the interactive server process running, the selected model loaded, and the server idle/ready for the next turn. Do not restart the runtime after every message.

### 3.2 RPG workflow

Define one complete, bounded first-RC scenario and acceptance rubric, not the entire future RPG system. At minimum, specify continuity for chronology, location, inventory, money and payer, relationships, and established facts; distinguish persistent session state from ordinary conversational context; and define how the session resumes after the application or workstation is restarted.

RPG model quality must be evaluated through the same model adapter and route used for normal chat. No separate benchmark-only prompt path may stand in for actual RPG operation.

### 3.3 Benchmark classes

Separate the benchmark product into two operational classes:

**Conversational quality benchmarks**
- Use the same supported interactive server, model route, templates and adapter as chat/RPG.
- Keep the server process and model loaded during the pack.
- On completion, record the result and return the interactive server to loaded-idle/ready state.

**Technical / CLI benchmarks**
- Acquire exclusive HGC generation and benchmark-resource ownership.
- Drain interactive work; unload the model or stop the server when required to release GPU/CPU resources. Document which condition each benchmark requires and how it is confirmed.
- Run the bounded worker and reconcile exact process/descendant exit, output/evidence completion and benchmark-policy restoration.
- Reinitialize the intended interactive runtime/model, perform a defined readiness check and return to interactive-ready state.
- If the worker, server, output, resource release or processor-policy state is unresolved, remain BlockedUnresolved. Do not claim a successful return to service.

Do not schedule repeated identical baseline batches without a changed model, runtime, prompt, configuration or evaluation question. Propose a compact differential pack that compares the baseline and the selected Qwen candidate on instruction following, multi-turn coherence, context/fact retention, RPG continuity, refusal calibration and relevant technical performance. Keep the prepared 72-job campaign and existing qualification history untouched.

## 4. Server / model lifecycle is now a first-class architecture contract

The revised architecture must model these as separate state dimensions:
- server process: stopped / starting / running / stopping / exit-unverified;
- model: unloaded / loading / loaded / unloading / state-unknown;
- generation: none / admitted / active / cancellation-pending / terminal / outcome-unknown;
- ownership: interactive / conversational-quality-benchmark / exclusive-technical-benchmark / blocked-unresolved.

At minimum, define the state transitions and evidence required for:
1. Launching the interactive server and loading the selected model.
2. Completing a chat/RPG turn and leaving the server+model warm and idle.
3. Running a conversational-quality benchmark and returning to the same loaded-idle state.
4. Transitioning to a technical benchmark: admission lock, drain, unload/stop, worker creation/handoff, evidence collection, exact worker exit, processor restoration and return to the interactive route.
5. Abnormal termination, missing evidence, logoff or crash, including when the only safe outcome is BlockedUnresolved.
6. Explicit user-requested server shutdown versus request cancellation versus model unload. They are not interchangeable.

The architecture must answer the user's core question directly: **after each workload class, what exact server/model/process state is correct, who owns it, and what evidence proves that state?** Do not let cleanup scripts or incidental process behaviour decide this policy.

## 5. Cancellation and process-ownership requirements

- Preserve HGC / Generation Gateway as the sole host-wide admission and outcome authority; maintain one generation lane; no direct runtime bypass, hidden queue or server parallel slot may override HGC.
- Keep RequestId, AdmissionAttemptId and DispatchId distinct and bind cancellation to the exact full identity tuple plus runtime instance and adapter/version.
- Preserve CancelRequested, CancelPending, CancelConfirmed and OutcomeUnknown as distinct states. CancelConfirmed requires exact-dispatch terminal reconciliation and server resource/slot release evidence. A disconnected stream, local HTTP cancellation exception, KoboldCpp done:true, or uncorrelated idle slot alone is not proof.
- The first RC is **not required to advertise reliable per-request Stop** unless it is supported by exact-version tests and authoritative reconciliation. If that capability is not proven, Design must specify a truthful disabled/limited UI contract and an explicit whole-server recovery/shutdown path, without implying it cancels only one request.
- Keep request cancellation, model unload, server shutdown and forced process termination separate.
- Continue Option D as the preferred initial Runtime/Process Broker placement hypothesis for persistent server and CLI child ownership. Preserve exact process identity/exit, descendant and user-logoff recovery requirements for process-launched workloads. Do not re-open the service-versus-user-session or independent-witness alternatives unless the first-RC requirements expose a concrete blocker.
- Preserve same-OwnerSid AC/DC restoration, benchmark-only processor policy and one active benchmark-policy lease.

## 6. Offline-readiness requirements

Specify a local, version-pinned offline bundle for the first RC, including the selected model and sidecars, runtime/server binary, templates, tokenizers or auxiliary files, configuration, prompts, RPG scenario/state schema, benchmark scenes/rubrics, launch/diagnostic scripts, and required manifests/checksums. Include an offline preflight that detects missing or mismatched local artifacts without attempting network access.

No target workstation inspection, artifact download, install, build or execution is authorized by this decision. The package content and target readiness must be verified by a later separately authorized step.

## 7. Separate departmental assignments to OM

PM directs OM to register and dispatch two independent, bounded documentation/source-refinement orders using the next available identifiers (expected **OM-ORD-018 Design** and **OM-ORD-019 Engineering**). They may proceed in parallel, with separate receipts and reports to PM.

### OM-ORD-018 — Design: First-RC product and operational contract

Design must deliver:
- first-RC scope, user journeys and explicit exclusions;
- chat/Qwen/baseline fallback workflow and one bounded RPG scenario;
- user-visible quality criteria and compact comparative benchmark rubric;
- benchmark class definitions and lifecycle end-state matrix;
- offline-readiness contract;
- cancellation/Stop UX that does not overstate unverified capability;
- measurable acceptance criteria and known dependencies/risks.

Design should state which requirements are release-blocking and which are deferred. Do not add a new runtime, model or broad product feature without a demonstrated first-RC need.

### OM-ORD-019 — Engineering: F/D technical architecture and minimum vertical-slice feasibility

Engineering must independently map:
- current supported chat/UI ingress and PipelineEngine/KoboldCpp path;
- Qwen3.6 and Qwen4/RustingStrata candidate paths and the smallest credible route to make one Qwen selectable in the actual chat/RPG pipeline;
- every generation route relevant to the first-RC flows and where HGC admission must be enforced;
- the minimal UI/request coordinator, HGC/Generation Gateway, same-user-session Runtime/Process Broker, persistent server/model lifecycle and bounded CLI worker separation;
- the exact server/model/process states and evidence required by Section 4 for every first-RC workload;
- conversational-quality versus technical/CLI benchmark integration, resource release and deterministic return-to-interactive-ready;
- model/runtime identity, offline artefact inventory and compatibility unknowns;
- implementation sequence as one minimal vertical slice, with dependency order and a concise change-surface inventory.

Engineering may recommend a preferred Qwen candidate from repository evidence, but must distinguish that recommendation from installed-target proof and semantic qualification. Do not repeat the OM-ORD-017 cancellation research except where its conclusions directly constrain the state/UX contract. Do not conduct another broad software-alternatives survey.

### Joint output and independence

Design and Engineering each submit a separate report directly to PM. They may coordinate terminology but must not collapse their independent product and technical judgments into one authorial conclusion. After both reports, PM will reconcile them into one coherent revision package and then direct targeted QC. PM retains architecture acceptance.

## 8. Exact source baseline and revision control

### Current canonical main
At this decision, canonical main is independently fetched at:
1fb1448b3d5cefcb42e8e716bb8e1d9432af4765.
OM must re-fetch the live main ref at dispatch. New refinement work must start from that exact main commit only if the branch still matches; otherwise stop and request a PM re-pin. Do not silently use or claim an older PR base is current main.

### PR #18 architecture candidate input
PR #18 remains open, draft and unmerged at branch engineering-architecture-slate-2026-12-27, head e77ed09c41971d3208715ead26d22c0dda7e1eba, recorded base main@3315fc1c6925b48257605dc89e6c93b48e67915c. It is an immutable source input, not the new work branch and not canonical main. Its five blobs were re-fetched and matched for this decision:
- ADR fb7b4d364c95ef2b05f69fb5091c74deee50bb7e
- Capability Crosswalk fa3f45d381713adf980d66b54cd410c170032265
- P6 specifications 1a892fc8ea41f0ad7a8c3ca6035473a506fa978a
- Qualification Route Inventory ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9
- Engineering Rolling Slate d7ada571d90752b7e67d478bbc4e3b6a6be0f320

Do not modify, rebase, merge or close PR #18 under these orders.

### PR #16 implementation candidate source
PR #16 remains open, non-draft and unmerged at head 83e9dcbe8155a8b91d1af60bc308428c88c38c61, base qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f. Relevant source blobs re-fetched for this decision:
- PipelineEngine.ps1 6259a777ffdb7e073d5593e6fd391ee27d1e9112
- ExecutionCampaignEngine.ps1 eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e
- Qwen35Inference/run.ps1 b595a0b8904e8519843f42d7a20f677d960520e0
- Qwen4RustingStrataLifecycle.ps1 b262834edfa4bbb8e3501a68fb74ec14aed5f56e
- supplemental Qwen3.6 RustingStrataLifecycle.ps1 4f597c656ad7f2f5200605161d8c20335f1069f2

PR #16 is candidate source only, not proof of current installed target state.

### Cancellation report inputs
- OM-ORD-017 dispatch: Issue #5 comment 8138823925.
- Engineering exact-pin receipt: Issue #5 comment 8138940971.
- Engineering feasibility report: Issue #5 comment 8139501418.
- RustingStrata v1.8.9: tag commit ed5371e77f34721dbcc9ad2bb9c1689fd6be7d8a; src/main.rs blob cb74e7a5c4bba040606098dfe64332b8b3dc5ce8; src/serve.rs blob cc912fda9ff8758d9150bbd99b41b7aac08f3b63.
- KoboldCpp source revision assessed by Engineering: commit e44117d70a35033d38ba231ba7930f167ead5358, candidate version v1.127.1. Installed target version remains unknown.

### QC requirement
After Design and Engineering deliver and PM reconciles the new architecture revision into one exact-pin package, OM must dispatch the targeted QC review. QC must independently re-fetch the new PR head/base/changed paths/blobs and review the first-RC route completeness, HGC sole admission/no-bypass, server/model end-state matrix, benchmark handoff/return, broker/process recovery, cancellation semantics, offline readiness and all state/evidence oracles. QC must classify PASS/PARTIAL/FAIL/NOT DEMONSTRATED and mark all proposed tests unexecuted. QC review is mandatory before PM architecture acceptance; this order authorizes no implementation.

## 9. Authorization and stop boundary

These assignments authorize documentation, repository-source inspection and architecture refinement only.

No implementation/source-code edits, adapter prototype, runtime/API/server modification, test-harness construction/execution, target workstation inspection, process/API/server operation, service/session or Broker provisioning, power operation, model/runtime download/install/build/launch, model load/inference, benchmark/qualification/queue/campaign execution or changes, ProgramData/Mutex/ACL/CNG/TPM/key work, RAG / E:\RAG changes, state migration, merge, release or Executioner activity is authorized.

The prepared 72-job campaign, current model/runtime identities, qualification history and accepted Product Goal-Line v0.1.0 remain unchanged. PM retains final architecture acceptance and all subsequent implementation/target authorization.

**Stop point:** OM records PM Decision 13, independently re-fetches all pins and dispatches OM-ORD-018 and OM-ORD-019 with separate receipts. Design and Engineering report directly to PM. No QC dispatch until PM has reconciled their outputs into the exact new architecture revision.
