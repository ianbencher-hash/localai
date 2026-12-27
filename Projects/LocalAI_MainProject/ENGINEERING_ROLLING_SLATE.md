# LocalAI Engineering Rolling Slate

**Document ID:** LOCALAI-ENG-SLATE-001  
**Version:** 0.1.0  
**Owner:** Engineering  
**Status:** Working architecture record; not an accepted architecture specification  
**Last reconciled:** 2026-12-27  
**Branch:** `engineering-architecture-slate-2026-12-27`  
**Base source revision:** `main` at `3315fc1c6925b48257605dc89e6c93b48e67915c`

This is the Engineering-owned rolling work record. It is deliberately separate from `PM_STATE.md`, `CONTINUITY_CONTEXT.md`, QC records and `EXECUTIONER_STATE.md`. It records Engineering analysis, evidence, recommendations, unresolved questions and proposed handoff readiness. It does not grant implementation authority.

---

## 1. Authority and governing inputs

1. **Controlling PM order:** `PM-DECISION-2026-12-27-03`, [PM Acceptance and Engineering Architecture Order](https://github.com/ianbencher-hash/localai/blob/project-continuity-context-2026-12-26/Projects/LocalAI_MainProject/ASSESSMENTS/PM_ACCEPTANCE_COMPREHENSIVE_GOAL_LINE_AND_ENGINEERING_ARCHITECTURE_ORDER_2026-12-27.md), blob `993247c0b459ace0da12f5ef7235c27a2040b95e`.
2. **Accepted product baseline:** `LOCALAI-PRODUCT-GOALLINE-001`, Design v0.1.0, exact Library artifact SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`, 1,250 lines. This exact accepted artifact is not committed to GitHub. A materialized copy used for analysis was verified against the PM-accepted hash. Do not substitute another copy without hash verification.
3. **Supplementary memory input:** `PM-ARCH-INPUT-2026-12-27-01`, [PM Assessment: Adaptive Context Memory Management](https://github.com/ianbencher-hash/localai/blob/project-continuity-context-2026-12-26/Projects/LocalAI_MainProject/ASSESSMENTS/PM_ASSESSMENT_ADAPTIVE_CONTEXT_MEMORY_MANAGEMENT_2026-12-27.md), blob `69683cfe4a6a5e36aec1b2eefd3b4887d5b04306`.
4. **QC records:** QC Master Register blob `a8b9ac30d9f5397688b6c20ee8f96eb5b0d35fee` and QC Design Review Input blob `7ac190d507c40dac29eb854ffc9eee7c7bdacb65`, branch `qc-source-inventory-2026-12-27`. PR #17 remains open and unmerged.
5. **Executioner boundary:** Executioner-owned `EXECUTIONER_STATE.md` is a separate record. Engineering does not edit it or issue it implementation work directly. PM must issue each implementation order.

### Authority rules

- PM owns programme scope, sequencing, decisions and implementation orders.
- Owner-reserved decisions remain with the owner, normally consolidated through PM.
- Engineering owns technical architecture and bounded implementation recommendations.
- QC independently challenges source/evidence traceability and acceptance-test adequacy.
- Executioner implements only after a separate PM order.
- The architecture phase is documentation and specifically scoped read-only source inspection only. No code/config/installer/test-harness changes, target operations, power changes, state migration, runtime/model preparation, inference, benchmark/queue execution, Qwen qualification, RAG data changes, merge or release are authorized.

---

## 2. Engineering mandate

Design v0.1 is the accepted product direction. Engineering's job is to determine the best feasible implementation path from the current source and evidence to that end-state, while preserving a reusable architecture for later stages.

The current UI is an overloaded launcher with multiple nested historical menus and capabilities at differing levels of readiness. The goal is not to preserve the current menu taxonomy. It is to expose the five accepted workspaces:

- AI Assistant
- RPG Mode
- RAG Search
- Other
- Settings

Implementation modules are subordinate building blocks. They are not automatically user-facing destinations. The product must present capabilities by user purpose, availability and qualification state, not by script folder or legacy menu number.

Engineering will consult the owner and PM as meaningful architecture choices emerge, and use Design and QC input before the package is frozen.

---

## 3. Confirmed source baseline and first observations

### 3.1 Repository snapshot

- Repository: `ianbencher-hash/localai`
- Canonical `main` at review: `3315fc1c6925b48257605dc89e6c93b48e67915c`.
- PM continuity records are on a separate unmerged branch; QC source records are on a separate unmerged branch; Executioner state is on its own branch. These refs are not interchangeable.
- Main branch source is repository evidence, not proof of exact target installation or current target runtime behaviour.

### 3.2 Launcher and navigation

Inspected source:

- `LocalAI/Start_LocalAI.bat` — blob `a4a828eb45f80d87d1ef9a8c3b16411caf5a8ef1`.
- `LocalAI/Launcher/Core/Launcher.ps1` — blob `eed682bfc9f564fae95204145f4e55776704accf`.
- `LocalAI/Documentation/LAUNCHER_README.txt` — blob `449831d4a0eecb3cce73a67529f4847535cd69bc`.
- `LocalAI/README.txt` — blob `4ba9fa951d5807556f562c250ad999f8ccb7785e`.

Confirmed observations from `main`:

1. The launcher discovers immediate child folders under `Launcher/Modules` that contain an enabled `module.json`.
2. It validates required manifest fields, entry-point containment and existence, and declared `RequiredPaths`.
3. Its displayed status is `Ready` when declared paths are present, or `Needs setup` when one or more are missing. This is a path-presence result, not a full dependency, service-health or qualification check.
4. The main dashboard displays every discovered module as a numbered item and invokes the selected module's PowerShell entry point directly.
5. Main currently contains nine module folders: CalculationVerifier, ChatEnvironment, KoboldCpp, PipelineRunner, Qwen4PleInference, RAGEmbedding, RAGLibrary, RuntimeManager and StandaloneBenchmarks. Eight have a `module.json` and are discoverable by the current launcher; `Qwen4PleInference` contains only `Qwen4SemanticPilot.ps1` and no module manifest, so the current discovery routine skips it.
6. Several of those are implementation services or specialized sub-capabilities, not natural top-level user workspaces.
7. The root `LocalAI/README.txt` currently identifies the product as “Standalone Benchmark Workbench v0.16.4”, despite the accepted comprehensive LocalAI goal-line. This is a documentation inconsistency, not proof of runtime behaviour.

**Engineering finding:** module discovery is a useful bounded plugin mechanism, but it is not a sufficient application architecture. The present dashboard exposes modules directly and treats declared path presence as readiness. The redesigned shell needs a capability/workspace layer and explicit service contracts above the implementation modules.

### 3.3 Cross-module coupling and UI-boundary observations

Additional exact source inspection on `main`:

- `ChatEnvironment/run.ps1` contains its own KoboldCpp port/process checks and invokes `KoboldCpp/run.ps1 -CoordinatorMode` when it needs a model selected and launched. It separately owns Open WebUI start/health/stop behaviour.
- `RuntimeManager/run.ps1` separately provides verified KoboldCpp start/switch/unload/stop operations and is imported by PipelineRunner and benchmark execution code. This creates overlapping process-lifecycle responsibility. Engineering should make Runtime Manager (or a successor lifecycle service) the single authority for model runtime ownership, while Open WebUI remains a separate service adapter. ChatEnvironment should orchestrate those services rather than reimplement model lifecycle.
- `PipelineRunner/run.ps1` combines direct single-request generation, fixed pipeline execution, profile/preset inspection and editing, context diagnostics, recovery-council review, reliability diagnostics and benchmark-review export in one entry menu. The mechanics may be reusable; the current menu grouping is not the product capability hierarchy.
- `RAGLibrary/run.ps1` handles source inventory/preparation and read-only source browsing; `RAGEmbedding/run.ps1` handles dense indexing, lexical index maintenance and dense/hybrid search. These are distinct operations under one RAG Search workspace, not two top-level workspaces.
- `CalculationVerifier/run.ps1` is a deterministic verification capability. It is better treated as a shared workflow/tool service and a diagnostic action in Other than as a primary workspace.
- `StandaloneBenchmarks/run.ps1` is a substantial user-facing workbench with queue construction, job selection, execution, cooldown, recovery and diagnostics. It belongs under the benchmark capability area in Other and must converge on the shared benchmark execution boundary.
- `Qwen4PleInference/Qwen4SemanticPilot.ps1` on main is an isolated seven-request semantic-pilot script tied to its own registry/gate/manifest. The folder is not a discovered module, and this source is not the target Qwen35Inference v0.2.10 module recovered by QC Follow-up 02. Do not merge these source identities or expose this script as a generally qualified model experience.

**Architecture implication:** the current module system mixes UI entrypoints, orchestrators and reusable services. Refactoring must separate the user-facing capability facade from service ownership and implementation adapters. Reuse must be decided at the responsibility/contract level, not by promoting each existing module to a workspace.

### 3.3 Existing foundations that should be evaluated for reuse

These are documented/repository foundations, not blanket claims of target qualification:

- Runtime and process lifecycle: `Launcher/Modules/RuntimeManager`.
- Direct model interaction: `ChatEnvironment` and `KoboldCpp` paths.
- Fixed workflows: `PipelineEngine.ps1`, `PipelineRunner` and existing pipeline definitions.
- Deterministic output checks: `PipelineOutputValidator.ps1` and Pipeline Output Contracts v0.13.0.
- Declarative task graph validation: `TaskGraphValidator.ps1` and Task Graph Foundation v0.14.0. This validator must not be described as a general live planner or adaptive DAG scheduler without further evidence.
- Context accounting and handoff: Context Handoff Manager v0.9.1; exact rendered prompt/tokenizer preflight and unsafe-truncation stop are useful foundations.
- RAG preparation and derived indexes: RAG Library Preparation v0.6.1, BGE-M3 Embedding/Indexing v0.7.1, Hybrid Retrieval v0.7.2 and Pipeline Research Foundation v0.11.0.
- Benchmark mechanics: Standalone Benchmark Workbench v0.16.x, Execution Campaign v0.5 source line and related controller/generator design proposal. These sources exist on different refs and are not presumed to be one coherent installed package.
- Processor transaction safety: TemporaryProcessorCeiling helper and v0.16.0 safety design.

### 3.4 Benchmark execution-policy gap

The inspected main-branch Standalone Benchmarks source has an optional `UseProcessorCeiling` argument. Its ordinary pending-queue route invokes the benchmark function without that switch; a separate route explicitly acquires the ceiling. The open PR #16 ExecutionCampaign source also contains conditional policy acquisition in some paths. PM-ratified BEN-005/BEN-006 require every benchmark route to pass through one supported boundary.

The current helper acquires its same-workspace exclusive lock before reading the active scheme and AC/DC baselines. That is the safer order. Design v0.1 §9.6 lists baseline read before lock acquisition; the engineering architecture must correct this sequence. Same-workspace source ordering is not evidence of cross-workspace serialization or complete race-test coverage.

No target-machine claim is inferred from these repository findings.

### 3.5 Protected and unqualified states

- Preserve the existing 72-job Prepared ExecutionCampaign state. No reset, migration, archive or reinitialization is authorized.
- Do not conflate the old Campaign Center caller/callee mismatch with a general failure of all pipeline mechanics.
- Qwen4 remains unqualified. Source/runtime readiness, technical smoke and semantic qualification are distinct.
- Do not modify `E:\RAG` or any RAG source/index data in this phase.

---

## 4. Architectural direction under evaluation

### 4.1 Product shell over capability services

Proposed layering:

1. **Application shell and workspace navigation:** five purpose-led workspaces, session identity, status/progress, clear unavailable/blocked states.
2. **Capability catalogue/registry:** stable capability IDs, user-facing label/purpose, owning workspace, supported invocation, release status, setup dependencies, evidence maturity and permission/resource needs.
3. **Application/service layer:** typed calls for model/runtime, workflow, retrieval, memory/context, validation, benchmark execution, configuration, evidence and recovery.
4. **Implementation adapters:** existing PowerShell/Python modules and runtime adapters behind the service contracts.
5. **Persistent data/evidence:** configuration, original sources, derived indexes, campaign manifests, immutable attempts and recovery journals, each with explicit authority/ownership.

A workspace calls a supported capability/service. It must not infer that a folder existing means a feature can run. A capability should not be exposed as runnable until its prerequisites and declared contract have passed the required readiness checks.

### 4.2 Status dimensions must not be collapsed

Engineering recommends keeping separate:

- **Roadmap status:** First release / Later release / Deferred / Future possibility.
- **Functional disposition:** Retain as-is / Retain and integrate differently / Redesign / Replace / Archive / New capability.
- **Operational readiness:** for example Available, Needs setup, Blocked, Unavailable. Exact vocabulary needs Design/PM agreement.
- **Qualification/evidence maturity:** repository, static, synthetic, CI, package, target, runtime, semantic, certified as applicable.

A single “Ready” flag must not imply all four. An unqualified but manually usable model may be available for explicit manual use while remaining ineligible for automatic routing.

### 4.3 Workspace responsibility proposal

| Workspace | User-facing responsibility | R1 direction |
|---|---|---|
| AI Assistant | Direct model chat and a small catalogue of fixed workflows. | First-release core. Direct model use remains independent of pipelines. |
| RPG Mode | Stateful GM/session experience. | Workspace destination reserved; full capability deferred to the later RPG stage. Do not make it look implemented prematurely. |
| RAG Search | Independent source search, inspection and verified preparation/index actions. | Workspace shell required; breadth depends on OPEN-10 and verified target evidence. |
| Other | Benchmark campaign building/inspection, diagnostics, asset verification and supporting utilities. | Purpose-grouped tools, not a second flat script menu. |
| Settings | Canonical configuration and profile/policy management. | First-release foundation; each setting has one owner and visible effective value. |

### 4.4 Adaptive Context Memory Management

Treat this as a coordination capability across existing and planned responsibilities, not a monolithic memory subsystem.

- Persistent memory/source authority owns original records, typed events, corrections and provenance.
- Context selection/assembly decides what is eligible and useful for one request and creates an ephemeral, traceable context packet.
- Controller policy decides whether and how context selection is invoked; it cannot override authority, mandatory instructions, permissions or budgets.
- Resource services provide verified tokenizer/context-window/runtime/resource inputs; they do not mutate OS/runtime settings.
- Runtime caches are optional, disposable execution optimizations. They are not memory, truth or evidence authority.
- Execution evidence records packet identity, selected source/version references, transformations, exclusions, token accounting, policy and model/runtime identity, subject to the eventual privacy policy.

R1 candidate foundation only: declared source scope; pinned mandatory obligations; deterministic inclusion/selection rules; exact rendered-request accounting; packet/source identity; visible overflow failure. Full adaptive retrieval, authority-aware ranking, distillation and resource-adaptive selection remain later-stage candidates. No new R1 requirement is inferred.

### 4.5 Benchmark subsystem

The intended contract is:

- Generator selects approved conditions and a seed, then materializes an immutable campaign manifest. It does not run inference.
- Planned job, attempt and stage generation have separate stable identities.
- Runner executes the frozen manifest deterministically and records actual deviations; retries append attempts instead of overwriting history.
- One Benchmark Execution Boundary owns all benchmark entry routes, preflight, resource policy, execution lifetime, cancellation, cleanup, restoration and unresolved-recovery blocking.
- Ordinary chat/RPG work does not enter benchmark-only processor policy.
- Evidence distinguishes planned work, dispatched work, model/API completion, contract completion and semantic assessment.

### 4.6 RAG and memory separation

RAG source collections remain read-only. Derived chunks, embeddings and indexes remain separately rebuildable. Retrieval is task-declared, not automatically invoked for every chat. Session memory and user-owned source libraries can share retrieval mechanics but not authority, permissions or retention by accident.

---

## 5. Initial roadmap normalization proposal

The accepted Design capability map uses six functional dispositions and four permitted roadmap statuses. Several existing rows combine a roadmap status with a stage qualifier. The following is an initial normalization recommendation using the accepted staged roadmap; it does not change functional disposition.

| Capability ID(s) | Current wording needing normalization | Recommended single roadmap status | Nuance to preserve in rationale |
|---|---|---|---|
| CAP-MOD-05 | First release foundation; broader certification later | First release | Ship a bounded identity/compatibility foundation; full certification expands later. |
| CAP-WF-03 | First release foundation | First release | Same-model multi-stage workflow support is part of the fixed-workflow foundation. |
| CAP-CTL-01 | First release foundation | First release | Deterministic obligation/output checks are bounded R1 mechanics, not the full controller. |
| CAP-MEM-01 | First release foundation | First release | Preserve source/run identity and origin mapping; full archive/event store evolves later. |
| CAP-MEM-05 | First release foundation; enhance later | First release | Exact context budgets and safe handoff now; adaptive distillation later. |
| CAP-RPG-01 through CAP-RPG-04 | Deferred/later release | Later release | Stage 3 RPG destination; not part of the R1 usable slice. |
| CAP-RAG-01 through CAP-RAG-03 | First release where target evidence supports | First release | R1 candidate, gated per capability by exact target/source evidence and PM OPEN-10. |
| CAP-RAG-05 | First release shell; full scope open | First release | The workspace shell is R1; individual operations remain capability/evidence gated. |
| CAP-BEN-07 | Later release foundation | Later release | First release preserves useful attempt evidence; unified observed-ledger capability follows. |
| CAP-CTL-04 | Future/later | Later release | Optional advisory model is not mandatory; revisit at the controller stage. |

All other capability rows already use one permitted roadmap status. The final map must keep functional disposition and roadmap status separate and split a row only if it actually combines independent capabilities.

---

## 6. Initial dependency-ordered implementation package proposal

This is decomposition for PM review, not authorization to execute.

| Order | Candidate package | Main dependencies | Completion evidence expected |
|---|---|---|---|
| A0 | Shared identity/configuration and capability contracts | Accepted architecture; stable IDs and schema/version rules | Contract/schema tests; ownership and precedence tests |
| A1 | Five-workspace shell and capability presentation | A0; Design interaction agreement | Navigation tests; hidden/blocked/unavailable status tests; no direct bypass paths |
| A2 | Model/runtime catalogue and lifecycle adapters | A0; exact model/runtime evidence | Hash/sidecar checks; process ownership/start/stop/recovery tests |
| A3 | Direct chat and fixed workflow vertical slice | A2; context/output contracts; origin conversation identity | Manual direct-chat test; fixed-route integration; source/handoff/output validation; origin return |
| A4 | Deterministic context packet and request-budget foundation | A0/A3; tokenizer/template contracts | Exact budget, pinned-obligation, provenance and visible-overflow tests |
| A5 | Benchmark catalogue, seeded generator and frozen manifest | A0; approved scene/condition catalogue | Reproducibility and immutability tests; generator performs no inference |
| A6 | Mandatory benchmark execution boundary and policy integration | A0/A2/A5; processor transaction contract | Route coverage; fail-before-inference; cross-process/concurrency and fault-injection tests; restoration evidence |
| A7 | Deterministic runner, attempt/stage evidence and recovery inspection | A5/A6; versioned run schema | Retry/resume identity tests; append-only evidence; interruption/failure recovery |
| A8 | RAG workspace slice | A0/A2 resource/lifecycle contracts; OPEN-10 disposition | Read-only source tests; index rebuild/resume tests; provenance checks; measured resource preflight |
| A9 | Cross-workspace diagnostics/evidence and release acceptance | A1–A8 | Independent QC matrix; target verification gates; user-visible recovery and incomplete states |

RPG, full event memory, general adaptive controller, certification registry and optional integrations remain later-stage architectural destinations unless PM changes scope.

---

## 7. Open decisions and owner/PM consultation queue

| Decision | Engineering responsibility | Authority |
|---|---|---|
| OPEN-01 processor percentage range and 100% semantics | Show compatibility options and required tests; do not alter existing 20–99 validation. | Owner/PM |
| OPEN-02/03 RPG checkpoint details and unambiguous session-end interaction | Identify technical options and safety constraints after RPG stage design. | Owner, consolidated by PM |
| OPEN-04/05 adaptive-controller activation and drift thresholds | Recommend only after R1 fixed-route evidence and representative tests. | Owner/PM, QC review |
| OPEN-06 dedicated drift-monitor/controller model | Assess only if measured workload requires it. | PM/Owner |
| OPEN-07 capability qualification/review policy | Define technical data requirements and independent review hooks. | PM/Benchmark/QC |
| OPEN-08 memory schema, retention, export and deletion | Define architectural implications; do not choose privacy policy. | Owner/PM |
| OPEN-09 UI technology | Keep logical workspace contracts independent; compare terminal/desktop/local web/hybrid feasibility. | PM/Engineering |
| OPEN-10 RAG R1 breadth | Map operation-by-operation dependencies and evidence; recommend verified subset. | PM |
| OPEN-11 direct Qwen qualification | Preserve direct access as a separate route; distinguish technical and semantic qualification. | PM/Benchmark/QC |
| OPEN-13 data-at-rest protection and secure deletion | Present threat-model and platform options, not an unreviewed security promise. | Owner/Engineering |
| OPEN-14 evidence ingestion and retention | Separate operational metadata from content retention and consent. | Owner/PM |

---

## 8. QC acceptance strategy

QC should receive traceability and testability, not just a narrative that the architecture “looks complete”. The final package should map each accepted requirement to:

- architecture component/service and contract;
- exact current source path/ref/blob identity, or explicitly unknown/no implementation;
- evidence maturity (repository, static, synthetic, CI, package, target, runtime, semantic);
- dependency and data/authority boundary;
- deterministic test or integration/failure-injection test;
- target verification requirement, if source/CI is insufficient;
- independent semantic review requirement, if deterministic tests cannot decide correctness.

Minimum cross-cutting acceptance concerns:

1. No workspace or module can bypass shared policies.
2. No model output or retrieved text can grant permissions or commit authoritative state.
3. No planned job is treated as an attempt or actual execution.
4. No retry overwrites original attempt evidence.
5. No incomplete/truncated output is presented as a successful deliverable.
6. No runtime process is stopped without verified ownership.
7. No RAG index maintenance modifies original source libraries.
8. No mandatory instruction or provenance is silently lost during context assembly.
9. No processor policy starts inference before acquisition/apply/readback verification.
10. No unresolved restoration conflict permits another benchmark run.
11. No unqualified model is silently promoted into automatic routing.
12. UI accurately distinguishes functional, setup-required, blocked, unavailable, deferred and qualification states.

---

## 9. Work status

| Work item | Status | Current result / next action |
|---|---|---|
| Verify accepted Design v0.1 source | DONE+VERIFIED | Exact Library artifact materialized; SHA-256 matches PM acceptance. |
| Verify PM controlling order and supplementary memory input | DONE+VERIFIED | Exact branch blobs fetched and reviewed. |
| Verify current launcher/module architecture on main | DONE+VERIFIED at repository level | Discovery/menu, eight discoverable modules, Qwen4 non-module script and cross-module calls inspected; no target-install inference. |
| Review processor-policy ordering | PARTIAL | Same-workspace helper acquires lock before baseline reads; Design sequence needs correction; cross-workspace/concurrency coverage open. |
| Identify universal benchmark-boundary gap | CONFIRMED at inspected source level | Standalone and ExecutionCampaign paths show optional/conditional acquisition; complete route inventory still required. |
| Normalize all capability roadmap rows | IN PROGRESS | Initial normalization recommendations in §5; must cross-check full table and PM staged scope. |
| Full capability ↔ requirement ↔ component ↔ source/evidence ↔ QC test crosswalk | NOT STARTED / IN PROGRESS | Build from stable capability and requirement IDs; mark unknowns explicitly. |
| Shared service contracts and schemas | NOT STARTED | Define after capability responsibilities and authority boundaries are reconciled. |
| R1/end-state component architecture and dependency graph | IN PROGRESS | Initial layering and package sequence in §§4 and 6. |
| Full independent QC acceptance matrix | NOT STARTED | Expand requirement-level tests after contract drafts. |
| Executioner implementation handoffs | NOT READY | Candidate packages only; no package becomes executable without architecture review, QC review and a separate PM order. |

### Next Engineering actions

1. Complete the capability/requirement crosswalk and validate every roadmap status.
2. Inspect the specific service/module sources needed to prove callers, dependencies and exact current contracts.
3. Draft shared service contracts and the R1/end-state architecture.
4. Complete the benchmark boundary route inventory and processor concurrency analysis.
5. Produce the dependency-ordered Executioner package specifications with independent QC acceptance criteria.

---

## 10. Provenance and update discipline

- This slate is Engineering-owned. PM and Executioner records remain untouched.
- Update it when architecture findings, source identities, decisions, risks, package readiness or QC/PM dispositions materially change.
- For source claims, record repository, branch/ref, blob SHA and verification level.
- Mark facts as confirmed, user-reported, inferred, proposed, blocked or unknown.
- Keep architecture documentation on this dedicated branch. Do not merge it or any implementation branch.
- A package is handoff-ready only when scope, inputs, exact source baseline, dependencies, outputs, negative/failure behaviour, rollback/recovery and QC acceptance are explicit.
- A handoff-ready package is still not authorized until PM issues its own controlling implementation order.
