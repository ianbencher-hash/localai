# Engineering Architecture Deliverable A — Atomic Capability Crosswalk and Roadmap Normalization

**Document ID:** LOCALAI-ENG-CROSSWALK-001  
**Version:** 0.1.0  
**Owner:** Engineering  
**Status:** Architecture proposal for PM review and independent QC challenge; not implementation authority  
**Date:** 2026-12-27  
**Baseline:** Accepted Design LOCALAI-PRODUCT-GOALLINE-001 v0.1.0, SHA-256 b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3  
**Controlling PM decisions:** PM-DECISION-2026-12-27-03 and PM-DECISION-2026-12-27-04

## 1. Purpose and authority

This document converts all 46 capability rows and all 70 requirement rows in Design v0.1 into a traceable Engineering crosswalk. It preserves Design's stable identifiers and wording. It does not change the accepted product goal-line, decide owner-reserved matters, establish target installation or qualification, or authorize implementation.

The crosswalk has four linked layers:

1. Atomic capability and functional disposition.
2. One normalized roadmap status per capability.
3. Shared service/component ownership and exact source evidence, where inspected.
4. Requirement and proposed QC acceptance traceability.

An implementation/source reference proves only what that exact repository revision contains. It does not prove installation, target readiness, runtime success or semantic qualification. Those evidence levels remain separate.

## 2. Normalization rules

### 2.1 Roadmap status

Every capability has exactly one of these values:

- First release
- Later release
- Deferred
- Future possibility

Interpretation:
- **First release** means it belongs in the Stage 1 first usable release. It may be a foundation rather than the full end-state capability.
- **Later release** means it is a planned staged destination after Stage 1.
- **Deferred** means it is not committed to the current staged delivery sequence and remains held for a later scope decision or prerequisite.
- **Future possibility** means optional, speculative or explicitly non-required functionality.

Where Design's original row mixed a first-release foundation with a later enhancement, this table assigns the capability's current delivery slice to one status and states the boundary in the rationale. A future roadmap revision may split the capability into smaller IDs, but Engineering does not silently change Design's IDs in this package.

### 2.2 Functional disposition

Each capability has exactly one disposition from Design's vocabulary:

- Retain as-is
- Retain and integrate differently
- Redesign
- Replace
- Archive
- New capability

No capability is marked Retain as-is merely because useful source code exists. Current reusable mechanics and final user-facing responsibility are assessed separately.

### 2.3 Independent capability state dimensions

The shared catalogue must not use a single Ready property. Engineering proposes the following independently stored dimensions:

| Dimension | Field | Proposed values | Meaning |
|---|---|---|---|
| Implementation | implementationState | Implemented; Partial; NotImplemented; Archived; Unknown | Whether this capability has actually been delivered in the relevant product revision. |
| Operational availability | availabilityState | Available; SetupRequired; Blocked; Unavailable; Disabled; Unknown | Whether it can safely operate in the current environment and why not. |
| Permission | permissionState | Permitted; RequiresConsent; Denied; Unknown | Whether current owner/policy authority permits the requested action. |
| Qualification | qualificationState | Unassessed; TechnicalCheckPassed; ContractVerified; SemanticallyQualified; SuspendedRequalificationRequired; NotApplicable | The strongest accepted evidence state for the exact qualification scope. |
| Use eligibility | useEligibility | ManualUsePermitted; AutomaticRoutingEligible; ManualOnlyNotQualified; NotPermitted; Unknown | Derived decision for the requested use, not an editable claim. |
| Roadmap | roadmapStatus | First release; Later release; Deferred; Future possibility | Product plan placement. |
| Functional disposition | disposition | Values in §2.2 | What should happen to the capability during consolidation. |

The implementation, availability, permission and qualification dimensions are not substitutes for one another. Use eligibility is computed from permission, availability, policy and the exact qualification envelope. A model can be available and manually usable while not eligible for automatic routing.

Qualification records must bind the evidence to the exact model artifact, runtime executable/build/backend, adapter, launch and generation profiles, relevant inference settings, task role/family, context and output envelope, evaluation set/rubric revision, repetitions, reviewer/approval and evidence references. A material identity mismatch suspends affected automatic eligibility until requalification. Qualification for one role does not transfer to every other role.

### 2.4 User-facing presentation rule

The catalogue retains every dimension. A workspace shows one readable headline state and a reason/action. The headline is derived by a documented precedence rule, not stored as the source of truth. Detailed qualification and evidence are available on demand.

Examples:
- Implemented + missing known asset + recoverable setup = Setup required.
- Implemented + integrity/runtime check failed = Blocked.
- Not implemented + roadmap Deferred = Deferred / unavailable, not Setup required.
- Available + permitted manual use + no semantic qualification = Manual use only.
- Semantically qualified for a specific exact envelope = Automatic routing eligible only inside that envelope.
- Unknown or unverifiable never becomes Available or eligible by default.

PM Decision 2026-12-28-05 ratifies **Tools** as the visible R1 label while preserving stable workspace identity **Other**. The accepted Design v0.1 source continues to name the workspace Other; this document records the display alias without renaming the identity or adding a sixth workspace.


### 2.5 Two-stage action eligibility and host admission

The capability catalogue retains separate implementation, operational availability, permission, qualification, use-eligibility, roadmap and functional-disposition dimensions. It does not store a universal `Ready` flag. A deterministic resolver evaluates the **requested action**, not merely the underlying capability or model. It runs in two stages, in this order.

**Stage 1 — intrinsic action eligibility (before host admission)**

Resolve whether the exact requested action would be executable if the host generation lane were free. This stage must return its controlling result before consulting transient generation occupancy:

1. **Permission:** deny an action without the required owner/policy authority. Unknown or unverifiable permission fails closed; qualification never overrides denial.
2. **Integrity, health and durable recovery:** return **Blocked** when required integrity/health checks fail or are unknown, or when a durable unresolved host-recovery condition prevents safe generation. This is not Busy.
3. **Implementation and route support:** return **Unavailable / deferred** when the requested capability or route is not implemented/supported in this release. Do not label absent implementation as setup work.
4. **Explicit disablement:** return **Disabled** when owner/product policy disables the requested action.
5. **Known prerequisites:** return **Setup required** only when the capability/route is implemented, a known and satisfiable prerequisite is missing, and a safe supported setup path exists.
6. **Exact action qualification and use eligibility:** resolve the requested use as manual or automatic. A manual request may be eligible when permission, availability and prerequisites pass even if no semantic qualification exists. An automatic route requires qualification for the exact task/role/model/runtime/adapter/launch-and-generation-profile/context/output/evaluation envelope. If manual use is permitted but the requested automatic route is unqualified, return **Manual use only** for that automatic action and make the permitted manual alternative explicit. Do not present a global **Qualified** state.

If Stage 1 returns Not permitted, Blocked, Unavailable/deferred, Disabled, Setup required or Manual use only, stop there. **Do not check host occupancy and do not replace that intrinsic result with Busy.** In particular, an active benchmark lease must not mask a missing setup prerequisite, unsupported route, permission denial, failed health check or unqualified automatic-routing action.

**Stage 2 — transient host generation admission**

Only when Stage 1 says the exact requested generation action is otherwise eligible may HGC admission be checked. If the lane is owned by another active LocalAI generation or benchmark session, return transient **Busy**: the action is otherwise executable, but this request was rejected before dispatch because the host generation lane is occupied. Busy is not a durable capability state, setup failure, qualification result or recovery blocker. If admission succeeds, the action may proceed. If coordinator state or authorization is unknown/unverifiable, fail closed as Blocked rather than treating uncertainty as Busy.

Busy applies only to the requested generation operation. It must not imply that unrelated non-generation workspace actions such as inspecting campaign records, reading diagnostics, browsing existing evidence or viewing settings are blocked. A benchmark lease prevents a new LocalAI generation handoff; it is not a blanket UI lock.

For every result, report the requested action, controlling reason, affected scope, what remains permitted and the next safe action. Qualification claims identify the task/role and exact model/runtime/profile/context/evaluation envelope. A manual path remains distinct from automatic routing eligibility.

### 2.6 Fail-fast Busy, replay, explicit retry and OutcomeUnknown

R1 uses fail-fast admission. It has no hidden queue, silent waiting, reconnect auto-submit, automatic retry or misleading empty success. Preserve the exact unsent prompt/payload and payload hash in its originating composer/draft after a pre-dispatch rejection.

**Identity and replay rules**

- `RequestId` identifies one user intent and its exact payload hash. It remains stable across explicit retries of that same unchanged intent.
- `AdmissionAttemptId` identifies one admission attempt. A transport replay carrying the same `RequestId + AdmissionAttemptId` is an idempotent replay: return/reconcile the original admission outcome and never create another attempt or dispatch.
- An explicit user **Retry** following a proven pre-dispatch admission rejection (including Busy) creates a **new AdmissionAttemptId**, while retaining the same RequestId and unchanged payload/hash. A changed payload is a new user intent and requires a new RequestId.
- Busy records the admission attempt and reason but has **no DispatchId**. It must prove zero HTTP generation dispatches and zero benchmark process starts.
- A `DispatchId` is created only for an admitted actual transport/process handoff, at that handoff boundary. It binds the RequestId, AdmissionAttemptId, payload hash, origin, route/runtime and exact campaign/qualification/workload identity where applicable.
- Duplicate submissions with the same RequestId and payload cannot produce another dispatch. A same-attempt replay returns the original attempt result; an explicit retry after rejection is a new AdmissionAttemptId. A modified payload cannot reuse the old RequestId.

**Distinct user-visible outcomes**

- **Busy / not sent:** tell the user plainly that the message was **not sent to a model** because the host generation lane is occupied. Keep the exact prompt in the originating composer/draft. State that the user may explicitly retry after the lane is released. Do not expose mutex names, lease IDs, campaign names or other internal coordination details, and do not imply unrelated non-generation actions are blocked. Do not show an empty assistant response.
- **OutcomeUnknown / possibly sent:** use this only when the actual handoff may have started but the result was lost or cannot be proven. Tell the user the request **may already have been sent** and the same DispatchId is being reconciled. Tell the user **not to submit it again while reconciliation is unresolved**. Do not expose a normal Retry action that could create another dispatch.
- Reconcile OutcomeUnknown against the **same DispatchId**. Never blindly resend. Only if evidence proves that no handoff occurred, and the user then explicitly retries, may a new DispatchId be created under a new AdmissionAttemptId in the same RequestId lineage. Preserve all prior attempt and uncertainty events.
- A completed request returns its recorded outcome. An unresolved or ambiguous dispatch stays OutcomeUnknown and is not automatically repeated.

This is an architectural and proposed-test contract, not a claim that the current product already implements prompt preservation, idempotency storage or delivery reconciliation.

### 2.7 Open WebUI application availability versus LocalAI integration support

Do not collapse the external Open WebUI application's availability into the support status of its direct-runtime LocalAI integration. They are separate facts:

- **External application availability** describes whether the Open WebUI application is installed/launchable for its own supported purposes.
- **LocalAI integration support** describes whether Open WebUI's direct-runtime completion path is actually protected by common HGC admission. Until actual request-boundary HGC mediation is proven or the unsupported direct path is effectively prevented in the supported configuration and QC verifies prevention, that LocalAI integration is **Unsupported / unverified**, not a supported LocalAI chat route.

If Open WebUI remains visible or launchable, its presentation must not imply that its direct-runtime LocalAI chat is protected/supported, and it must not falsely claim the entire external application is unavailable. Clearly identify the unsupported/unprotected LocalAI integration and offer **Open AI Assistant** as the explicit supported alternative for LocalAI single-model chat through common HGC `InteractiveRequest` admission. The Open AI Assistant alternative is first-class and does not depend on workflow selection. A startup wrapper, application health check, open port or launcher status string is not request-boundary proof.

## 3. Shared component model

The five workspaces are navigation/task boundaries. They do not own parallel implementations of shared capabilities.

| Shared component/service | Sole responsibility | Workspace consumers |
|---|---|---|
| Application shell and capability catalogue | Workspace navigation, capability discovery, derived availability presentation and safe next action. | All |
| Model catalogue and qualification registry | Exact model/runtime/profile identity and use-scoped qualification records. | AI Assistant, RPG Mode, Tools (stable workspace identity: Other), Settings |
| Host generation coordinator and runtime adapters | Admit one LocalAI generation operation at a time; own exact runtime lifecycle and process identity. | AI Assistant, RPG Mode, Other |
| Configuration resolver | Schema validation, precedence, effective value, provenance and frozen run snapshots. | All; administered in Settings |
| Conversation/session service | Conversation, turn, session and originating-operation identities. | AI Assistant, RPG Mode |
| Direct chat adapter | One-model interactive request independent of workflows and RAG. | AI Assistant |
| Workflow orchestrator | Execute declared fixed workflow stages, bindings, validation and return-to-origin. | AI Assistant |
| Context materializer | Request-scoped, source-linked, obligation-preserving context packet with exact rendered token budget. | AI Assistant, RPG Mode, workflows |
| Retrieval service | Read-only source search, hybrid retrieval and provenance-bearing evidence packets. | RAG Search, declared workflows |
| Validation service | Deterministic schema/output/state checks and semantic-review routing. | AI Assistant, RPG Mode, Other |
| Benchmark generator | Build seeded immutable campaign/qualification plans without inference. | Tools [workspaceId=Other] |
| P6-A host processor-policy coordinator | Host-wide cross-root lease, durable journal, apply/restore and recovery. | Other through P6-B; host generation admission shared with all |
| P6-B mandatory benchmark boundary | One entry contract for benchmark and formal qualification model-generation runs. | Other and all formal qualification surfaces |
| Deterministic runner and evidence service | Immutable plan execution; append-only jobs, attempts, stages, outputs and recovery events. | Tools [workspaceId=Other] |
| RAG collection/index services | Original-source protection, derived-index lifecycle and diagnosable status. | RAG Search |
| Settings/policy registry | Versioned launch, generation, workflow, resource, permission, privacy and benchmark policy. | Settings; all services consume effective values |

The proposed Generation Gateway / common request-admission path is an architectural dependency of the host-wide one-generation invariant. An Open WebUI or other client that talks directly to a runtime API would bypass a PowerShell-only gate. The final design must either route it through the shared gateway/admission mechanism or provide an equivalently provable integration. This is an explicit design requirement, not an assertion that the current Open WebUI path already complies.

## 4. Source/evidence register

Source aliases below are exact reviewed identities. Branch and maturity are stated explicitly.

| Alias | Exact source identity | What it supports | Evidence limit |
|---|---|---|---|
| SRC-01 | main: LocalAI/Start_LocalAI.bat, blob a4a828eb45f80d87d1ef9a8c3b16411caf5a8ef1 | Application entry mechanics | Repository source only |
| SRC-02 | main: LocalAI/Launcher/Core/Launcher.ps1, blob eed682bfc9f564fae95204145f4e55776704accf | Module discovery and path/entry validation | File presence is not operational availability |
| SRC-03 | main: LocalAI/Launcher/Modules/ChatEnvironment/run.ps1, blob eecf6ae01153a0b367dc4e9ab8702336c6a604b3 | Open WebUI/runtime orchestration | Contains overlapping KoboldCpp lifecycle ownership |
| SRC-04 | main: LocalAI/Launcher/Modules/RuntimeManager/run.ps1, blob f779e33e215e78d660cfef96b22e46131c4a8734 | Exact process/model/port ownership and safe lifecycle foundation | KoboldCpp adapter, not universal runtime manager |
| SRC-05 | main: LocalAI/Launcher/Engine/PipelineEngine.ps1, blob 08b8c922af5af79ea42392de2ce3bff56c2eefa6 | Request context, tokenizer, stage execution and handoff foundations | Does not establish persistent memory service |
| SRC-06 | main: LocalAI/Launcher/Modules/PipelineRunner/run.ps1, blob f0300688838e9235346252f3e77ffc610676f485; PR #16: blob fbba9dbefec2f4ddc9751efb11bd009d60e170cf | Direct request, fixed workflow, retrieval and benchmark campaign entry | Mixed responsibilities; branch versions differ |
| SRC-07 | main: PipelineOutputValidator.ps1, blob 9ff9f057244f45ce9564472d6a75b081d54e3d85; TaskGraphValidator.ps1, blob 60430e6ba1524ac7466dd2abc84076eb5ba12cd9 | Deterministic structure/graph validation | Not semantic qualification |
| SRC-08 | main: LocalAI/CONTEXT_HANDOFF_MANAGER_v0.9.1.txt, blob a46eb30a72c016fdfac992737f4b950dda840fdb | Context handoff/token budget contract notes | Helpers are integrated into PipelineEngine; not a standalone persistent memory manager |
| SRC-09 | main: LibraryPrep.ps1 blob 91c5b7f6a7c72088a9a98d69ff97bbe5022221b0; EmbeddingIndex.py blob 1780406b500b32f799029c732057d8c5e577e699; RAGConfig.json blob 7655393a0cf84ab3bbed9cdad667ccf1881617db; EmbeddingIndex.json blob 120aadb51226c38246b14502d1409d5bc3511e6c | Read-only source preparation, dense index and hybrid retrieval foundations | Target RAG root/index state unverified; R1 breadth remains PM OPEN-10 |
| SRC-10 | main: LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1, blob de97a141df3a5f1001ee9658352bc8d0591360b7 | Standalone queue, jobs, generation and evidence | Optional processor policy path is not mandatory |
| SRC-11 | PR #16: LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1, blob eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e; campaign manifest blob 6163450337bd35baa21ba3651c620cd84db545b6 | Legacy, Qwen, Kestrel and synthetic campaign execution families | PR #16 is open/unmerged validation source, not target installation |
| SRC-12 | PR #16: LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1, blob a3645d3733389840e37c44daa7329c976104b9fc | TaskScale, Sequential Drift and Refusal Calibration model generation | Formal qualification route; not a full RPG product |
| SRC-13 | PR #16: LocalAI/Launcher/Modules/Qwen35Inference/run.ps1, blob b595a0b8904e8519843f42d7a20f677d960520e0 | Qwen runtime performance/inference route family | Exact menu subroutes require final static route enumeration |
| SRC-14 | main: LocalAI/Launcher/Modules/Qwen4PleInference/Qwen4SemanticPilot.ps1, blob f565d475fa0102ca404ed98856f61bf6ddefdc8d | Seven-cell Qwen4 semantic pilot, probe, RUN/RESUME and evidence | Not module-manifest discoverable at main; does not establish target qualification |
| SRC-15 | main and PR #16: TemporaryProcessorCeiling.ps1, blob 351415dc2074b4e32caf4adae11b3fb8fc0c48c2 | Existing same-workspace lock-before-baseline, journal-before-write, verification and compare-before-restore | Per-workspace lock/journal; restoration currently aborts at first AC/DC conflict |
| SRC-16 | main: TEMPORARY_PROCESSOR_PERFORMANCE_CEILING_SAFETY_v0.16.0.txt, blob 1d4ff8ef84384146a6e6f0b0cff73a88445f7e39 | Existing transaction safety rationale | Does not implement PM's new cross-root host scope |
| SRC-17 | Accepted Design v0.1, exact SHA-256 in document header | Product capability/requirement IDs and intended roadmap | Design statement is not current implementation proof |
| SRC-18 | PM Decision 2026-12-27-04 on project-continuity-context-2026-12-26 | Controlling classification, concurrency and P6-A/P6-B dependency | Architecture decision; not implementation evidence |

RAG documentation evidence also includes RAG_LIBRARY_PREPARATION_v0.6.1.txt blob cedb7712850fe4daa07d4f85600ebacceeeea7c0, RAG_EMBEDDING_INDEX_v0.7.1.txt blob 9774198d0fb7511f0b91e3c7d86ac21cd8ebca19 and RAG_HYBRID_RETRIEVAL_v0.7.2.txt blob d8ebe5480f68d6a8998df5f810daa1b9149c8c62.

## 5. Atomic capability crosswalk and normalized roadmap

The visible R1 workspace label is **Tools**; its stable internal workspace identity remains **Other**. This is a display alias only, not a sixth workspace and not a modification of accepted Design v0.1.

| Capability ID | Atomic capability | Workspace / owning component | Requirements | Disposition | Normalized roadmap status | Exact evidence / maturity | Proposed QC acceptance |
|---|---|---|---|---|---|---|---|
| CAP-UI-01 | Main application entry and module discovery | Shell / Capability Catalogue | NFR-003; NFR-006; UX-001; UX-003 | Retain and integrate differently | First release | SRC-01/02; repository source | QC-UI-01: discoverability, safe startup, no file-presence-as-readiness |
| CAP-UI-02 | Flat historical menu layout | Shell / Workspace Navigation | UX-001; UX-002; UX-005 | Redesign | First release | SRC-02 plus PR #16 module/menu evidence; repository source | QC-UI-02: five workspaces, purpose-led navigation, no dead-end actions |
| CAP-UI-03 | Module identity/dependency declarations | Shell / Capability Catalogue | AI-006; SET-001 | Retain and integrate differently | First release | SRC-02; RequiredPaths insufficiency directly observed | QC-UI-03: service, config, asset, health and policy prerequisites validated |
| CAP-MOD-01 | Exact model artifact identity | Model Catalogue | MOD-001; MOD-002 | Retain and integrate differently | First release | Model registry/profile sources identified; exact target artifacts unverified | QC-MOD-01: hash/sidecar/shard identity, no name-only matching |
| CAP-MOD-02 | Runtime adapters and process lifecycle | Runtime Lifecycle | AI-001; MOD-001; MOD-002; NFR-002; NFR-006 | Retain and integrate differently | First release | SRC-03/04/13; repository source | QC-MOD-02: ownership, process creation identity, port and API identity; separate adapters |
| CAP-MOD-03 | Direct single-model chat | AI Assistant / Direct Chat | AI-001; BEN-012; MOD-003; UX-005 | Retain and integrate differently | First release | SRC-03/06/13; target Qwen qualification remains unverified | QC-AI-01: direct chat bypasses workflows but not host generation admission |
| CAP-MOD-04 | Model-specific generation presets | Settings / Profile Registry | AI-006; SET-002; SET-003 | Retain and integrate differently | First release | Model generation profiles and PipelineRunner source; effective target values unknown | QC-SET-01: distinct profile identity, precedence and frozen effective values |
| CAP-MOD-05 | Model/runtime compatibility qualification | Qualification Registry | CTL-004; CTL-007; MOD-001; MOD-002; MOD-003; MOD-004 | Redesign | First release | SRC-04/13/14; technical and semantic states are not equivalent | QC-QUAL-01: exact qualification envelope; broader certification depth remains a later enhancement |
| CAP-WF-01 | Fixed multi-stage workflow runner | AI Assistant / Workflow Orchestrator | AI-002; AI-003; AI-004; NFR-004; UX-004 | Retain and integrate differently | First release | SRC-05/06/07; repository source | QC-WF-01: immutable origin, typed stages, final output and failure evidence |
| CAP-WF-02 | Workflow profile catalogue | AI Assistant / Workflow Catalogue | AI-005; AI-006; UX-002; UX-005 | Redesign | First release | Pipeline definitions and mixed PipelineRunner menu; repository source | QC-WF-02: user-purpose catalogue and transparent selection |
| CAP-WF-03 | Same-model multi-stage workflows | AI Assistant / Workflow Orchestrator | AI-002; AI-003 | Retain and integrate differently | First release | SRC-05/06/07; task graph supports stage assignment | QC-WF-03: same model may fill multiple stages without false multi-model requirement |
| CAP-WF-04 | Adaptive task graph/controller | Shared Controller | CTL-001; CTL-003; CTL-004; CTL-005; CTL-006 | New capability | Deferred | Synthetic routing fixtures only; no live general controller qualification | QC-CTL-01: bounded policy, eligibility, drift and no model self-authority |
| CAP-WF-05 | Controller Policy Profiles | Settings / Controller Policy Registry | AI-006; CTL-001; CTL-004; CTL-006; SET-002 | New capability | Deferred | Proposal/config fragments only | QC-CTL-02: typed versioned policy and immutable effective snapshot |
| CAP-CTL-01 | Deterministic obligation and route checks | Shared Validation / Policy | CTL-001; CTL-005; CTL-006; MEM-006; SEC-002 | Retain and integrate differently | First release | SRC-07; partial deterministic foundations | QC-CTL-03: hard obligations and policy cannot be overridden by model output |
| CAP-CTL-02 | Semantic drift evaluation | Shared Controller / Evaluator | CTL-003 | New capability | Deferred | Not established as qualified current capability | QC-CTL-04: separate execution, contract, context, state and semantic drift cases |
| CAP-CTL-03 | Adaptive rerouting/fallback | Shared Controller / Route Selector | CTL-004; CTL-005; CTL-006; CTL-007 | New capability | Deferred | No general live adaptive routing qualification | QC-CTL-05: only qualified role/envelope, bounded retries and append-only route history |
| CAP-CTL-04 | Optional Controller Model/advisory reviewer | Shared Controller / Optional Model Adapter | CTL-002; CTL-007 | New capability | Future possibility | Design proposal only | QC-CTL-06: optional, replaceable, no privileged authority |
| CAP-MEM-01 | Exact conversation/run archive | Conversation and Evidence Service | AI-004; MEM-001; NFR-004 | Redesign | First release | SRC-05/06/08; logs exist but not one product-wide archive contract | QC-MEM-01: exact original prompt/response and origin linkage retained |
| CAP-MEM-02 | Structured event memory | Event Authority Service | CTL-005; MEM-002; MEM-006; RPG-008 | New capability | Later release | Some domain records exist; general event ledger absent | QC-MEM-02: append-only corrections, provenance and status |
| CAP-MEM-03 | Active continuity projection | Context Projection Service | MEM-003; MEM-005; MEM-007 | Redesign | Later release | SRC-05/08 provides request-context foundation only | QC-MEM-03: rebuildable projection, obligations and source links |
| CAP-MEM-04 | Long-term indexed memory | Memory Retrieval Adapter | MEM-004; RAG-005 | Retain and integrate differently | Later release | SRC-09 is corpus RAG, not session-memory authority | QC-MEM-04: retrieval discovers sources; never becomes canonical authority |
| CAP-MEM-05 | Context budget and safe handoff | Context Materializer | AI-004; MEM-005; MEM-007 | Retain and integrate differently | First release | SRC-05/07/08; tokenizer/output budget foundation | QC-MEM-05: exact rendered-token accounting, mandatory content, visible overflow |
| CAP-RPG-01 | Dedicated stateful RPG workspace | RPG Mode / Session Orchestrator | RPG-001; UX-001; UX-005 | New capability | Later release | TaskScale Drift is a fixture, not RPG implementation | QC-RPG-01: honest availability and session origin/continuity |
| CAP-RPG-02 | Player agency and OOC/IC distinction | RPG Mode / Interaction Contract | RPG-002; RPG-003 | New capability | Later release | Owner requirement; no product-level implementation evidence | QC-RPG-02: never invent player action; explicit OOC boundary |
| CAP-RPG-03 | RPG validated event/state ledger | RPG Mode / Event Authority | RPG-004; RPG-005; RPG-008 | New capability | Later release | TaskScale fixture only; full state manager absent | QC-RPG-03: chronology, location, inventory, payer, relationships and knowledge |
| CAP-RPG-04 | Configurable round/session checkpoints | RPG Mode / Checkpoint Service | RPG-006; RPG-007; RPG-008 | New capability | Later release | Not established in reviewed product source | QC-RPG-04: explicit last-playing-session trigger independent of world clock |
| CAP-RAG-01 | Library preparation/source inventory | RAG Search / Collection Service | RAG-001; RAG-002 | Retain and integrate differently | First release | SRC-09; documented source-preparation engine | QC-RAG-01: immutable original source and separate derived outputs |
| CAP-RAG-02 | Dense embedding/index | RAG Search / Index Service | RAG-001; RAG-002; RAG-003 | Retain and integrate differently | First release | SRC-09; BGE-M3/SQLite source and docs | QC-RAG-02: fingerprint, dimension, containment, resume and integrity |
| CAP-RAG-03 | Hybrid lexical+dense retrieval | RAG Search / Retrieval Service | RAG-001; RAG-003; RAG-004; SEC-002 | Retain and integrate differently | First release | SRC-09 plus SRC-06; hybrid engine exists, retrieval is embedded in PipelineRunner | QC-RAG-03: provenance, relevance-not-truth warning, no implicit all-chat retrieval |
| CAP-RAG-04 | Reranker integration | RAG Search / Optional Reranker Adapter | RAG-003; RAG-004 | New capability | Deferred | Explicitly deferred in reviewed RAG documentation | QC-RAG-04: exact reranker identity/API/evaluation before enablement |
| CAP-RAG-05 | Independent RAG Search workspace | RAG Search / Workspace Facade | RAG-001; RAG-005; UX-001; UX-002 | Redesign | First release | SRC-09; shell present only as legacy modules/menu, full UX unproven | QC-RAG-05: separate workspace; final R1 breadth remains PM OPEN-10 |
| CAP-BEN-01 | Approved condition/scene catalogue | Tools [workspaceId=Other] / Benchmark Catalogue | BEN-001; BEN-011 | Retain and integrate differently | First release | SRC-10/11/12/14; multiple registries/manifests, authority not yet unified | QC-BEN-01: versioned catalogue and source identity |
| CAP-BEN-02 | Seeded campaign generator | Tools [workspaceId=Other] / Benchmark Generator | BEN-001; BEN-002 | New capability | First release | Design/QC-15 identify missing unified seeded generator in reviewed sources | QC-BEN-02: same input/catalogue/seed gives same frozen plan; no inference |
| CAP-BEN-03 | Deterministic campaign runner | Tools [workspaceId=Other] / Deterministic Runner | BEN-003; BEN-004; BEN-011; NFR-001 | Retain and integrate differently | First release | SRC-10/11; serial/checkpointed machinery with differing ledgers | QC-BEN-03: immutable manifest, stable jobs and append-only attempts |
| CAP-BEN-04 | Single benchmark execution boundary | Tools [workspaceId=Other] / P6-B Boundary | BEN-005; BEN-006; BEN-010; BEN-012; UX-005 | Redesign | First release | SRC-10/11/12/13/14; several direct/conditional paths; universal enforcement unproven | QC-BEN-04: every formal generation route fails before inference when boundary unavailable |
| CAP-BEN-05 | Temporary benchmark processor policy | Tools [workspaceId=Other] / P6-A Coordinator | BEN-006; BEN-007; BEN-008; BEN-009; BEN-010; BEN-012; NFR-002; SET-003 | Retain and integrate differently | First release | SRC-15/16; same-workspace transaction sequence is sound; cross-root scope incomplete | QC-BEN-05: host lock, journal, AC/DC readback and independent restoration |
| CAP-BEN-06 | Append-only attempt/stage evidence | Tools [workspaceId=Other] / Evidence Service | BEN-004; BEN-011; NFR-001; NFR-004 | Redesign | First release | SRC-10/11/12/14; IDs and records exist with schema/provenance gaps | QC-BEN-06: immutable plan, distinct attempts/stages and finish/integrity status |
| CAP-BEN-07 | Observed Performance Ledger | Tools [workspaceId=Other] / Evidence Analytics | BEN-011; NFR-002; NFR-004 | New capability | Later release | Existing logs, no unified trust-separated ledger | QC-BEN-07: observations append-only and never auto-promote qualification |
| CAP-BEN-08 | Certified Capability Registry | Shared Qualification Registry | BEN-011; CTL-004; CTL-007; MOD-002; MOD-004 | New capability | Later release | Registry concept/partial model records; no trust-bearing product registry | QC-BEN-08: exact qualification envelope, independent review, expiry/suspension |
| CAP-BEN-09 | Contribution/workload-relief analytics | Evidence Analytics | CTL-003; CTL-005; NFR-002 | New capability | Later release | Proposal only; no complete current capability | QC-BEN-09: measured contribution and repeated-work evidence, no unsupported inference |
| CAP-SET-01 | Central settings ownership | Settings / Configuration Resolver | BEN-007; SET-001; SET-002; SET-003 | Redesign | First release | Launcher, model, generation, RAG and benchmark settings are distributed | QC-SET-02: one source-of-truth owner per setting and visible effective value |
| CAP-SET-02 | Versioned profile/policy registry | Settings / Profile Registry | AI-006; BEN-007; SET-002; SET-003 | Redesign | First release | Existing profiles/configs are partial and differently scoped | QC-SET-03: typed schema, immutable refs, precedence and version identity |
| CAP-OPS-01 | Diagnostics/logs/progress | Tools [workspaceId=Other] / Observability Service | NFR-003; NFR-004; UX-003; UX-004 | Retain and integrate differently | First release | Existing module logs/diagnostics vary; no uniform capability surface | QC-OPS-01: progress, elapsed time, errors and operation identity |
| CAP-OPS-02 | Recovery journal and transaction safety | Shared Recovery Service | BEN-009; BEN-010; NFR-001 | Retain and integrate differently | First release | SRC-15/16; processor transaction foundation with known cross-root/restore gaps | QC-OPS-02: recovery is durable, discoverable and blocks unsafe continuation |
| CAP-SEC-01 | Permissioned tool/system actions | Shared Permission Service | NFR-006; SEC-002; SEC-003 | Redesign | First release | Runtime lifecycle guards exist; product-wide permission model not established | QC-SEC-01: least privilege, explicit consent and no model self-grant |
| CAP-FUT-01 | Browser/voice/vision/action integrations | Optional Adapter Catalogue | SEC-001; SEC-002 | New capability | Future possibility | No first-release dependency or complete supported implementation | QC-FUT-01: explicit opt-in, privacy/security adapter review |

## 6. Requirement-to-capability traceability register

All 70 Design v0.1 requirements are listed. QC identifiers are proposed challenge/test IDs for the architecture package; QC owns their independent acceptance and may revise the test implementation while preserving the requirement linkage.

| Requirement ID | Capability link(s) | Proposed acceptance / QC test |
|---|---|---|
| GOV-001 | Cross-cutting overlay on all capability records; excluded from atomic pair set | QC-GOV-01: end-state, roadmap and verified implementation are separate in every record |
| GOV-002 | Project governance gate; not a product-capability mapping | QC-GOV-02: no implementation order or target operation before PM authorization |
| GOV-003 | Cross-cutting overlay on all capability records; excluded from atomic pair set | QC-GOV-03: every capability has exactly one disposition and one roadmap status |
| GOV-004 | Cross-cutting independent-verification overlay on all capabilities and evidence services; excluded from atomic pair set | QC-GOV-04: independent verifier can reject producer evidence |
| UX-001 | CAP-RAG-05; CAP-RPG-01; CAP-UI-01; CAP-UI-02 | QC-UX-01: exactly five workspaces with honest R1 availability |
| UX-002 | CAP-RAG-05; CAP-UI-02; CAP-WF-02 | QC-UX-02: action discoverability and no legacy flat-menu dependency |
| UX-003 | CAP-OPS-01; CAP-UI-01 | QC-UX-03: operation progress and elapsed time are accurate |
| UX-004 | CAP-OPS-01; CAP-WF-01 | QC-UX-04: stage detail is inspectable without overwhelming ordinary use |
| UX-005 | CAP-BEN-04; CAP-MOD-03; CAP-RPG-01; CAP-UI-02; CAP-WF-02 | QC-UX-05: distinct operation classes have distinct presentation and contracts |
| AI-001 | CAP-MOD-02; CAP-MOD-03 | QC-AI-01: direct single-model interaction remains independent of workflow selection |
| AI-002 | CAP-WF-01; CAP-WF-03 | QC-AI-02: fixed workflow supports one or multiple model/tool stages |
| AI-003 | CAP-WF-01; CAP-WF-03 | QC-AI-03: same-model multiple stages are valid |
| AI-004 | CAP-MEM-01; CAP-MEM-05; CAP-WF-01 | QC-AI-04: origin conversation/turn links to run and final deliverable |
| AI-005 | CAP-WF-02 | QC-AI-05: user can explicitly choose/override workflow |
| AI-006 | CAP-MOD-04; CAP-SET-02; CAP-UI-03; CAP-WF-02; CAP-WF-05 | QC-AI-06: profile types remain separate, typed and versioned |
| MOD-001 | CAP-MOD-01; CAP-MOD-02; CAP-MOD-05 | QC-MOD-01: exact artifact hashes and sidecars are validated |
| MOD-002 | CAP-BEN-08; CAP-MOD-01; CAP-MOD-02; CAP-MOD-05 | QC-MOD-02: qualification binds to exact model/runtime/profile envelope |
| MOD-003 | CAP-MOD-03; CAP-MOD-05 | QC-MOD-03: manual use is distinct from automatic qualification |
| MOD-004 | CAP-BEN-08; CAP-MOD-05 | QC-MOD-04: no universal score or leaderboard decides role routing |
| CTL-001 | CAP-CTL-01; CAP-WF-04; CAP-WF-05 | QC-CTL-01: deterministic policy retains execution authority |
| CTL-002 | CAP-CTL-04 | QC-CTL-02: deterministic-only controller mode remains possible |
| CTL-003 | CAP-BEN-09; CAP-CTL-02; CAP-WF-04 | QC-CTL-03: drift types and signals remain separately evidenced |
| CTL-004 | CAP-BEN-08; CAP-CTL-03; CAP-MOD-05; CAP-WF-04; CAP-WF-05 | QC-CTL-04: route only to a permitted, qualified exact envelope |
| CTL-005 | CAP-BEN-09; CAP-CTL-01; CAP-CTL-03; CAP-MEM-02; CAP-WF-04 | QC-CTL-05: reroute adds evidence and never deletes prior output/obligations |
| CTL-006 | CAP-CTL-01; CAP-CTL-03; CAP-WF-04; CAP-WF-05 | QC-CTL-06: bounded branch/retry/time/token/resource limits |
| CTL-007 | CAP-BEN-08; CAP-CTL-03; CAP-CTL-04; CAP-MOD-05 | QC-CTL-07: fallback uses only role-qualified capability and retains review |
| MEM-001 | CAP-MEM-01 | QC-MEM-01: exact source conversation/run records are retained |
| MEM-002 | CAP-MEM-02 | QC-MEM-02: typed events and corrections are append-only |
| MEM-003 | CAP-MEM-03 | QC-MEM-03: projection rebuilds from canonical archive/events |
| MEM-004 | CAP-MEM-04 | QC-MEM-04: indexed result resolves back to source authority |
| MEM-005 | CAP-MEM-03; CAP-MEM-05 | QC-MEM-05: obligations, negation, values, units, dates and unknowns survive compaction |
| MEM-006 | CAP-CTL-01; CAP-MEM-02 | QC-MEM-06: summaries/proposals do not commit authoritative state |
| MEM-007 | CAP-MEM-03; CAP-MEM-05 | QC-MEM-07: exact rendered prompt budget and overflow are explicit |
| RPG-001 | CAP-RPG-01 | QC-RPG-01: session resumes with validated source-linked continuity |
| RPG-002 | CAP-RPG-02 | QC-RPG-02: GM never invents player speech/action/choice |
| RPG-003 | CAP-RPG-02 | QC-RPG-03: explicit OOC controls cannot be triggered by IC dialogue |
| RPG-004 | CAP-RPG-03 | QC-RPG-04: all required world-state domains have provenance |
| RPG-005 | CAP-RPG-03 | QC-RPG-05: unconfirmed/invalid state deltas do not commit |
| RPG-006 | CAP-RPG-04 | QC-RPG-06: configurable round markers/depths are honored |
| RPG-007 | CAP-RPG-04 | QC-RPG-07: explicit user session-end causes comprehensive checkpoint irrespective of in-world date |
| RPG-008 | CAP-MEM-02; CAP-RPG-03; CAP-RPG-04 | QC-RPG-08: projection corruption does not alter source event history |
| RAG-001 | CAP-RAG-01; CAP-RAG-02; CAP-RAG-03; CAP-RAG-05 | QC-RAG-01: standalone RAG workspace searches/inspects independently |
| RAG-002 | CAP-RAG-01; CAP-RAG-02 | QC-RAG-02: source corpus remains read-only through maintenance |
| RAG-003 | CAP-RAG-02; CAP-RAG-03; CAP-RAG-04 | QC-RAG-03: every passage retains document/chunk/position provenance |
| RAG-004 | CAP-RAG-03; CAP-RAG-04 | QC-RAG-04: direct simple chat does not invoke RAG unless declared |
| RAG-005 | CAP-MEM-04; CAP-RAG-05 | QC-RAG-05: source collections and session memory have distinct scope/permissions |
| BEN-001 | CAP-BEN-01; CAP-BEN-02 | QC-BEN-01: seed+catalogue+inputs reproduce plan identity |
| BEN-002 | CAP-BEN-02 | QC-BEN-02: generation creates manifest only; zero model generations |
| BEN-003 | CAP-BEN-03 | QC-BEN-03: runner makes no new random plan selection and does not edit manifest |
| BEN-004 | CAP-BEN-03; CAP-BEN-06 | QC-BEN-04: job, attempt and stage generation identities are distinct |
| BEN-005 | CAP-BEN-04 | QC-BEN-05: every formal generation route enters the mandatory boundary |
| BEN-006 | CAP-BEN-04; CAP-BEN-05 | QC-BEN-06: benchmark and qualification run applies verified configured ceiling before generation |
| BEN-007 | CAP-BEN-05; CAP-SET-01; CAP-SET-02 | QC-BEN-07: default 80%, owner-configurable 20–99, value frozen per run |
| BEN-008 | CAP-BEN-05 | QC-BEN-08: AC/DC independently preserve stricter original side |
| BEN-009 | CAP-BEN-05; CAP-OPS-02 | QC-BEN-09: durable journal, compare-before-restore and unresolved blocker |
| BEN-010 | CAP-BEN-04; CAP-BEN-05; CAP-OPS-02 | QC-BEN-10: fail-before-inference, cancellation and recovery negative tests |
| BEN-011 | CAP-BEN-01; CAP-BEN-03; CAP-BEN-06; CAP-BEN-07; CAP-BEN-08 | QC-BEN-11: reconstruct plan, actual runtime/settings/output and policy restoration |
| BEN-012 | CAP-BEN-04; CAP-BEN-05; CAP-MOD-03 | QC-BEN-12: ordinary chat/RPG never applies benchmark ceiling and is blocked while benchmark lease active |
| SET-001 | CAP-SET-01; CAP-UI-03 | QC-SET-01: each setting has one canonical owner/source |
| SET-002 | CAP-MOD-04; CAP-SET-01; CAP-SET-02; CAP-WF-05 | QC-SET-02: launch, generation, workflow, controller and resource profiles remain distinct |
| SET-003 | CAP-BEN-05; CAP-MOD-04; CAP-SET-01; CAP-SET-02 | QC-SET-03: effective version/hash frozen; changes do not rewrite active run |
| SEC-001 | CAP-FUT-01 | QC-SEC-01: core operation works offline when dependencies exist; network is opt-in |
| SEC-002 | CAP-CTL-01; CAP-FUT-01; CAP-RAG-03; CAP-SEC-01 | QC-SEC-02: retrieved/model content never overrides policy or invokes privileged action |
| SEC-003 | CAP-SEC-01 | QC-SEC-03: consequential actions require explicit authority/consent and are auditable |
| NFR-001 | CAP-BEN-03; CAP-BEN-06; CAP-OPS-02 | QC-NFR-01: interruption and recovery preserve prior records and avoid unsafe overwrite |
| NFR-002 | CAP-BEN-05; CAP-BEN-07; CAP-BEN-09; CAP-MOD-02 | QC-NFR-02: resource/concurrency evidence is measured and scoped |
| NFR-003 | CAP-OPS-01; CAP-UI-01 | QC-NFR-03: active/paused/failed/incomplete/recovered/success states are distinguishable |
| NFR-004 | CAP-BEN-06; CAP-BEN-07; CAP-MEM-01; CAP-OPS-01; CAP-WF-01 | QC-NFR-04: stable IDs and source references connect operation/evidence chain |
| NFR-005 | Cross-cutting shared-service architecture overlay; excluded from atomic pair set | QC-NFR-05: workspaces consume shared services rather than duplicate stores/implementations |
| NFR-006 | CAP-MOD-02; CAP-SEC-01; CAP-UI-01 | QC-NFR-06: Windows deployment is practical, inspectable and least-privilege |

## 7. Atomicity and decomposition notes

The Design capability register contains 46 IDs. This crosswalk preserves all 46 and identifies composite scope boundaries rather than silently creating new Design identifiers.

- CAP-MOD-05 is First release only for exact identity/technical compatibility foundations. Broader role certification and registry breadth remain Later release under CAP-BEN-08.
- CAP-RAG-05 is a First release workspace shell; the exact preparation/index/search breadth remains PM OPEN-10.
- CAP-MEM-05 is a First release exact-budget/safe-handoff foundation; full source archive/event/projection maturity is staged separately.
- CAP-RPG-01 through CAP-RPG-04 are **Later release** capabilities, all outside R1. A read-only purpose/roadmap presentation may identify the reserved workspace; no RPG implementation or actionable controls are implied.
- CAP-BEN-04/05/06 are first-release shared policy/evidence foundations, not independent menus or parallel policy implementations.
- CAP-OPS-02 shares the P6-A journal/recovery contract; it must not introduce a second processor-policy coordinator.
- CAP-UI-03 declares module metadata as packaging evidence only; service-level operational readiness controls user-facing availability.
- CAP-FUT-01 remains a future adapter category, not a hidden dependency of the first release.

## 8. Open points and review requests

1. Design delta review: verify the PM-ratified visible Tools label with stable workspace identity Other, including navigation/state clarity.
2. PM: accept the corrected normalized totals (29 First release / 10 Later release / 5 Deferred / 2 Future possibility). No Later release, Deferred or Future possibility capability is promoted into R1 by this correction.
3. QC: challenge all 46 capability links and all 70 requirement mappings, especially qualification-envelope invalidation, status precedence, and BEN-012's “block interactive generation during benchmark lease” test.
4. PM/QC: the evidence/source inventory for current repo and PR #16 is not target-install evidence; all target facts remain Unknown until separately authorized target review.
5. Engineering: before implementation, complete a final constrained source-wide generation transport scan and reconcile any additional direct API callers. Unknown/uninspected paths remain fail-closed, not presumed compliant.

## 9. Provenance and change control

This is a derived Engineering crosswalk against the exact Design v0.1 SHA in the header. If Design changes capability or requirement wording, update the mappings with an explicit revision crosswalk; do not silently overwrite the accepted identifiers. Source hashes refer to the exact branch/revision stated in each row.

No source, configuration, installer, test harness, active campaign, RAG index or target workstation was modified by producing this document.


## 10. OM-ORD-003 traceability and product-state correction record

### 10.1 Controlling inputs and relationship semantics

This reconciliation is against the accepted Design source `LOCALAI-PRODUCT-GOALLINE-001 v0.1.0`, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`, Section 17 (70 requirement IDs), and PM Decision `PM-DECISION-2026-12-28-05`, blob `eb5e5a7505bacc54c0fc6a71695554af272b8c31`. This Engineering document alone is edited; the accepted Design artifact remains unchanged.

A capability/requirement pair is **direct** only where the capability's stated responsibility implements or owns a material part of that requirement's acceptance obligation. A capability is not linked merely because it consumes, depends on, is affected by, or records evidence from another service. The forward table and reverse register are generated from one canonical set of `(CapabilityId, RequirementId)` pairs.

The four explicit cross-cutting requirements are global overlays, not atomic pair relations:

| Requirement | Treatment |
|---|---|
| GOV-001 | Applies to every capability record: end-state, R1 placement and verified implementation remain separate. |
| GOV-003 | Applies to every capability record: disposition and roadmap remain separate fields. |
| GOV-004 | Applies across capability/evidence production: independent verification can reject producer evidence. |
| NFR-005 | Applies to the shared-service architecture: workspaces consume shared capabilities rather than duplicating stores/implementations. |

They are not expanded into misleading many-to-many per-capability links. `GOV-002` is different: it is a project-governance authorization gate requiring PM acceptance before architecture/implementation orders. It has no product-capability owner and is explicitly excluded from the product pair set. It is retained in the 70-row requirement register as a governance gate, not dropped.

### 10.2 Forward-only pairs from the original registers (18)

| Pair | Decision | Rationale |
|---|---|---|
| CAP-UI-01 → UX-001 | Keep | The application shell owns the five-workspace surface and its honest entry/navigation presentation. |
| CAP-UI-03 → MOD-001 | Remove | Module dependency declarations do not establish exact model artifact/sidecar identity; model catalog/qualification capabilities own that. |
| CAP-UI-03 → SET-002 | Remove | Module metadata is not the typed generation/launch/workflow/controller profile registry. |
| CAP-MOD-01 → MOD-003 | Remove | Artifact identity is not the manual-versus-automatic access decision; direct chat and qualification own that distinction. |
| CAP-MOD-04 → SET-003 | Keep | Model-specific generation presets are versioned and their effective values are frozen for a run. |
| CAP-MOD-05 → CTL-004 | Keep | A permitted reroute requires exact model/runtime/profile qualification, owned by the qualification registry. |
| CAP-MOD-05 → CTL-007 | Keep | Qualified fallback eligibility depends directly on exact capability qualification. |
| CAP-WF-04 → CTL-003 | Keep | The adaptive task-graph/controller is the capability that detects defined drift types. |
| CAP-WF-04 → CTL-005 | Keep | Controller rerouting must preserve obligations and prior attempts as it changes route. |
| CAP-WF-05 → CTL-004 | Keep | Versioned controller policy profiles constrain which alternate route is permitted. |
| CAP-CTL-01 → CTL-006 | Keep | Deterministic obligation/route checks directly enforce bounded branches, retries and policy limits. |
| CAP-MEM-02 → RPG-005 | Remove | The generic event store records status/provenance; RPG state authority owns the domain-specific validation/commit gate. |
| CAP-MEM-02 → BEN-011 | Remove | Benchmark attempt/runtime/output/restoration provenance belongs to benchmark/evidence capabilities, not generic event memory. |
| CAP-RPG-01 → UX-005 | Keep | The dedicated RPG workspace directly distinguishes RPG execution from chat, workflows and benchmark operations. |
| CAP-BEN-01 → BEN-002 | Remove | A condition/scene catalogue is not the plan generator and does not itself guarantee zero inference during materialization. |
| CAP-SET-01 → SET-002 | Keep | Central configuration ownership directly preserves distinct typed settings/profile domains rather than one flattened settings record. |
| CAP-FUT-01 → SEC-003 | Remove | Optional integration adapters consume the shared permission service; they do not own consent/authorization policy. |
| CAP-CTL-01 → AI-004 | Remove | Returning a final workflow answer to its originating conversation belongs to workflow/origin conversation services, not deterministic obligation checks. |

### 10.3 Reverse-only pairs from the original registers (14)

| Pair | Decision | Rationale |
|---|---|---|
| CAP-BEN-05 → NFR-002 | Add | The host processor coordinator directly bounds concurrent generation and records measured policy/resource effects. |
| CAP-BEN-05 → SET-003 | Add | The coordinator consumes and binds the immutable effective policy revision/hash to the active processor transaction. |
| CAP-BEN-06 → SET-003 | Remove | Evidence captures a frozen setting identity but does not own settings versioning or effective-value resolution. |
| CAP-CTL-01 → MEM-006 | Add | Deterministic validation directly prevents unverified model proposals/summaries from committing authoritative state. |
| CAP-MEM-02 → CTL-005 | Add | Append-only source-linked events directly preserve prior obligations and attempt history through reroute. |
| CAP-MOD-02 → NFR-002 | Add | Runtime adapters/process lifecycle directly preflight and expose exact resource/process facts needed for predictable, measured operation. |
| CAP-MOD-03 → BEN-012 | Add | First-class ordinary direct chat is the concrete non-benchmark generation path that must never apply benchmark-only processor policy. |
| CAP-OPS-02 → SEC-003 | Remove | A recovery journal preserves transaction state; it does not grant or decide permission for consequential actions. |
| CAP-RAG-05 → MEM-004 | Remove | An independent user-source RAG workspace is not the session-memory retrieval/authority layer. |
| CAP-RAG-05 → RAG-005 | Add | The independent RAG workspace directly separates user source collections from session memory scopes. |
| CAP-SEC-01 → SEC-001 | Remove | Permissioned action handling is not the direct owner of local/offline-by-default deployment; the core shell and optional integration boundary own that obligation. |
| CAP-SET-01 → BEN-007 | Add | Central settings ownership resolves the owner-configurable 80% default and 20–99 policy setting. |
| CAP-SET-02 → BEN-007 | Add | The versioned profile/policy registry directly stores and versions the configurable benchmark ceiling. |
| CAP-UI-03 → UX-002 | Remove | Module dependency declarations do not provide purpose-led navigation; Workspace Navigation and workflow/RAG catalogues do. |

### 10.4 Reproducible canonical-set check

The original comparison produced 18 forward-only pairs and 14 reverse-only capability pairs after the four wildcard overlays were excluded. QC's reported 15th reverse discrepancy is the `GOV-002` governance marker; it is not a fifteenth product pair. The original registers also contained explicit wildcard references in both directions; all such tokens were removed from atomic pair cells before comparison. The decisions above retain 10 of the forward-only pairs, add 9 of the reverse-only pairs, remove the other disputed pairs, and preserve the original direct overlap. The resulting canonical set contains **159 direct pairs**.

Reproduction procedure (run against the two tables in §§5–6):

1. Parse every `CAP-...` row's Requirements cell into exact `(CapabilityId, RequirementId)` strings for the forward set.
2. Parse every product requirement row's Capability link(s) cell into the same pair form for the reverse set.
3. Exclude `GOV-001`, `GOV-003`, `GOV-004` and `NFR-005` from both pair sets; treat `GOV-002` as a governance gate, not a pair.
4. Normalize IDs (trim whitespace; preserve exact IDs; deduplicate pairs); sort lexically only for deterministic reporting.
5. Assert `ForwardPairs.SetEquals(ReversePairs)`, `ForwardPairs.Count == 159`, and that every one of the other 65 product requirement IDs has at least one direct capability link.
6. Assert 46 capability rows, 70 requirement rows, and the exact roadmap totals below.

**Result recorded for this revision:** forward pair count 159; reverse pair count 159; set equality true; unmapped direct product requirements 0; wildcard overlay count 4; governance-only requirement count 1; capability rows 46; requirement rows 70.

### 10.5 Roadmap and workspace corrections

The four RPG capabilities remain outside R1 and are normalized to **Later release**, matching their accepted Design requirement roadmap of R2. Normalized capability counts are:

| Status | Count |
|---|---:|
| First release | 29 |
| Later release | 10 |
| Deferred | 5 |
| Future possibility | 2 |
| **Total** | **46** |

Visible workspace label **Tools** maps to stable workspace identity **Other**. This is not a rename of the accepted Design baseline identity and does not create a sixth workspace.

### 10.6 PM Decision 07 technical correction scope

PM Decision 07 / OM-ORD-009 refines P6 process creation, owner-enrollment security, request-boundary evidence and proposed-test contracts. Those details are specified in the ADR, P6 specification and route-inventory addendum. This correction introduces no new product capability or requirement and does not alter capability-to-requirement pairs, roadmap disposition or the accepted Design baseline. The unchanged canonical state remains 46 capability rows, 70 requirement rows, 159 forward and 159 reverse direct pairs with exact set equality, zero unmapped direct product requirements, and roadmap totals 29 First release / 10 Later release / 5 Deferred / 2 Future possibility. All four RPG capabilities remain Later release.
