# PM Decision 2026-12-28-10 — Runtime and execution-architecture alternatives review

**Document ID:** PM-DECISION-2026-12-28-10  
**Disposition:** Bounded parallel Design and Engineering assessment authorized. No architecture migration or implementation is authorized.

## 1. Decision and rationale

The user has raised a legitimate architecture question: whether the current Host Process Steward and Job Object recovery complexity is a consequence of the selected inference runtime/process topology, and whether a different runtime or a different execution architecture could avoid some of that complexity.

PM authorizes a deliberately open comparison. This is not a decision to migrate, and it does not assume that the Host Process Steward direction is wrong. It also does not treat the present Model A selection as immune from challenge.

**PM Decision 09 remains in force:** Model A, a long-lived Host Process Steward, remains the current R1 working baseline; Model B remains rejected as a standalone R1 design; Model C remains deferred. Decision 10 does not reverse or suspend those dispositions. It authorizes evidence-based comparison before further source correction. No replacement architecture becomes selected unless a subsequent PM decision expressly says so.

The core question is not merely “which executable should run inference?” It is whether the identified failure modes arise from:
- the inference engine itself;
- starting a fresh child process for each generation/workload;
- hosting a persistent runtime server in a separate process;
- the choice of Windows service / Session 0 versus an interactive user-session owner;
- HGC / ProcessFactory / Job Object ownership;
- the request transport and cancellation contract; or
- the assumption that inference, benchmark execution and other process workloads must share one process-lifecycle mechanism.

Design and Engineering must separate these layers before proposing a replacement.

## 2. Existing evidence and candidate examples

These are investigation leads, not PM endorsements or proof of compatibility.

1. **Same engine, persistent server topology:** the current llama.cpp project documents a Windows `llama-server.exe` and a service/router mode. Its documentation says the router remains running when the attached model is unloaded; Ctrl+C or closing the terminal unloads that model when the last attached log stream closes. This could remove per-generation child-process creation for HTTP-served inference without changing the underlying inference engine. It does not yet prove per-request cancellation, owner-death recovery, descendant handling or exact exit evidence.  
   References: https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md and https://github.com/ggml-org/llama.cpp/blob/master/README.md

2. **Alternative persistent Windows runtime:** Ollama documents a native Windows background application, a local API and Vulkan-backed GPU support. Its Windows ROCm-supported GPU list is narrower than its separate Vulkan support statement. Compatibility with the actual target GPU, exact models, required features and throughput/quality envelope is unverified.  
   References: https://github.com/ollama/ollama/blob/main/docs/windows.mdx and https://docs.ollama.com/gpu

3. **Alternative requiring a different OS layer:** vLLM's official installation documentation states that it does not support Windows natively and points Windows users to WSL or community forks. Treat this as a lower-priority candidate unless Engineering supplies a concrete, supportable Windows/WSL and AMD-GPU path.  
   Reference: https://docs.vllm.ai/en/stable/getting_started/installation/gpu/

4. **Existing project runtimes:** assess the project's already-used llama.cpp/RustingStrata and KoboldCpp paths, including whether their supported server modes can serve the required workload without a per-request child. Do not assume that a server mode has the same cancellation, API, evidence or adapter behavior as its CLI mode.

The target is Windows-first and AMD RX 6000 mobile / Vulkan constrained. Historical success with one Vulkan runtime is not evidence that another runtime or server mode supports the same device, models or execution features. Do not assume ROCm/HIP support, recommend hardware replacement, or perform target validation under this order.

## 3. Required alternatives to compare

At minimum, assess these distinct patterns. Design and Engineering may introduce an entirely different option if it better satisfies the requirements.

| Option | Description | Key question |
|---|---|---|
| A — Current baseline | Separate long-lived Host Process Steward supervising process workloads and runtime ownership as specified under PM Decision 09. | Is its service authority and failure complexity actually necessary? |
| B — Same engine, persistent server | Keep the inference engine but use a resident llama.cpp/RustingStrata or KoboldCpp server/router; requests use a mediated local API. | Can this remove per-generation process creation while preserving cancellation, exact outcome and recovery guarantees? |
| C — Different persistent server runtime | Evaluate a Windows-native local runtime/server such as Ollama, or another genuinely supportable alternative. | Does it materially simplify ownership and recovery, and does it support the exact hardware, models and required API semantics? |
| D — User-session runtime broker | A long-lived interactive-session agent owns the runtime/server and accepts authenticated requests from the UI/HGC. | Does avoiding Session 0 solve GPU, storage and user-session compatibility without creating unacceptable logoff, multi-session or owner-death gaps? |
| E — In-process inference engine | Host or coordinator loads a supported inference library in-process instead of creating a child runtime. | Does process lifetime become simpler, or does this make the coordinator's crash/fault domain and native-library risk worse? |
| F — Split execution architecture | Persistent API server for interactive inference, with a separate bounded process supervisor for benchmark/qualification and other CLI workloads. | Can distinct workload classes use the simplest safe lifecycle instead of forcing one universal process mechanism? |
| G — New alternative | Any materially different architecture proposed by Design or Engineering. | Does it meet the invariants with fewer trusted components or clearer failure semantics? |

Do not equate a persistent server with an absence of process supervision. A long-lived runtime still needs an owner, restart policy, child/descendant handling, request reconciliation, cancellation, containment and evidence after owner loss. Conversely, do not assume that every HTTP generation needs a separate Windows service if a user-session owner or runtime-native service can safely satisfy the requirements.

## 4. Mandatory comparison criteria

Both departments must evaluate all relevant options against the same criteria:

1. **Layer and workload map:** identify model engine, runtime/server, transport/API, request coordinator, process-lifecycle owner and benchmark/qualification runner separately. Map GT-08/GT-09, interactive HTTP generation, CLI-only workloads and non-generation process operations to their real execution paths. Identify exactly which failures are specific to per-request process launch.
2. **Lifecycle and recovery:** identify the process that owns each runtime and each child; handle lifetime; Job Object use; creation/assignment gap; coordinator crash; runtime/server crash; supervisor/steward crash; user logoff; session termination; reboot; PID reuse; descendants; and exact exit evidence. Define blocked/unresolved states. Do not infer successful completion from process disappearance.
3. **Cancellation and Ctrl+C:** preserve Ctrl+C as a user-initiated cancellation request regardless of topology. Specify how it reaches the owner, how an active request is stopped, whether the runtime can cancel one request without unloading the model or killing the server, timeout/grace behavior, escalation and actual stop evidence. Keep model unload, request cancellation and server shutdown as three distinct operations. Do not assume a CLI signal reaches a Session 0 child.
4. **Request correctness:** preserve RequestId, AdmissionAttemptId, DispatchId, no-hidden-queue, fail-fast Busy, OutcomeUnknown reconciliation, no duplicate dispatch and explicit retry semantics. Identify the actual HTTP or process handoff oracle for each option.
5. **Host and power policy:** preserve the one-generation-lane rule, benchmark-only temporary processor policy, same-owner-SID AC/DC restoration authority and unresolved-journal blocking. Determine whether a persistent server or different process/session topology changes how the temporary benchmark policy must be admitted or restored. Do not authorize or perform a power change.
6. **Security and trust:** compare service SID, user-session identity, IPC authentication, executable/runtime integrity, child token isolation, protected configuration and model paths, key/secret exposure, privilege requirements and least-privilege provisioning. A runtime migration must not silently broaden access.
7. **Target compatibility:** Windows support, AMD RX 6000 mobile / Vulkan support, GPU selection, Session 0 versus interactive graphics access, external model-storage access, CPU fallback, memory limits, threading, runtime stability and model load/unload behavior. Distinguish authoritative vendor documentation, source evidence, inferred compatibility and target-unverified claims.
8. **Model and workflow compatibility:** exact GGUF/split-GGUF/PLE paths and modes where applicable; model families and quantizations in the current inventory; context limits; chat templates; reasoning-channel preservation; grammar/structured output; tool/function calling; streaming; cancellation; embeddings/reranking/vision as actually required; and API compatibility with current LocalAI adapters.
9. **Quality and cost:** preserve output quality and semantic behavior as primary gates; speed is secondary. Compare memory/VRAM footprint, CPU use, thermal implications, model switching and concurrency. Do not use generic benchmarks or desktop-GPU figures as evidence for this target.
10. **Migration and reversal:** list changes to Runtime Registry, adapters, launcher, configuration, model identities, pipeline contracts, qualification envelopes, benchmark plans, evidence schema, Open WebUI/AI Assistant route mediation, rollback and coexistence. Identify what can be kept unchanged and what must be requalified. Do not migrate or requalify anything.
11. **Failure complexity and operational burden:** count the trusted components and independent failure modes, identify who can restart/stop/reconcile each process, and compare operational complexity with Model A. Prefer the simplest architecture that proves the required invariants, not the one with the most elaborate recovery machinery.

## 5. Department responsibilities and deliverables

### Design — proposed OM-ORD-015

Design owns the product/system solution-space assessment. It must:
- challenge the premise that a Windows service Steward is the only viable answer;
- compare the options in §3 against product goals and the invariants in §4;
- identify which complexity disappears, remains or moves for each option;
- define the intended user-visible states and interactions for startup, busy, cancellation, interrupted/unknown outcome, stop, recovery, unavailable runtime and explicit retry;
- preserve Ctrl+C semantics and clarify whether the user can cancel one generation, unload a model or stop a runtime independently;
- assess whether separate inference and benchmark process architectures are cleaner;
- propose a materially different option if warranted; and
- recommend a preferred product/system architecture with assumptions, trade-offs and questions for Engineering.

Design must not select an executable based only on vendor feature claims, make Windows API assertions outside evidence, edit the accepted Design baseline or Engineering source documents, or imply that its preferred option is technically validated.

### Engineering — proposed OM-ORD-016

Engineering owns a separate read-only technical feasibility assessment. It must:
- map the actual repository implementation and current runtime adapters to the execution paths identified in §4.1;
- inspect current project-supported llama.cpp/RustingStrata and KoboldCpp server/daemon modes before proposing an external runtime migration;
- investigate candidate server/in-process/user-session architectures and any alternatives introduced by Design;
- compare documented upstream APIs, ownership and process semantics, shutdown/cancellation surfaces, session/identity requirements, GPU and storage compatibility, API behavior and feature coverage;
- distinguish facts verified from current source/docs, design inference, target-unverified assumptions and unsupported claims;
- identify any simpler design that removes the need for a separate Windows service or reduces its authority;
- identify the minimum decisive future proof needed for each serious candidate, without running it; and
- estimate migration surface and what model/workflow qualification would have to be repeated.

Engineering must not select a migration unilaterally, alter PR #18, prepare an implementation patch, or characterize documentation compatibility as target validation.

### Joint reconciliation and PM decision

Design and Engineering report independently and directly to PM. Neither report is contingent on the other's completion. Each must cite the other's submission if it materially changes its initial view, but neither department may silently rewrite the other's conclusions.

After both reports, PM will reconcile them, decide whether Model A remains the simplest suitable R1 architecture, whether a same-engine server/session topology is preferable, whether a different runtime is justified, or whether a new architecture is required. Only a subsequent PM decision may select a migration or authorize source correction.

## 6. Exact starting revision and prior evidence

PR #18 remains the architecture-document baseline. At PM Decision 10 issuance, live GitHub verification showed it open, draft and unmerged at:

- Repository: `ianbencher-hash/localai`
- Branch: `engineering-architecture-slate-2026-12-27`
- Head: `e77ed09c41971d3208715ead26d22c0dda7e1eba`
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`
- Changed paths: exactly five existing Markdown documents.

| Artifact | Exact blob |
|---|---|
| Host-generation / processor-policy ADR | `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e` |
| Capability crosswalk / roadmap | `fa3f45d381713adf980d66b54cd410c170032265` |
| P6-A / P6-B specifications | `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a` |
| Qualification route inventory | `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9` |
| Engineering rolling slate | `d7ada571d90752b7e67d478bbc4e3b6a6be0f320` |

Engineering's OM-ORD-013 feasibility note: Issue #5 comment 8137499017.  
PM intake and pending OM-ORD-014 QC referral: Issue #5 comment 8137577465.  
PM Decision 09 / Model A baseline: Issue #5 comment 8136839526.  
Design OM-ORD-012 assessment: Issue #5 comment 8136757191.  
QC-ENG-ARCH-004: Issue #5 comment 8136332060.

Each department must independently re-fetch the PR state, head, base, changed-file list and five blobs before beginning. If any differ, stop and ask OM to re-pin and re-dispatch. The feasibility note is pinned by its issue-comment ID; it is not a Git blob.

## 7. Sequencing and boundaries

The already-directed **OM-ORD-014 QC review remains valid, outstanding and unchanged**. It is not cancelled, replaced, narrowed or made dependent on this alternatives review. OM must preserve its handoff and then register the two new bounded assessments as separate orders: OM-ORD-015 for Design and OM-ORD-016 for Engineering. They may be assessed in parallel with the independent QC review. OM must issue separate recipients, receipts and tracking entries.

This order authorizes read-only repository/source inspection and public technical-documentation research only. It does not authorize target-machine inspection or experimentation.

No runtime download, installation, extraction, build, launch, process/API operation, model load, inference, smoke test, test harness, test execution, benchmark, qualification, campaign/queue change, process termination, service installation/configuration, Session 0 or user-session provisioning, ProgramData/Mutex/ACL/CNG/TPM/key work, Windows power operation, RAG or E:\\RAG change, state migration/reset, source edit, PR #18 edit, merge, release or Executioner work is authorized.

PR #18 must remain open, draft and unmerged. The accepted Design goal-line remains unchanged. Model A is the current baseline, not an irreversible commitment. No runtime/model identity, qualification envelope, workflow support claim or Open WebUI route status changes as a result of this assessment.

**Stop point:** both reports delivered directly to PM, exact source revision preserved, no implementation or target operation. PM issues the next decision.
