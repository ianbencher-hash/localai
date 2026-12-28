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
- Tools (visible R1 label; stable workspace identity: Other)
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
- `CalculationVerifier/run.ps1` is a deterministic verification capability. It is better treated as a shared workflow/tool service and a diagnostic action in Tools (stable workspace identity Other) rather than as a primary workspace.
- `StandaloneBenchmarks/run.ps1` is a substantial user-facing workbench with queue construction, job selection, execution, cooldown, recovery and diagnostics. It belongs under the benchmark capability area in Tools (stable workspace identity Other) and must converge on the shared benchmark execution boundary.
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
| RPG Mode | Stateful GM/session experience. | Workspace destination reserved; full RPG capability is planned for a Later release stage. Do not make it look implemented prematurely. |
| RAG Search | Independent source search, inspection and verified preparation/index actions. | Workspace shell required; breadth depends on OPEN-10 and verified target evidence. |
| Tools (workspaceId=Other) | Benchmark campaign building/inspection, diagnostics, asset verification and supporting utilities. | Purpose-grouped tools, not a second flat script menu. |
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
| CAP-RPG-01 through CAP-RPG-04 | Later release | Later release | Staged RPG destination after R1; not part of the first usable slice. |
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


## 11. Deeper architecture findings: validation integration and service boundaries

### 11.1 Open PR #16 is a validation candidate, not the final user experience

PR #16 is open, non-draft and unmerged at observed head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`. Its body states the validation package is not final consolidated delivery; Phase 4 menu decluttering and the next benchmark batch are deferred. Do not treat it as final UI architecture or as target-installed evidence.

At this PR ref, `LocalAI/Launcher/Modules` contains 13 directories:

`BenchmarkCampaigns`, `CalculationVerifier`, `ChatEnvironment`, `ExecutionCampaign`, `KoboldCpp`, `PipelineRunner`, `Qwen35Inference`, `Qwen4PleInference`, `RAGEmbedding`, `RAGLibrary`, `RuntimeManager`, `StandaloneBenchmarks`, `TaskScaleDrift`.

These are source directories, not 13 user workspaces. The Execution Campaign menu alone contains 29 numbered operations, including status, Qwen pilot/release, legacy benchmark, review, resume, component pilot, distillation, Kestrel and speculative-lane actions. That is a useful advanced operations surface for implementation and diagnostics, but not an appropriate primary navigation tree. Benchmark Campaigns is itself a 21-line wrapper around PipelineRunner's `-CampaignOnly` entrypoint.

**Recommendation:** treat these existing menus as legacy/advanced command surfaces to be decomposed into workspace-level capabilities and contextual actions. Do not remove their underlying lifecycle, review, release, evidence or recovery operations. A redesigned interface should provide a smaller task-first journey, progressive disclosure, visible status and recovery, with the old engines hidden behind typed application services.

### 11.2 Operational readiness needs dependency and capability checks

The launcher currently declares an item Ready when its module entry file and manifest-listed paths exist. That does not prove configuration validity, runtime health, service ownership, model/asset identity, policy recovery state, index completeness or qualification status.

Concrete counterexample: ChatEnvironment's current `module.json` has an empty `RequiredPaths` array, yet `ChatEnvironment/run.ps1` immediately requires `Config/Launcher.json` and later requires the configured Open WebUI Python executable. It then starts KoboldCpp through its module and runs an independent Open WebUI service manager. The launcher can therefore present a module as Ready without validating these operational prerequisites.

**Recommendation:** keep manifest/path discovery for packaging, but put application availability behind a separate capability-readiness contract. Each capability declares its required services, configuration validators, resource checks, assets and health probes, plus whether a failed prerequisite is recoverable interactively. Do not call a capability Available merely because files exist. Readiness must be non-destructive: it must not start/unload models, rebuild indexes or mutate power settings as a side effect of opening a workspace.

Suggested separate dimensions:

- `RoadmapStatus`: First release / Later release / Deferred / Future possibility.
- `Disposition`: Retain as-is / Retain and integrate differently / Redesign / Replace / Archive / New capability.
- `Availability`: Available / Needs setup / Blocked / Unavailable (final vocabulary subject to Design/PM).
- `QualificationState`: Unassessed / Static / Synthetic / CI / Package / Target / Runtime / Semantic / Qualified / Held (final state machine subject to QC/PM).

These dimensions must not collapse into one "Ready" property. For example, direct manual use may be available while automatic routing remains blocked by qualification.

### 11.3 Runtime lifecycle ownership is duplicated at the orchestration edge

Source refs inspected:

- Main `RuntimeManager/run.ps1`: blob `f779e33e215e78d660cfef96b22e46131c4a8734`.
- Main `ChatEnvironment/run.ps1`: blob `eecf6ae01153a0b367dc4e9ab8702336c6a604b3`.
- PR #16 `PipelineRunner/run.ps1`: blob `fbba9dbefec2f4ddc9751efb11bd009d60e170cf`.
- PR #16 `ExecutionCampaign/run.ps1`: blob `0c2c75f90efc87261d94c8e5a5f4aef262897d4f`.

RuntimeManager already implements valuable ownership checks: launcher state, exact executable, model path, process command line, parent/child process identity and port ownership; it refuses to stop unknown/manually managed processes. That should become the singular authority for KoboldCpp lifecycle operations.

ChatEnvironment separately checks/starts KoboldCpp through the KoboldCpp module and owns Open WebUI start/health/stop. This creates a duplicated top-level lifecycle path. Recommended ownership split:

- Runtime service owns model-server start, switch, unload, stop, identity and verified recovery.
- Open WebUI adapter owns the distinct Open WebUI process lifecycle.
- Chat workspace orchestrates those services and presents their combined state; it does not independently implement KoboldCpp process ownership.
- Other workflows call the same runtime service and never kill by port alone.

Do not assume all runtime variants are KoboldCpp. The model/runtime catalogue must retain distinct runtime adapters for Qwen/RustingStrata and other engines rather than route them through KoboldCpp Manager.

### 11.4 Chat, fixed-workflow and retrieval surfaces are entangled

PR #16 `PipelineRunner/run.ps1` contains parameters for interactive pipeline operation and noninteractive benchmark-campaign operation. The same module also owns direct single-request generation, fixed pipeline execution, profile/preset editing, context diagnostics, failure review and benchmark review export.

The PipelineRunner source also contains the RAG retrieval implementation as a private function rather than a separately callable shared service. It correctly gates retrieval on a pipeline declaration, requires a stage to consume `{{retrieved_evidence}}`, verifies the packet/query/model fingerprint/source/chunk provenance, and marks retrieved text as relevance-ranked evidence rather than instructions. But it also controls a resource-impacting lifecycle sequence: verify existing indexes and local BGE assets, stop a verified LocalAI-managed KoboldCpp process for RAM headroom, launch BGE-M3 hybrid search, create a retrieval packet, then allow the pipeline to continue.

**Recommendation:** separate service ownership from invocation:
- `RetrievalService` owns read-only corpus discovery, index status, hybrid retrieval, filters, provenance and immutable retrieval packets.
- `ContextMaterializer` requests specific retrieval evidence under a workflow-declared retrieval contract and includes it in exact prompt budgeting.
- `WorkflowOrchestrator` sequences model stages and consumes service outputs.
- AI Assistant direct chat can remain direct and local without mandatory RAG or a pipeline.
- RAG Search invokes the same RetrievalService independently of pipeline execution.
- Any model/runtime unload needed to free memory is an explicit resource/lifecycle operation with owner approval/consent and visible effect; it must not happen invisibly as a side effect of a generic search action.

This preserves the useful RAG work without making the RAG engine a PipelineRunner subroutine or forcing every chat through the RAG stack.

### 11.5 Current RAG source and derived-data boundary is a valuable foundation

Exact main source identities:

- `Launcher/Engine/RAG/LibraryPrep.ps1`: `91c5b7f6a7c72088a9a98d69ff97bbe5022221b0`.
- `Launcher/Engine/RAG/EmbeddingIndex.py`: `1780406b500b32f799029c732057d8c5e577e699`.
- `Config/RAG/RAGConfig.json`: `7655393a0cf84ab3bbed9cdad667ccf1881617db`.
- `Config/RAG/EmbeddingIndex.json`: `120aadb51226c38246b14502d1409d5bc3511e6c`.
- `Documentation/RAG_LIBRARY_PREPARATION_v0.6.1.txt`: `cedb7712850fe4daa07d4f85600ebacceeeea7c0`.
- `Documentation/RAG_EMBEDDING_INDEX_v0.7.1.txt`: `9774198d0fb7511f0b91e3c7d86ac21cd8ebca19`.
- `Documentation/RAG_HYBRID_RETRIEVAL_v0.7.2.txt`: `d8ebe5480f68d6a8998df5f810daa1b9149c8c62`.

Confirmed design in code:
- Source registry entries must be marked read-only; configured source paths are restricted to allowed roots.
- Original corpus is scanned as read-only input. Inventories, prepared documents and chunks are generated under the separate `_LocalAI` working folder.
- Reset operation guards against targeting the source root or a drive root and moves generated working data to a timestamped backup before rescanning.
- Embedding indexer checks local-only model assets, CPU-only operation, RAM headroom, free disk space, index directory containment, chunk integrity, embedding model fingerprint and vector dimension. It stores dense vectors plus metadata in SQLite and uses the configured lexical FTS5 path for hybrid search.
- Pipeline retrieval requires the lexical index to be marked complete, validates exact query identity and model fingerprint, and requires provenance fields for each passage.
- Retrieval is task-declared by pipeline settings and consumer placeholder, not universal auto-retrieval.

Risks/unknowns:
- Current `RAGConfig.json` contains historical description/status fields saying embedding and retrieval are not yet activated, while the separate newer `EmbeddingIndex.json`, engine and documentation describe later dense/hybrid functionality. Configuration authority and status should be normalized; stale descriptive status text must not drive actual availability.
- Main `Launcher.json` still records `RagRoot=C:\\RAG` plus an instruction to change it after migration. This is repository config only, not a verified target value. No current target or `E:\\RAG` state was inspected or altered.
- Main has no tracked `Config/Compute/ResourcePolicy.json` at this path, though `ResourcePolicy.py` loads it when present and falls back safely otherwise. It is unknown whether the target has a user-local override. The fallback is not evidence of effective target settings.
- The current RAG configuration defers PDF/DOCX/XLSX/PPTX/ZIP/GZ/ZIM and structured JSON adapters. R1 breadth is subject to PM OPEN-10; do not silently promise broad document ingestion.
- `EmbeddingIndex.json` contains a historical per-tool `TorchThreads=6`, while the script deliberately overrides stale per-tool values with ResourcePolicy. This is another example of duplicated/stale settings metadata.

**Recommendation:** retain the read-only-source/derived-index separation. Consolidate the lifecycle and contracts, not the source corpus. Treat reset/rebuild as a destructive maintenance capability with explicit preview, backup and confirmation.

### 11.6 Context handoff implementation exists, but not as one memory service

The source tree does not contain a `ContextHandoffManager.ps1` at the path suggested by the v0.9.1 package title. The note `LocalAI/CONTEXT_HANDOFF_MANAGER_v0.9.1.txt` (blob `a46eb30a72c016fdfac992737f4b950dda840fdb`) describes a corrected package. The operative tokenizer, context-budget and stage-handoff helpers are integrated into `PipelineEngine.ps1` and PipelineRunner.

This is a useful request-context foundation, not a persistent event/archive memory subsystem and not the proposed adaptive memory coordinator. Preserve the distinction:
- immutable source/session memory service (future owner and schema unresolved);
- request-scoped selection and exact render-budget materialization;
- controller policy that may request/review the context operation;
- verified resource/model-runtime inputs;
- optional disposable runtime cache, separately justified.

No new memory store or cache is authorized or necessary merely to implement the coordinator architecture.

### 11.7 Configuration is fragmented across different authority scopes

Observed sources span `Config/Launcher.json`, per-model launch profiles, generation profiles, pipeline definitions, RAG config/index config, ExecutionCampaign manifest, TaskScaleDrift execution policy and interactive Standalone benchmark prompts. The sources correctly encode some different settings classes, but there is not yet a unified effective-setting/resolution contract. A concrete defect is the validation-candidate ExecutionCampaign legacy phase hard-coding 80% while the manifest also declares `ProcessorMaximumPerformanceCeilingPercent`.

**Recommendation:** do not create one giant settings JSON. Define a typed settings catalogue with:
- one authoritative owner/scope per setting;
- profile inheritance/precedence and explicit overrides;
- schema version and validation;
- effective value visible to users;
- immutability/freeze boundary for campaign/run settings;
- policy revision and hash carried into run evidence;
- migration/rollback rules.
Keep launch configuration (engine/backend/context/resources), generation configuration (sampler/reasoning/output), workflow configuration, user preferences and benchmark execution policy as separate typed domains.

### 11.8 Task Scale/Drift policy classification is unresolved

PR #16 `TaskScaleDrift/run.ps1` is a separate qualification-style model-generation harness: task-size ladder, multi-turn RPG drift sequence and RPG refusal-calibration cases. It owns checkpointed records, uses RuntimeManager and shared thermal pacing, and runs model inference directly. Its `ExecutionPolicy.json` specifies serial execution and token safety but does not contain or invoke the mandatory processor ceiling.

Engineering recommends deciding this by execution class rather than module name:
- ordinary user chat/RPG turns are not benchmark runs and must not acquire the benchmark-only processor policy;
- a formal task-size/drift/refusal qualification run that generates model output and produces benchmark evidence should likely be classified as benchmark/qualification execution and use the same boundary;
- deterministic synthetic controller fixtures do not need the OS cap if they make zero model-generation calls, though their orchestration/evidence still uses the campaign runner.
This needs PM/owner confirmation and QC acceptance before implementation. Do not silently introduce an exception or widen policy into ordinary chat/RPG.

---

## 12. Updated implementation architecture recommendation

The source review supports a thin but explicit **Capability Facade + Shared Service Layer**.

### 12.1 Capability facade

The UI should ask the capability catalogue for a workspace action and receive:
- stable capability ID and workspace ID;
- roadmap and disposition;
- operational availability plus user-facing reason;
- setup requirements and safe next action;
- required service contracts and exact minimum versions;
- qualification/evidence state;
- permitted invocation type and whether confirmation is needed;
- operation/run/session identity returned by the service.

The UI must not enumerate all module directories as the menu and directly invoke arbitrary `run.ps1` entrypoints. Legacy module discovery may remain as an internal packaging/integration mechanism, not the user-facing navigation authority.

### 12.2 Shared service ownership

| Service | Single responsibility | Existing foundations / ownership issue |
|---|---|---|
| Model Catalog / Qualification | Exact model/runtime/profile/sidecar identity and distinct technical/semantic qualification state. | Model registry and profile files exist, but are distributed. Qwen/RustingStrata remains separate from KoboldCpp. |
| Runtime Lifecycle | Own start/switch/unload/stop/recovery; verify exact process/runtime/API identity. | Reuse RuntimeManager safety checks for KoboldCpp; add separate runtime adapters, never force all backends through one supervisor. |
| Configuration Resolver | Validate typed settings, resolve effective values and freeze run snapshots. | Current Config domains exist but have inconsistent scopes and duplicated values. |
| Session / Conversation Identity | Preserve origin conversation and user-turn identity, workflow/run link and return final deliverable to origin. | Source supports run records, but product-wide origin conversation identity contract still needs specification. |
| Direct Chat | One conversational home using current configured model/profile, independent of workflow/RAG. | ChatEnvironment/Open WebUI and PipelineRunner direct request paths are currently separate surfaces. |
| Workflow Orchestrator | Execute fixed typed workflows and stage handoffs with declared contracts. | PipelineEngine and PipelineRunner have useful mechanics; separate routing, context and evidence responsibilities. |
| Retrieval | Search read-only corpus, return provenance-linked result packet. | RAG engine exists, but hybrid retrieval is embedded within PipelineRunner. |
| Context Materializer | Assemble a request-scoped, authority-aware, traceable prompt packet with exact tokenizer budgeting. | PipelineEngine context/tokenizer helpers are a starting point; no persistent memory service implied. |
| Validation | Deterministic structural/output validation and task-specific validators. | PipelineOutputValidator, CalculationVerifier and task validators. |
| Benchmark Generator | Create immutable seeded manifests; never call inference. | ExecutionCampaign manifest/job generation exists. |
| Benchmark Execution Boundary | One lease/transaction for all benchmark/qualification generation routes; apply benchmark-only policy, cancellation/restore/recovery. | Current standalone/ExecutionCampaign wrappers each acquire processor policy differently or skip it. |
| Deterministic Runner | Execute only approved manifest/attempt identity; append evidence/checkpoints. | Standalone and ExecutionCampaign engines have useful pieces but different ledgers/entry points. |
| Evidence / Recovery | Append-only source, run, attempt, stage, error and policy evidence; recovery blocks when uncertain. | Multiple log and record domains; preserve exact run state and 72-job campaign. |

### 12.3 Suggested UI interaction hierarchy independent of UI technology

- **AI Assistant:** primary direct chat; model selection with clear availability/qualification; explicit fixed workflow launch; final output returns to original user conversation.
- **RPG Mode:** later-stage RPG session, save/checkpoint/continuity and explicit out-of-character controls; honest unavailable/deferred presentation until delivered.
- **RAG Search:** browse collections, query/read results, preview/prepare/index/status/repair as explicit actions. Read-only source boundaries and derived index location are always visible.
- **Tools (stable workspace identity Other):** benchmark campaigns, task/model qualification, asset inspection, diagnostics, evidence/recovery, maintenance. Campaign-specific review/release/run actions appear only within their selected campaign.
- **Settings:** effective configuration, separate launch/generation/workflow/resource/benchmark policy domains, profiles, status and version history.

This is a logical information architecture, not a UI-technology decision. OPEN-09 remains owner/PM-reserved.

### 12.4 Design principle for dead-end prevention

A displayed action must resolve to one of:
1. Execute now: validated prerequisites, user-authorized action, typed service contract.
2. Prepare/setup: explicit prerequisite and a safe supported repair/setup step.
3. Blocked: exact blocking condition, preserve state, no hidden fallback.
4. Deferred/unavailable: clear roadmap state and no misleading clickable route.

No action should merely open another large module menu with no relationship to the originating task. Readiness checks should be side-effect-free. If a capability cannot proceed, its recovery route must be explicit and state-preserving.

---

## 13. New risks and decision points for PM/QC

| ID | Finding / question | Engineering recommendation | Required disposition |
|---|---|---|---|
| ENG-UI-01 | Launcher Ready is based on file presence; ChatEnvironment has no declared RequiredPaths but has runtime dependencies. | Separate operational capability readiness from package/file discovery. | Architecture + QC |
| ENG-RUN-01 | ChatEnvironment and RuntimeManager overlap in KoboldCpp lifecycle ownership. | RuntimeManager/successor single lifecycle owner; ChatEnvironment orchestrator only. | Architecture + QC |
| ENG-RAG-01 | Retrieval is private to PipelineRunner despite also being a standalone RAG workspace responsibility. | Extract a shared RetrievalService contract; reuse same engine from RAG UI and workflows. | Architecture + QC; PM R1 breadth |
| ENG-BEN-01 | Standalone and ExecutionCampaign have conditional/optional benchmark-policy application; manifest can disagree with hard-coded path. | Mandatory single boundary for every generation-producing benchmark/qualification path. | PM/owner classification + QC |
| ENG-BEN-02 | Processor helper cannot restore an unaffected side when the other AC/DC side has third-party value. Existing test asserts the weaker behaviour. | Side-independent restore attempts; unresolved-side journal; independent fault-injection cases. | Implementation package + QC |
| ENG-BEN-03 | Lock scope is per workspace, while Windows power plan is shared for the user/machine. | Decide supported concurrent workspace model; if multi-root allowed, use a machine/user-scoped synchronization mechanism. | PM/owner and technical review |
| ENG-SET-01 | Effective settings are scattered; campaign 80% duplicated and hard-coded in one path. | Typed settings registry/resolver and immutable policy snapshots. | Architecture + PM/owner on settings scope |
| ENG-MEM-01 | Context assembly helpers exist; no matching persistent Adaptive Memory subsystem. | Treat proposed Memory Broker as coordinating capability over service interfaces, not one new memory database. | Design/QC review; OPEN-08 owner |
| ENG-QUAL-01 | TaskScaleDrift model-generation tests lack the mandatory processor ceiling. | Classify by execution kind; formal qualification generations likely enter benchmark boundary; ordinary chat/RPG do not. | PM/owner + QC |
| ENG-UI-02 | PR #16 has 13 module folders and a 29-option ExecutionCampaign menu. | Keep module tree behind five user workspaces and contextual actions. | Design + PM; PR16 explicitly defers menu declutter |



---

## 14. 2026-12-27 PM / Design / QC consolidation and architecture deliverables (historical snapshot; superseded by §16)

The ordered PM, Design, QC and owner consultation has been incorporated. PM Decision 2026-12-27-04 was fetched and treated as controlling for qualification classification, host concurrency and P6-A/P6-B dependency.

### 14.1 Clarifications now fixed in the Engineering architecture

1. The accepted Design v0.1 ordering sentence is wrong; the existing processor helper's same-workspace ordering is correct. Preserve acquire-lock-before-final-baseline-read and durable-journal-before-first-setting-write. Do not regress the helper to a baseline-read-before-lock sequence.
2. The processor helper's current per-workspace lock and journal do not satisfy PM's host-wide root/process/session scope.
3. AC and DC restoration must be independent. An external conflict on one field must not suppress a safe restore attempt on the unaffected field. Keep a durable per-side result and unresolved blocker.
4. All model-generation runs producing formal task, drift, refusal, technical or semantic qualification evidence are benchmark-class regardless of workspace/module/entry point. Ordinary chat/RPG turns are not. Deterministic synthetic tests with zero model-generation calls are not.
5. LocalAI supports one generation operation at a time and at most one benchmark processor-policy lease per physical Windows host across LocalAI roots, processes and interactive sessions. Ordinary generation is blocked while a benchmark policy lease is active or unresolved, but ordinary generation never applies benchmark power settings.
6. A root-local lock, process-local Boolean or PowerShell-only wrapper cannot prove this invariant if another supported client (notably Open WebUI/direct runtime traffic) reaches a generation endpoint independently. A common host generation-admission path is required.
7. Cross-SID takeover/recovery is not invented. A different SID fails closed unless PM/owner explicitly authorizes a separate recovery authority. PID alone is insufficient; identity includes owner SID and process creation identity.
8. Windows external actors can still race a power-setting write. The design must state this residual limitation, detect and record conflicts where possible, preserve third-party values and avoid claims of atomic compare-and-swap.
9. The 80% default and 20–99 range remain unchanged. No 100% semantics, target power changes or implementation authorization.

### 14.2 Four architecture artifacts authored

The following documentation-only deliverables are on this Engineering branch:

| Deliverable | Path | Document ID | Commit |
|---|---|---|---|
| Atomic capability crosswalk and normalized roadmap | Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md | LOCALAI-ENG-CROSSWALK-001 v0.1.0 | a05dcf629acae09b17859f330ab8c09e81a91f7f |
| Benchmark/formal qualification route inventory | Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md | LOCALAI-ENG-ROUTES-001 v0.1.0 | c2fc26ec76b1e1333674a0f92034d28ee8582ee7 |
| Host generation/processor coordination ADR | Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md | ADR-ENG-001 v0.1.0 | aa41734ee59f3e078c0ed0b3323102fe54ab7726 |
| P6-A/P6-B implementation package specifications | Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md | LOCALAI-ENG-P6-SPECS-001 v0.1.0 | 196ecfa3ad282c2ba8853f4fd3409066ca207723 |

The crosswalk preserves 46 Design capability IDs and maps all 70 requirement IDs to owning components and proposed QC acceptance IDs. It separates implementation, operational availability, permission, qualification, use eligibility, roadmap status and functional disposition. User-facing state is derived from those records rather than collapsed into one Ready label. PM Decision 05 now ratifies Tools as the visible R1 label while preserving Other as the stable workspace identity.

The route inventory identifies 16 benchmark/formal-qualification route families, six interactive route families and six no-generation route families. It records route-specific policy gaps and identity/acceptance needs. The bounded PR #16 source-tree scan is complete for 58 PowerShell/Python/batch code files under LocalAI/Launcher, LocalAI/Tools and LocalAI/Start_* at commit 83e9dcbe8155a8b91d1af60bc308428c88c38c61. It enumerates the shared PipelineEngine/ExecutionCampaign/TaskScale transports, the separate RustingStrata/Qwen4 HTTP transports and the process-based inference benchmark launchers. Qwen35Inference's 25 menu actions have also been mapped individually, separating formal smoke and inference benchmark actions from no-generation preflight/download/build/status/start-with-reused-smoke/recovery actions. This is a source-set static scan, not an AST/control-flow proof, target-local scan or external application inspection; arbitrary user scripts are not claimed as supported LocalAI routes.

ADR-ENG-001 recommends a host-wide Global namespace Mutex with explicit restrictive DACL plus protected durable journal as the initial design direction, subject to Windows PowerShell 5.1/.NET Framework API proof and QC challenge. It distinguishes machine-wide LocalAI arbitration from Windows' current-user power-scheme API scope. The HGC uses short InteractiveRequest leases and exclusive BenchmarkSession leases.

P6-A owns HGC/processor transaction and recovery. P6-B owns formal benchmark/qualification origin classification, universal route integration, immutable plan/attempt lineage and transport-level fail-before-inference proof. P6-B acceptance is explicitly conditional on independently verified P6-A.

### 14.3 Immediate review status and remaining gates

- Architecture artifacts are authored, proposed and not yet accepted by PM or QC.
- The initial Design and QC reviews apply only to the original PR #18 head. OM-ORD-003 now requires separate delta reviews after Engineering submits the corrected exact head; those review dispatches have not yet occurred.
- Design delta review must focus on Tools/Other, action-specific headline states, fail-fast Busy and prompt preservation, request identity/deduplication, and conditional Open WebUI presentation.
- QC delta review must independently recheck ARCH-01..ARCH-06, including canonical mapping-set equality, roadmap totals, actual-process-launch zero-start oracles, P6-A ACL/create-open/DACL/thread recovery, and Open WebUI's actual route/prevention gate.
- Repository static generation-transport scan and Qwen35Inference action mapping are complete for the stated PR #16 source candidate. The remaining integration gate is Open WebUI's external request path: prove HGC mediation or prevent the unsupported direct route, then QC must verify at the actual transport boundary.
- No source implementation, installer, config, test harness, campaign, runtime, inference, target power setting, user workspace or E:\RAG operation was performed. The prepared 72-job ExecutionCampaign remains untouched.

### 14.4 Next Engineering action

Submit the four artifacts as one documentation-only draft PR, request PM and QC architecture review, and route the targeted UX questions to Design. Reconcile comments into these Engineering-owned documents. Do not issue Executioner instructions or begin implementation until a new controlling PM order authorizes it.


## 15. 2026-12-27 bounded source-tree and Qwen35 route completion (source-scan snapshot retained; §16 updates its disposition)

- PR #16 candidate tree at 83e9dcbe8155a8b91d1af60bc308428c88c38c61 was complete (727 blobs; not truncated).
- Engineering fetched and scanned all 58 code files selected under LocalAI/Launcher, LocalAI/Tools and LocalAI/Start_* with PowerShell/Python/batch source extensions.
- Product generation/inference transports are catalogued as GT-01 through GT-09 in the route inventory and referenced from P6-B. They include the shared PipelineEngine completion endpoint, ExecutionCampaign direct Qwen endpoint, TaskScale completion utility, RustingStrata and Qwen4 runtime adapters, Qwen4 semantic pilot, Qwen35Inference external inference process, and RustingStrata CLI benchmark process.
- Qwen35Inference menu options 4, 12 and 22 perform three-request technical smoke qualification; options 6, 8, 15, 16, 21 and 25 execute model-inference benchmark workloads. Options 3, 11 and 18 are no-load preflights; option 19 reuses accepted smoke evidence and sends no new completion request. Download/build/status/log/stop/recovery actions do not generate.
- P6-B test matrix now separately checks inference/qualification actions and no-generation maintenance actions.
- Remaining source/architecture dependency: the installed Open WebUI application is external to this repository's selected code set. Its Python source and actual generation request path remain uninspected. Treat direct-runtime Open WebUI as unsupported/unavailable as a protected LocalAI route until actual HGC admission is proven or the supported product configuration prevents the direct path and QC verifies that prevention.
- The scan is not an AST/control-flow proof, target-local scan or proof against arbitrary user-created scripts. If new supported generation source files are added after the reviewed PR #16 candidate, route coverage must be refreshed against that source revision.


## 16. OM-ORD-003 correction cycle — PM Decision 2026-12-28-05

### 16.1 Authority and revision pins

PM Decision `PM-DECISION-2026-12-28-05` (blob `eb5e5a7505bacc54c0fc6a71695554af272b8c31`) directed the six architecture corrections and product-facing admission contracts. OM registered and dispatched the bounded documentation-only assignment as **OM-ORD-003**, Issue #5 comment `8133760771`. Engineering receipt was acknowledged at Issue #5 comment `8133800447`.

Authorized source was PR #18 branch `engineering-architecture-slate-2026-12-27` at `f0155615410534980c1d70ddd609df7511bfb6c6`, based on `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. Before editing, Engineering re-fetched all five pinned source blobs and verified exact matches. Corrections are documentation-only on the existing PR branch. The first correction commits updated the crosswalk, route inventory, P6 specifications and ADR. Follow-up consistency commits aligned P6's IR-01/Open WebUI and PM05 review-gate wording (`0b0eae04a9bd45cccfc33beee5b43c94c28b81ca`), replaced the obsolete MutexAcl helper reference with .NET Framework 4.8 API references (`b3a8b53d226a5c364a8f13e52751b56a482cde0d`), and explicitly covered UnauthorizedAccessException when an existing mutex requires the minimal OpenExisting path (`0924e6739b979fce4a472ba8998c124cfb506076`). No target or implementation activity occurred.

### 16.2 ARCH-01 — direct capability/requirement traceability

The accepted Design baseline remains unchanged: `LOCALAI-PRODUCT-GOALLINE-001 v0.1.0`, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`. Section 17 is the requirement source.

The crosswalk now defines a direct responsibility pair as a capability that materially owns/implements part of the requirement acceptance obligation; dependency or downstream consumption alone is not sufficient. The four explicit wildcard overlays are `GOV-001`, `GOV-003`, `GOV-004` and `NFR-005`; they are not expanded into atomic pairs. `GOV-002` is retained as a project-governance PM authorization gate, not a product capability relation.

Original mapping comparison, after excluding wildcard relations: 18 forward-only, 14 reverse-only actual CAP-ID pairs and 140 direct pairs in the overlap. QC's reported fifteenth reverse discrepancy is the GOV-002 governance marker. Ten forward-only pairs are retained, nine reverse-only pairs are added, and remaining disputed pairs are removed based on direct responsibility. The corrected forward and reverse registers are derived from the same **159-pair canonical set**. The reproducible check requires exact set equality, 159 unique links, all 65 non-wildcard/non-governance product requirements mapped, 46 capability rows and 70 requirement rows. The Crosswalk §10 records every disputed pair and rationale.

### 16.3 ARCH-02 — roadmap and workspace normalization

CAP-RPG-01 through CAP-RPG-04 are **Later release**, all outside R1. Normalized capability totals are verified as **29 First release / 10 Later release / 5 Deferred / 2 Future possibility**, 46 total.

Visible workspace label **Tools** is ratified; stable persisted identity remains **Other**. This is a display alias only and does not amend accepted Design v0.1 or create a sixth workspace.

### 16.4 ARCH-03 and ARCH-04 — P6 process boundary and host coordinator security

P6-B now specifies a typed `DispatchBenchmarkProcess` operation for process-inference workloads. It binds immutable campaign/qualification plan and unit/attempt identity, workload type, executable path/hash/build, exact argument vector/hash, working directory, sanitized environment identity, runtime/model/profile envelope, frozen policy and verified P6-A `BenchmarkSession` lease. The actual process-start factory is instrumented; positive evidence records PolicyVerified before ProcessStart and ProcessExecutionId/PID plus creation identity/StartTimeUtc, exit, stdout/stderr and output digests. Negative tests assert `ProcessStartCount == 0` at the actual process creation boundary for Busy, coordinator/SID/journal/policy/recovery/identity/preflight failures. HTTP routes separately assert `GenerationDispatchCount == 0` at the HTTP generation transport. GT-08 and GT-09 have separate positive and negative process-launch test contracts.

P6-A now distinguishes new Global Mutex creation from an existing-object open. It specifies native .NET Framework 4.8 / Windows PowerShell 5.1 APIs, explicit pre-enrolled owner SID, restrictive DACL construction and readback, actual existing-object DACL verification with required rights, protected ProgramData directory owner/ACL/inheritance/reparse checks, synchronous same-ManagedThreadId acquire/release and AbandonedMutexException handling. Foreign-SID takeover and per-workspace fallback remain forbidden. These are future acceptance specifications; no runtime test or real power transaction has been executed.

### 16.5 ARCH-05 and ARCH-06 — Open WebUI and Qwen route wording

Open WebUI's external application source and actual generation request path are not inspected or proven HGC-mediated. Direct-runtime Open WebUI is therefore described as unsupported/unavailable as a protected LocalAI route until actual request-level admission is demonstrated or the direct route is prevented in the supported product configuration and QC verifies prevention. Process startup, wrapper and pre-check are not proof. First-class direct chat in the LocalAI AI Assistant remains supported through common `InteractiveRequest` admission.

Route Inventory §10.4 no longer claims Qwen35Inference action classification is outstanding. The 25-option Qwen35Inference action map in §10.5 is preserved; its static/no-generation and model-inference process actions remain distinguished. Source-scan limitations (no Windows AST proof, no arbitrary scripts/third-party clients, no target-local scan and no external Open WebUI source inspection) remain explicit.

### 16.6 PM-ratified product interaction contract

- Maintain separate implementation, availability, permission, qualification, use eligibility, roadmap and functional disposition data. Do not use a universal `Ready` authority.
- Derive headline state per action. Permission denial, unknown/failed state and durable recovery Blocked take precedence over Busy; Busy is transient; Disabled, Unavailable/deferred, Setup required, Manual use only and Available remain distinct outcomes.
- R1 Busy rejects before generation/process dispatch, preserves the exact unsent prompt payload/hash and requires explicit user retry. There is no hidden queue or automatic retry.
- `RequestId` persists across explicit retry of the same payload; `AdmissionAttemptId` is unique per admission attempt; `DispatchId` exists only after admission and is recorded at actual handoff. Same-request duplicate submission reconciles the original result. A possibly-started dispatch with lost result becomes `OutcomeUnknown`; it is reconciled by the same DispatchId and never blindly resent.
- These are architecture contracts only; document edits do not establish implementation or independent test success.

### 16.7 Corrected Engineering artifact identities

| Artifact | Path | Previous pinned blob | Corrected blob |
|---|---|---|---|
| Capability crosswalk / roadmap | `Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `e0a9df10096266450efb2942f20b19178bfb3d88` | `fdd77fca2a226c143161a19843e7ce65c099d6c5` |
| Qualification route inventory | `Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `e832fc6ee0f674d38c7b78d7e522538a7afce50c` | `9b6af7426f4e588f1a552e8a464f63d3c0a9dff8` |
| Host generation / processor policy ADR | `Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `82cb0da906178ae9e09566122d89a76d6b3a24e5` | `2d5d3bde2d49555c451301c23679ffae53d641bd` |
| P6-A / P6-B specifications | `Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `c23f6fbf9838c3fdf280560ffceab2654fd08387` | `0bf1e9e27ba4996f3200d3dd12e0ab618c686030` |
| Engineering rolling slate | `Projects/LocalAI_MainProject/ENGINEERING_ROLLING_SLATE.md` | `b82c47c1e7a47b59d00ac08a8f59aadfcb4a336c` | Resolved externally from the containing Git tree; do not embed this document's own content-derived blob SHA. PR/OM/PM revision pins are the external identity record. |

### 16.8 Historical correction-cycle snapshot — OM-ORD-003 (superseded by §§17–18)

This subsection is a historical snapshot of the OM-ORD-003 cycle and must not be read as the current handoff. That correction cycle completed at PR #18 head `be212e8d5d3183755f76da70a6f77037dbafb50c`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. Engineering submitted the five-document correction; OM pinned it; OM-TRACK-005 / OM-TRACK-006 dispatched separate Design and QC delta reviews; both reports were delivered against that exact head (Design: Issue #5 comment `8134322632`; QC: Issue #5 comment `8134378424`). PM Decision 06 and OM-ORD-006 followed as the next bounded correction. These submissions and reviews are complete historical facts, not pending work.

The subsequent PM06 correction and its Design/QC dispositions are recorded in §17. PM Decision 07 and the OM-ORD-009 cycle supersede this prior-cycle handoff and are recorded in §18. No wording in this historical section makes prior reviews current or reopens them.

The five-file/documentation-only boundary and all stop restrictions remain in force: no source-code, PowerShell/BAT, configuration, installer or test-harness changes; no P6 test execution or harness construction; no target/workstation or ProgramData/Mutex provisioning; no Windows power-setting operation; no process/runtime/model start or inspection; no API request, inference, qualification, benchmark, queue or campaign; no prepared 72-job campaign change; no RAG corpus/index or `E:\RAG` change; no state migration/reset; no merge/release; and no Executioner work.

## 17. OM-ORD-006 correction cycle — PM Decision 2026-12-28-06

### 17.1 Authority, review basis and exact source revision

PM Decision `PM-DECISION-2026-12-28-06` is controlling (document blob `a077a5326556dccee28199abb454f912d27cd1d5`). OM dispatched bounded Engineering correction order OM-ORD-006 at Issue #5 comment `8134482609`. Engineering acknowledged receipt at Issue #5 comment `8134528520` only after independently re-fetching and matching all source pins. No file was edited before that acknowledgement.

Authorized source revision:
- PR #18 branch: `engineering-architecture-slate-2026-12-27`.
- Starting head: `be212e8d5d3183755f76da70a6f77037dbafb50c`.
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`.
- PR state: open, draft, unmerged; exactly five Markdown files.
- Accepted Design baseline remains unchanged: `LOCALAI-PRODUCT-GOALLINE-001 v0.1.0`, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`.

Pinned starting artifact identities (the rolling-slate's own current blob identity is resolved externally and intentionally not embedded in this file):
- Crosswalk: `fdd77fca2a226c143161a19843e7ce65c099d6c5`.
- Route inventory: `9b6af7426f4e588f1a552e8a464f63d3c0a9dff8`.
- Host-generation ADR: `2d5d3bde2d49555c451301c23679ffae53d641bd`.
- P6-A/P6-B specification: `0bf1e9e27ba4996f3200d3dd12e0ab618c686030`.

### 17.2 Product-facing admission and request lifecycle

- Resolve the requested action in two stages. First decide intrinsic eligibility: permission; integrity/health and durable recovery; implementation/route support; disabled state; known setup prerequisites; and the exact manual-versus-automatic qualification/use eligibility. Only an otherwise executable generation action checks HGC host occupancy. Thus an active benchmark cannot mask a permission, support, setup, health or qualification condition.
- Busy means proven pre-dispatch rejection because the host lane is occupied. Tell the user the prompt was not sent, preserve the exact prompt/payload/hash, and permit explicit retry after release. Do not expose internal lease/campaign details or suggest unrelated non-generation work is blocked.
- A replay of the same RequestId + AdmissionAttemptId is idempotently reconciled and cannot dispatch again. An explicit user retry after a pre-dispatch rejection creates a new AdmissionAttemptId with the same RequestId and unchanged payload/hash. A changed payload requires a new RequestId.
- Busy has no DispatchId and must prove zero generation dispatches and zero process starts. HTTP DispatchId is created at actual HTTP transport entry. Process-workload DispatchId is committed by HGC at `ResumeAuthorizationCommitted` after verified prepared identity and before Broker API entry; it records one-use authorization only, not native API entry or resumption. Broker API entry, API return and actual unsuspension have separate evidence. A possibly-started handoff with lost outcome is OutcomeUnknown: reconcile the same DispatchId, tell the user not to resubmit while unresolved, and show no ordinary Retry action.
- Open WebUI application availability is distinct from the support status of its direct-runtime LocalAI integration. Do not mark the entire external application unavailable because its protected LocalAI route is unsupported/unverified. Do not imply the unsupported route is a protected LocalAI chat surface. Present **Open AI Assistant** as the supported direct single-model chat fallback through common HGC InteractiveRequest admission.

### 17.3 P6-A Mutex and owner enrollment

The ADR/P6 contract specifies a separate pre-enrolled owner record at `%ProgramData%\LocalAI\CoordinationEnrollment\v1\owner-enrollment.json`, protected by a distinct owner/DACL and read-only to the runtime owner SID. Ordinary LocalAI runtime cannot elect or rewrite owner enrollment; explicit provisioning is separate from mutex acquisition and journal writes.

The deterministic create/open flow first probes the exact fixed Global mutex name using only Synchronize/Modify/ReadPermissions. It distinguishes WaitHandleCannotBeOpenedException missing-name candidate from UnauthorizedAccessException access denial. Only the validated missing-name candidate proceeds to the secured Mutex constructor. createdNew=true requires actual owner/DACL readback. createdNew=false is a create/open race and must reopen with limited rights and inspect the real descriptor. The constructor's existing secured Mutex FullControl UnauthorizedAccessException also transitions only to limited-rights OpenExisting. Any denied limited-rights open, descriptor mismatch, collision, tamper or uncertain result fails closed without broader-right retry, ACL repair, acquisition, final baseline read, policy write or generation. P6A-T25/T26/T29 are expanded and P6A-T31 covers enrollment tamper/unauthorized write.

### 17.4 Broker-owned ProcessFactory, explicit handle inheritance and HGC/Broker recovery

HGC/P6-B remains sole admission, plan/policy validation, ProcessExecutionId/DispatchId correlation, attempt/outcome/retry and P6-A lease authority. Runtime/Process Broker alone constructs/invokes the normal native ProcessFactory and owns process/thread/Job control handles, process creation/resume/termination, descendant supervision and raw stdout/stderr evidence. The public process-dispatch contract is data-only through one fixed authenticated BrokerProcessClient; no caller-supplied factory/delegate/endpoint or production test seam is accepted.

Broker creates an unnamed non-inheritable KILL_ON_JOB_CLOSE Job with both breakaway flags absent and uses STARTUPINFOEX with both PROC_THREAD_ATTRIBUTE_JOB_LIST and PROC_THREAD_ATTRIBUTE_HANDLE_LIST. STARTF_USESTDHANDLES selects only child stdout/stderr capture write handles and adapter-defined stdin when required. Selected child-side standard handles alone are inheritable; Broker pipe read ends, Job, process/thread controls, IPC and journal handles remain non-inheritable and excluded. bInheritHandles=TRUE is permitted only with this exact list. Attribute setup failure is a pre-call hard failure with no broad-inheritance or alternate-launch fallback. CreateProcessW uses EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED; no create-then-assign, unsuspended or breakaway fallback exists.

After successful return, Broker verifies exact process identity, Job membership and limits, then durably records Broker-authored ProcessStartedInJob containing PID/creation FILETIME, parent Broker identity, OwnerSid/SessionId, executable identity, Job identity/membership evidence, argument-vector, working-directory and environment hashes, and ProcessExecutionId/WorkloadId/AttemptId. The record is operational evidence, not a self-authenticating recovery credential; HGC validates it only over live authenticated Broker IPC against its durable ProcessLaunchIntent. HGC receives only the exact restricted SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION observer handle over that live channel. HGC may continue observing the already-held exact process object after Broker exit; a persisted record alone never authorizes PID reopening. If HGC restarts while Broker remains alive, it must reauthenticate the same Broker and obtain a fresh exact handle for the same ProcessExecutionId/MessageId. If Broker has exited before transfer, or HGC restarts after Broker exit without the handle, no reopen/scan is allowed and the state remains UnknownOrUnstable/BlockedUnresolved.

HGC's durable ResumeAuthorizationCommitted / ResumeAuthorizationCommitCount records one-use authorization and binds the process-workload DispatchId; it does not prove native API entry or resumption. Broker validates the durable ResumeBoundaryRecorded acknowledgement, then records ResumeThreadApiEntered / BrokerResumeThreadApiEntryCount at actual native API entry and ResumeThreadApiReturned / BrokerResumeThreadApiReturnCount with the exact native result/error. ProcessResumedCount increments only for previous suspend count exactly 1. Missing API-entry/return proof after authorization remains OutcomeUnknown/BlockedUnresolved under the same DispatchId.

If HGC is absent or unauthenticated, Broker accepts no new prepare/launch or new resume authorization. Without a validated acknowledgement it does not resume and may clean only its exact suspended child, awaiting confirmed exit. With an already validated one-use acknowledgement, that already-authorized ResumeThread may proceed exactly once after HGC loss. An already-resumed bounded CLI child remains supervised under existing Broker/Job ownership; HGC loss alone is not cancellation. Broker retains append-only process/descendant/output/API/exit facts but does not determine outcome, release HGC/P6-A, retry or restore policy. HGC reattachment requires the same Broker instance to remain live and authenticate over IPC, with the same ProcessExecutionId/MessageId and a fresh exact restricted observer-handle transfer. If Broker has exited and HGC lacks an already-transferred exact handle, the persisted record is not a recovery credential; remain BlockedUnresolved.

The no-independent-supervisor first-RC decision remains: no separate per-user Guardian and no Session 0 SCM service. Planned exit requires clean same-session drain, graceful adapter stop/unload of the persistent server outside the CLI Job, exact process wait and complete descendant/output/outcome/policy/device/resource reconciliation. Unplanned session loss remains UnknownOrUnstable/BlockedUnresolved without post-logoff observation, automatic process-name kill, VRAM purge or restart. The five resource categories and four separate determinations remain unchanged. P6B-T36 includes Broker-loss and HGC-loss/restart cases; all oracles remain proposed/unexecuted.

## 18. OM-ORD-009 correction cycle — PM Decision 2026-12-28-07

### 18.1 Authority, exact source revision and receipt

Controlling PM Decision 07 blob: 6bb0c01fa3049840eaddd085b118f626125248fc. OM-ORD-009 was dispatched at Issue #5 comment 8135579826. Engineering receipt was posted at Issue #5 comment 8135661487 before any edits.

Starting PR #18 revision: branch engineering-architecture-slate-2026-12-27; head 036816e2ca1b0b208aacc3e13b7316ef8915d175; base main@3315fc1c6925b48257605dc89e6c93b48e67915c. The five starting blobs were independently re-fetched at that exact head and matched the dispatch pins: ADR 25f09190b0cc05ec1389066460a10c708003334d; Crosswalk ec383434e455b9a65a837b6d211186fb3fd87d17; P6 specification 7078887a044770e466bb3dcdb2c0f27bcdedb048; Route Inventory 5f417089d32af1464784c18a972791250aa5f732; Rolling Slate 940e5e994aae54750a10c16483a97756de1af088.

### 18.2 Creation-time Job and explicit standard-handle allowlist

P6 §§4.5.1–4.5.3 and ADR §5.2.4 require Broker-owned STARTUPINFOEX with both PROC_THREAD_ATTRIBUTE_JOB_LIST and PROC_THREAD_ATTRIBUTE_HANDLE_LIST. The Broker creates a dedicated unnamed non-inheritable Job configured/read-back with KILL_ON_JOB_CLOSE and both breakaway flags absent; then calls CreateProcessW(EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED). STARTF_USESTDHANDLES is used with an exact inheritance allowlist containing only child stdout/stderr capture write handles and adapter-defined stdin when required. Selected child-side standard handles alone are inheritable; Broker read ends, Job, process/thread control, IPC and journal handles remain non-inheritable and excluded. bInheritHandles=TRUE is used only with that list. Attribute arrays/storage remain valid through CreateProcessW. Any unsupported or failed allowlist/attribute setup is a pre-call hard failure, with no broad-inheritance, old create-then-assign or unsuspended fallback.

After successful return, Broker verifies exact process identity, Job membership and limits before durably recording integrity-protected ProcessStartedInJob. The record contains exact PID+creation FILETIME, parent Broker identity, OwnerSid/SessionId, executable identity, Job identity/membership evidence, argument-vector hash, working-directory identity/hash, environment identity/hash and ProcessExecutionId/WorkloadId/AttemptId. HGC may receive only a SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION observer after matching this record to its durable ProcessLaunchIntent. If reopening after Broker loss, HGC opens only the exact recorded PID and rechecks PID+creation FILETIME; no process-name/image/parent-PID/guessed-PID scan or remote-memory read is allowed. Limited-rights observations are process wait/signal, image path and owner-token identity only. Launch hashes are Broker-recorded facts compared with HGC intent; workload IDs are IPC/journal correlations.

HGC commits ResumeAuthorizationCommitted / ResumeAuthorizationCommitCount with one process-workload DispatchId. This is authorization, not native API entry or actual resumption. Broker must validate the matching durable ResumeBoundaryRecorded acknowledgement before calling ResumeThread. Broker records ResumeThreadApiEntered / BrokerResumeThreadApiEntryCount at actual API entry and ResumeThreadApiReturned / BrokerResumeThreadApiReturnCount with exact native result/error. ProcessResumedCount increments only for a returned previous suspend count exactly 1. Missing API entry/return after authorization remains OutcomeUnknown/BlockedUnresolved under the same DispatchId.

PROC_THREAD_ATTRIBUTE_JOB_LIST is documented for Windows 10+ / Windows Server 2016+; actual target OS/build and nested-Job compatibility remain unverified. The public API does not document a transactional outcome when Broker dies during CreateProcessW. Such interruption, or successful return before durable ProcessStartedInJob, remains CreationOutcomeUnknown/ChildStateUnknown with no inference of child absence, rollback, containment or retry permission. HGC candidate observation is impossible without the complete durable ProcessStartedInJob record.

### 18.3 T36 Broker/HGC loss fault injection and evidence

P6B-T36 contains sixteen separate proposed fault points: nine Broker-loss cases and seven HGC-loss/restart cases. All remain proposed and unexecuted.

**Broker-loss cases (1–9):**
1. After durable ProcessLaunchIntent and before CreateProcessW entry.
2. Broker terminates while CreateProcessW is in flight, before return: CreationOutcomeUnknown / ChildStateUnknown.
3. Successful API return before membership/limit verification and durable ProcessStartedInJob readback: no observer handle; no PID reopen or scan.
4. After durable ProcessStartedInJob but before PreparedContainedWorkload/observer-handle handoff: the record alone is not self-authenticating; remain BlockedUnresolved.
5. After HGC receives prepared identity and exact observer handle but before ResumeAuthorizationCommitted: HGC may observe only that exact held process object.
6. After ResumeAuthorizationCommitted but before Broker receives/validates ResumeBoundaryRecorded: no native resume before acknowledgement validation.
7. After ResumeThreadApiEntered but before native API return: same DispatchId remains OutcomeUnknown / BlockedUnresolved.
8. After native ResumeThread API return but before durable ResumeThreadApiReturned evidence is committed/read back: same DispatchId remains OutcomeUnknown / BlockedUnresolved.
9. After child exit but before terminal evidence commit: exact process-object exit may be observed only through an already-held exact handle; workload/output/resource facts remain unresolved.

**HGC-loss/restart cases (10–16):**
10. HGC exits before Broker prepare/launch acceptance; Broker rejects new work without live authenticated HGC.
11. HGC exits after prepare/ProcessStartedInJob but before authorization; Broker does not resume and awaits confirmed exit if it cleans the exact suspended child.
12. HGC exits after ResumeAuthorizationCommitted but before acknowledgement validation; Broker does not resume.
13. HGC exits after validated acknowledgement but before API entry; the one already-authorized call may proceed exactly once.
14. HGC exits during ResumeThread before API return evidence commits; Broker retains same-DispatchId evidence and supervises any active child.
15. HGC exits after child resume while active; Broker continues supervision and HGC loss is not cancellation.
16. HGC restarts while Broker remains alive; reattachment requires live Broker re-authentication and fresh exact observer-handle transfer for the same ProcessExecutionId/MessageId. If Broker has exited and HGC has lost the handle, no persisted-record reopen is permitted.

All cases preserve the host blocker and prohibit blind retry, new DispatchId, policy restoration, resource reuse or new generation while unresolved. No case infers device/GPU/Vulkan return from process-object exit or Job closure alone.

### 18.4 Request lifecycle and actual-boundary no-handoff evidence

P6B-T37/T38 continue to exercise repeated Busy and explicit Retry under one unchanged RequestId/payload hash, unique AdmissionAttemptIds and same-pair replay idempotency. P6B-T43 separately instruments HTTP generation-transport entry/send, Broker CreateProcessW entry/return, HGC resume authorization and Broker ResumeThread API entry/return. HTTP transport retains its own DispatchId/GenerationDispatchCount and HttpRequestBytesCommittedCount semantics.

For process workloads, HGC's durable ResumeAuthorizationCommitted / ResumeAuthorizationCommitCount event allocates/correlates one DispatchId after ProcessStartedInJob and PreparedContainedWorkload validation; this records one-use authorization, not native API entry or process resumption. Broker records ResumeThreadApiEntered / BrokerResumeThreadApiEntryCount and ResumeThreadApiReturned / BrokerResumeThreadApiReturnCount separately. ProcessResumedCount increments only when the return reports previous suspend count exactly 1. HGC process observation requires the exact restricted observer handle transferred during authenticated live Broker IPC; the persisted ProcessStartedInJob record alone never authorizes PID reopening after Broker exit. Missing API evidence remains OutcomeUnknown/BlockedUnresolved under the same DispatchId.

A positive HGC process-object observation requires the exact restricted observer handle transferred during authenticated live Broker IPC and matched to the active ProcessLaunchIntent. The persisted ProcessStartedInJob record alone never authorizes PID reopening after Broker exit. Missing/incomplete/ambiguous live handoff or observer handle means no candidate scan/reopen and remains UnknownOrUnstable/BlockedUnresolved. A child created suspended without a validated resume acknowledgement is not process-workload handoff, but it is not proof that no child exists. No-handoff, actual API entry/return, process resumption, exact child exit and terminal output are separate facts. HTTP and OS process counters remain independent.

### 18.5 Stage 1 precedence and proposed test accounting

P6B-T45 tests permission denial, integrity/health/recovery blocker, unsupported/unavailable route, disabled action, setup prerequisite and manual-only qualification while HGC is occupied. Each must return its intrinsic Stage 1 outcome rather than Busy, make no HGC admission or generation handoff and preserve eligible non-generation read/view actions.

The proposed inventory is 31 P6-A cases (P6A-T01..T31) and 45 P6-B cases (P6B-T01..T45), **76 unique consecutive proposed cases**. None has been executed. P6A-T25/T26/T29/T31 assert the explicit owner-enrollment/mutex matrix; P6B-T30..T36 cover suspended process launch and owner-death recovery; T37/T38 repeated retry identity; T43 no-handoff evidence; T45 Stage 1 precedence.

### 18.6 Mutex principal/object rights matrix and integrity-key custody

ADR §5.2.2.1 and P6 §3.8.1 contain the principal × object × rights/inheritance/owner matrix for the Global Mutex, ProgramData/Coordination parent directories, enrollment directory/record and transaction-journal directory/files. The proposed dedicated provisioning SID is NT SERVICE\LocalAIEnrollmentProvisioner, distinct from the enrolled runtime OwnerSid; SYSTEM is separately enumerated; no unspecified service or broad user/group grant is permitted. Journal and enrollment rights remain separate, and OWNER RIGHTS limits implicit owner rights on runtime-created journal files.

ADR §5.2.2.2 and P6 §3.8.2 propose a signed canonical record using non-exportable machine CNG RSA-3072/SHA-256 signing, private-key access limited to the designated provisioner, runtime-only public verification against a release-pinned trust anchor, explicit rotation/revocation/backup/key-loss behavior and a stated threat model. This is a proposal for QC/PM review only. No service, key, ACL or target object was provisioned.

### 18.7 Rolling-slate and unchanged product architecture

§16.8 is explicitly a historical OM-ORD-003 snapshot. §17.7 records completed OM-ORD-007/008 Design/QC dispositions and the PM07/OM-ORD-009 handoff. The crosswalk records unchanged capability/requirement mapping and roadmap: 46 capabilities, 70 requirements, 159 direct pairs in each direction with exact equality, and 29/10/5/2 roadmap counts. Accepted Design v0.1 and PM05/PM06 user-facing contracts were preserved; no material UX behavior changed and no repeat Design review is planned.

### 18.8 Submission and next control point

PR #18 remains the open, draft, unmerged Engineering predecessor and is not edited by the PM follow-through. PM19's controlled documentary revision is maintained separately on branch `pm19-architecture-reconciliation-2026-12-28` and submitted as draft PR #20, based on the exact PR #18 predecessor head `e77ed09c41971d3208715ead26d22c0dda7e1eba`. PR #20 contains only the three dependent documentary files: P6 specification, ADR and Engineering Rolling Slate. The Capability Crosswalk and Qualification Route Inventory remain unchanged.

The PM-owned revision integrates creation-time Job association, the explicit undocumented in-flight CreateProcessW interruption state, restricted HGC recovery-only observation, Broker ProcessFactory ownership, no-breakaway rules, and planned/unplanned session-exit policy. It updates the T30–T36/T43 proposed oracle descriptions; no test was executed and no target evidence was produced. The revision is still a proposal. Final architecture acceptance remains withheld.

PM must independently pin the final PR #20 head and all changed blobs, then issue a separate PM decision on whether to dispatch the targeted QC follow-up. No OM relay is required. QC reports directly to PM if dispatched. No implementation, tests, target inspection, PR #16/#18/#19 changes, merge, release or Executioner work is authorized by this documentary revision.

### 18.9 PM Decision 21 — QC-ENG-ARCH-009 disposition and F1–F4 documentary follow-through

**Current PM checkpoint:** PM Decision 21, Issue #5 comment [8146343272](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146343272), accepts QC-ENG-ARCH-009 as a valid PARTIAL documentary review with no FAIL. The exact-pin receipt passed [8146087681](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146087681); the report is [8146218633](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146218633). Final first-RC architecture acceptance remains WITHHELD.

QC's documentary PASS areas 1, 2, 3, 6, 7 and 8 are accepted only at proposal level. They do not establish target OS/build compatibility, implementation correctness, executed tests, adapter behavior, GPU/Vulkan return, semantic qualification or release readiness. Four PARTIAL findings are accepted as real specification gaps:

- **F1 — HGC loss while Broker survives:** Broker accepts no new prepare/launch/resume authorization without live authenticated HGC. Before a validated one-use acknowledgement, no ResumeThread; exact suspended-child cleanup requires confirmed exit. After validated acknowledgement, the already-authorized call may proceed once. An active bounded child remains supervised; HGC loss alone is not cancellation. HGC reattaches with the same ProcessExecutionId/MessageId. Broker retains evidence but does not decide outcome, release lease, retry or restore policy. T36 adds separate HGC failure/restart cases.
- **F2 — recovery identity:** HGC retains only SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION. Positive recovery observation requires a complete integrity-protected durable Broker ProcessStartedInJob record with PID+creation FILETIME, parent Broker identity, OwnerSid/SessionId, executable identity, Job identity/membership and launch hashes, plus ProcessExecutionId/WorkloadId/AttemptId. It must match HGC's ProcessLaunchIntent. HGC rechecks the exact PID/creation FILETIME and uses documented wait/signal, image-path and owner-token observations only. It does not read remote memory or scan for guessed processes. Missing/ambiguous identity remains UnknownOrUnstable/BlockedUnresolved.
- **F3 — resume semantics:** HGC event/counter are ResumeAuthorizationCommitted / ResumeAuthorizationCommitCount. They record one-use authorization and DispatchId, not native API entry. Broker separately records ResumeThreadApiEntered / BrokerResumeThreadApiEntryCount and ResumeThreadApiReturned / BrokerResumeThreadApiReturnCount with exact result/error. ProcessResumedCount increments only on previous suspend count exactly 1. Missing API evidence remains OutcomeUnknown/BlockedUnresolved under the same DispatchId.
- **F4 — standard-handle inheritance:** STARTUPINFOEX uses PROC_THREAD_ATTRIBUTE_HANDLE_LIST alongside PROC_THREAD_ATTRIBUTE_JOB_LIST and STARTF_USESTDHANDLES. The child allowlist is stdout/stderr capture write handles plus adapter-defined stdin only when required. Only those selected child-side handles are inheritable; Broker read ends, Job/control, IPC and journal handles remain non-inheritable and excluded. bInheritHandles=TRUE only with this exact list. Unsupported/failed setup is a pre-CreateProcessW hard failure; no broad-inheritance fallback.

**Authorized next action:** PM-owned documentary revision of exactly the P6 specification, Engineering ADR and Engineering Rolling Slate, on a new draft PR stacked on exact PR #20 head 7a9894bbb47e8be62bbd84721971c38ac398b6c4. PR #20 remains unchanged. PR #18 remains the immutable predecessor at e77ed09c41971d3208715ead26d22c0dda7e1eba. A QC follow-up requires a separate PM decision and fresh exact-pin receipt after the revision is complete.

Preserve PM14–PM21, QC-007/008/009, PR #9/#16/#18/#19/#20 and their exact inputs, model/runtime identities and qualification history, Open WebUI data, E:\RAG and the prepared 72-job campaign. No Engineering/Design order, Executioner work, implementation, prototype, tests/harness/CI, target/workstation/process/service/Open WebUI inspection, API/server/runtime/model/power operation, RAG/campaign change, merge or release is authorized.

### 18.10 PM21 documentary follow-through — revision complete, awaiting independent QC gate

PM has completed the documentary follow-through authorized by PM Decision 21 (Issue #5 comment 8146343272). The revision is submitted as draft PR #22, branch \`pm21-qc009-followthrough-2026-12-28\`, stacked on the exact PR #20 head \`7a9894bbb47e8be62bbd84721971c38ac398b6c4\`. PR #20 and PR #18 remain unchanged. PR #22 changes exactly the P6 specification, Engineering ADR and Engineering Rolling Slate; the Capability Crosswalk and Qualification Route Inventory are not included.

The four QC-009 PARTIAL findings are integrated into the three documents:

- **F1 — HGC loss while Broker survives:** Broker accepts no new prepare/launch/resume authorization without live authenticated HGC. Resume before validated acknowledgement is prohibited; already-authorized one-use resume may proceed only after acknowledgement validation. Active bounded work remains supervised. Broker retains evidence but does not determine outcome, release HGC/P6-A, retry or restore policy. HGC reattaches with the same ProcessExecutionId/MessageId.
- **F2 — restricted recovery identity:** the durable Broker ProcessStartedInJob record is operational evidence, not a self-authenticating recovery credential. HGC validates it only over live authenticated Broker IPC and observes the process only through the exact restricted observer handle transferred over that channel. HGC may retain and use that exact handle after Broker exit; a persisted record alone never authorizes PID reopening. HGC restart can reattach only while the same Broker remains alive and authenticated and transfers a fresh exact handle for the same ProcessExecutionId/MessageId. If Broker has exited and HGC lacks the handle, or if the handle never reached HGC, no candidate scan/reopen is allowed; remain UnknownOrUnstable/BlockedUnresolved.
- **F3 — resume event semantics:** HGC ResumeAuthorizationCommitted/ResumeAuthorizationCommitCount records one-use authorization and the process-workload DispatchId, not native API entry or process resumption. Broker separately records ResumeThreadApiEntered/BrokerResumeThreadApiEntryCount and ResumeThreadApiReturned/BrokerResumeThreadApiReturnCount with exact result/error. ProcessResumedCount increments only for previous suspend count exactly 1. Missing API evidence remains OutcomeUnknown/BlockedUnresolved under the same DispatchId. P6/ADR/general lifecycle summaries now use the same timing.
- **F4 — restricted child handle inheritance:** STARTUPINFOEX uses PROC_THREAD_ATTRIBUTE_JOB_LIST and PROC_THREAD_ATTRIBUTE_HANDLE_LIST with STARTF_USESTDHANDLES. Only child stdout/stderr capture write handles and adapter-defined stdin when required are inheritable/listed. Broker read ends, Job, process/thread control, IPC and journal handles remain non-inheritable/excluded. bInheritHandles=TRUE only with the exact list; setup failure is a pre-call hard failure.

P6B-T36 contains nine Broker-loss and seven HGC-loss/restart fault points (sixteen total). It separately tests Broker death after native API entry/before return and after API return/before durable return evidence. T30–T36 and T43 remain proposed and unexecuted. No target validation or implementation is claimed.

**Next control point:** PM freezes the final PR #22 head and all three changed-file blobs in a separate Issue #5 PM decision, then authorizes the independent QC follow-up. QC must independently re-fetch the exact set and post a passing receipt before substantive read-only assessment. PR #9/PM_STATE remain mutable continuity material and are excluded from the mandatory technical exact-pin gate. Final first-RC architecture acceptance remains WITHHELD.

Preserve PM14–PM21, QC-007/008/009, PR #9/#16/#18/#19/#20 and their exact inputs, model/runtime identities and qualification history, Open WebUI data, \`E:\\RAG\`, and the prepared 72-job campaign. No Engineering/Design order, implementation, tests/harness/CI, target/workstation/process/service/runtime/model/power operations, RAG/campaign change, merge, release or Executioner work is authorized.


### 18.11 PM Decision 24 — first-RC live-HGC recovery boundary and F3 correction

PM Decision 24, Issue #5 comment 8155569474, accepts Engineering's OM-ORD-026 feasibility assessment as the basis for the first-RC recovery choice. The first-RC design uses only a live authenticated Broker-to-HGC handoff and the exact restricted process observer handle. The durable Broker ProcessStartedInJob record is operational evidence, not a self-authenticating recovery credential and never authorizes PID reopening after Broker exit.

A surviving HGC may continue observing an exact process object through a handle already transferred over authenticated live Broker IPC. If HGC restarts while the same Broker remains alive, it may reattach only by authenticating that Broker, reconciling the same ProcessExecutionId/MessageId and obtaining a fresh exact restricted handle. If Broker exits before the handle transfer, or HGC restarts after Broker exit without retaining the handle, there is no candidate reopen or scan; retain UnknownOrUnstable/BlockedUnresolved. In-flight CreateProcessW and post-return/pre-record/observer windows remain unresolved. This deliberately accepts reduced recovery availability in preference to a persistent trust principal or unverified cleanup. No new signing service, Guardian or Session 0 service is authorized. Persistent post-HGC recovery is deferred and would require a new PM decision and Design review.

F3 correction: P6 §3.6 carries separate resumeAuthorizationCommitCount, brokerResumeThreadApiEntryCount, brokerResumeThreadApiReturnCount and processResumedCount fields. P6B-T38 binds DispatchId to HGC ResumeAuthorizationCommitted, not a native ResumeThread handoff. P6B-T36 has nine Broker-loss and seven HGC-loss/restart cases; Broker loss after API entry/before return and after return/before durable return evidence are separate injections. ADR and Rolling Slate lifecycle summaries retain the same timing. All test oracles remain proposed and unexecuted.

PR #22 remains the exact immutable documentary predecessor for this PM-owned revision. Final first-RC architecture acceptance remains withheld pending independent review of the revised proposal and all separate implementation/target/qualification gates.
