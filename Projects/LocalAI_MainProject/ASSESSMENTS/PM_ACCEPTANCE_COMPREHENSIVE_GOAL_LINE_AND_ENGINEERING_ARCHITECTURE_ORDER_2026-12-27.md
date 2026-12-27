# PM Acceptance — Comprehensive Product Goal-Line and Engineering Architecture Order

**Document ID:** PM-DECISION-2026-12-27-03  
**Date:** 2026-12-27  
**Authority:** Project Management decision under the current project governance  
**Status:** Accepted product goal-line; Engineering architecture assignment authorized  
**Supersedes:** The Engineering orientation-only restriction in PM-DECISION-2026-12-27-02, but only to the extent stated in this decision. All implementation and target-operation prohibitions remain in force.

## 1. Decision

Project Management **accepts** **LocalAI — Comprehensive Product Goal-Line and System Design v0.1** as the controlling product goal-line and as the basis for the next Engineering architecture stage.

Accepted source artifact:

- Document ID: `LOCALAI-PRODUCT-GOALLINE-001`
- Version: `0.1.0`
- Title: `LocalAI_Comprehensive_Product_Goal_Line_and_System_Design_v0.1.md`
- Owner: Design
- Submitted: 2026-12-27
- Length: 1,250 lines; approximately 15,200 words
- SHA-256: `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`
- Source: Design-submitted project Library artifact, version 1. The file has not yet been committed to the GitHub repository. This acceptance applies to the exact inspected artifact identified by the hash above, not to an unverified later revision.

This is acceptance of the **product direction and requirements baseline**. It is not acceptance of implementation architecture, a final database/schema design, a detailed UI technology selection, a source-code implementation, or a target installation. The open decisions in v0.1 remain open unless this decision explicitly resolves them.

## 2. Basis for acceptance

The submitted goal-line satisfies the prior PM acceptance gate. It defines the intended five-workspace product and shared service responsibilities; authority boundaries; direct model access and fixed workflows; controller and drift-aware routing end-state; memory and context authority; dedicated RPG requirements; independent RAG Search; campaign generation, deterministic execution, processor policy and evidence; privacy, local-first operation, resource awareness and recovery; evidence-maturity rules; and a stable requirement/acceptance register.

It correctly separates:
1. the intended product end-state;
2. the constrained first usable release; and
3. the verified current implementation and its evidence maturity.

It also preserves the owner-ratified benchmark policy, the distinct RPG player-session-end checkpoint, the originating-conversation requirement, the two-axis capability classification, and the principle that organizational separation and independent verification are lessons for system design rather than a requirement to reproduce the current department structure as product features.

The full Design artifact is the controlling reference. Departmental summaries or abbreviated handoffs do not replace it.

## 3. Controlling first-release boundary

The first usable release remains a deliberately limited, coherent and verifiable product slice:

- A decluttered application shell organised around the five-workspace target information architecture, with actual availability and qualification status shown honestly.
- Direct single-model access as a first-class path, separate from workflow execution.
- A manageable set of fixed, declared workflows, including same-model or multi-model stages where existing mechanics pass review.
- Deterministic, seeded campaign generation from an approved bounded catalogue, producing a fully materialized immutable manifest.
- Deterministic execution of that manifest, initially for single-module benchmark work and optionally simple two- or three-stage fixed pipelines where QC confirms the necessary mechanics.
- One supported benchmark execution boundary for every benchmark route, including single-module, generated campaign, pipeline, retry, resume, cancellation and failure paths.
- Mandatory benchmark-only temporary processor policy, initially 80% and owner-configurable, with independent AC/DC handling, journaling, readback verification, compare-before-restore and visible conflict recovery.
- Stable campaign/job/attempt/stage-generation identities, append-only execution evidence, inspection and recovery.

The following remain outside the first-release commitment unless the owner and PM separately change scope: a general autonomous adaptive controller, autonomous semantic route synthesis, the full four-level long-term memory system, the complete dedicated RPG system and its checkpoint automation, unrestricted graph authoring, broad capability certification analytics, and optional browser/voice/vision/action integrations.

Do not reinterpret the five-workspace product structure as a requirement to fully populate every workspace in the first release. In particular, the exact breadth of RAG Search in R1 remains a scoped decision.

## 4. Decisions and open items retained

The following are not silently resolved by acceptance:

1. **Benchmark ceiling input range and 100% semantics (OPEN-01):** the owner-ratified requirement is an editable percentage with an 80% default and mandatory benchmark-only enforcement. The proposed 20–100% inclusive range and proposed semantics for 100% are not ratified. The currently reviewed helper validates 20–99%. Engineering must analyse compatibility and present options; it must not implement an assumed range or change existing helper behaviour.
2. **RPG checkpoint cadence and content (OPEN-02):** candidate round markers 5, 11 and 20 remain configurable proposals. The comprehensive checkpoint on the final round of the user's playing session for the day is a separate accepted requirement. It is not keyed to the in-world calendar or computer clock and needs an explicit, unambiguous user signal.
3. **RPG session-end interaction (OPEN-03):** UI action and/or unambiguous OOC marker requires design.
4. **Adaptive controller activation (OPEN-04), drift thresholds (OPEN-05), optional dedicated reviewer model (OPEN-06), capability qualification policy (OPEN-07):** remain later-stage design decisions; no general adaptive capability is part of R1.
5. **Memory archive/event schema, retention, export and deletion (OPEN-08), UI technology (OPEN-09), RAG R1 breadth (OPEN-10), direct Qwen qualification (OPEN-11), integrations (OPEN-12), data-at-rest protection (OPEN-13), and controller/session evidence-ingestion policy (OPEN-14):** Engineering must distinguish genuine architecture blockers from decisions that can remain open for later stages. Owner decisions remain with the owner; Engineering may recommend but may not ratify them.

The controller does not require a permanently loaded dedicated LLM. Deterministic checks should handle measurable execution/context failures; qualified model review may assess semantic questions when justified. Model outputs remain advisory and subordinate to deterministic policy and permissions.

A model's reported statement or summary is not automatically a validated fact or committed state change. RPG and other authoritative state changes require the applicable validation and authority rules. Corrections preserve the previous source record and append linked evidence.

## 5. QC completion and verification status

QC's assigned documentation/evidence-stewardship task is accepted as completed for this checkpoint. The following live GitHub artifacts were fetched and checked:

- QC Master Register: `Projects/LocalAI_MainProject/QC/QC_MASTER_REGISTER.md`, branch `qc-source-inventory-2026-12-27`, blob `a8b9ac30d9f5397688b6c20ee8f96eb5b0d35fee`.
- QC Design Review Input: `Projects/LocalAI_MainProject/QC/QC_DESIGN_REVIEW_INPUT_2026-12-27.md`, same branch, blob `7ac190d507c40dac29eb854ffc9eee7c7bdacb65`.
- PR #17: [QC Source Recovery 01 inventory and execution requirements](https://github.com/ianbencher-hash/localai/pull/17), open, non-draft and unmerged at head `b24c7dc16051b97dfac7705907ebb682f4c74058`.

PR #17's current description correctly records the two distinct targeted collections, owner-ratified processor-policy scope and mechanics, RPG session-end checkpoint clarification, two-axis capability classification, organizational principles, corrected Qwen menu count and no-target-change status. The historical Follow-up 02 assessment retains its original dated wording; it is a historical assessment and is not rewritten to pretend it was authored after the owner's clarification.

No broad scan or additional legacy archaeology is requested. PR #17 remains unmerged; this decision does not authorize its merge.

## 6. Focused architecture clarifications to carry forward

These are bounded design-quality points, not reasons to reopen the accepted product goal-line:

### 6.1 Capability-map classification

Section 14 defines exactly one roadmap status per atomic capability: `First release`, `Later release`, `Deferred` or `Future possibility`. Some current rows use combined or qualified values such as “First release foundation; broader certification later”, “Deferred/later release”, “First release where target evidence supports”, or “Future/later”.

Engineering must normalize the capability register to one permitted primary status per row. Put staging nuance in rationale/dependency fields or split a row where it truly represents distinct atomic capabilities. Retain the separate functional-disposition axis. Do not turn one row into multiple inconsistent roadmap assignments.

### 6.2 Capability and evidence crosswalk

The Design requirement register provides stable requirement IDs, authority, acceptance criteria, source traces, responsible reviewers and roadmap. The capability map is not yet a complete per-capability crosswalk to exact target requirements, components, current source paths/hashes, evidence maturity, dependencies, affected data contracts and QC acceptance tests.

Engineering must produce this crosswalk as part of the architecture package. Use known evidence where available and mark unknowns explicitly. This is a bounded architectural reconciliation using project records and specific source inspection, not authority for an unbounded recursive workstation or repository archaeology exercise.

### 6.3 Processor-policy transaction ordering

The goal-line specifies reading scheme/AC/DC baselines, then taking the exclusive policy lock and journaling before writes. Engineering must assess the time-of-check/time-of-use race this ordering may permit. The architecture should ensure exclusive ownership is established before the final baseline is read and journalled, or specify an equivalently safe concurrency protocol. Preserve the accepted invariants: independent AC/DC calculation; never raise a stricter original cap; durable journal before writes; apply/readback verification before inference; compare-before-restore; never overwrite external changes; restore unchanged sides independently; unresolved recovery blocks subsequent benchmark work.

Do not alter the meaning or scope of the 80% default. The Windows processor maximum-performance index is not a utilization cap, power limit or thermal target.

## 7. Engineering assignment — begin architecture work now

Engineering is released from orientation-only status and is authorized to begin the architecture assignment immediately. The prepared onboarding packet should be updated to reference this acceptance and order. A separate read-only orientation execution is no longer a prerequisite; Engineering should use the controlling PM State, Continuity Context, QC records and the exact Design artifact above as its source set.

**Engineering authority in this phase: architecture and architecture documentation only.** Engineering may inspect identified repository sources and project artifacts needed to ground its architecture; define service boundaries/contracts; propose data schemas and migration/recovery approaches; normalize the capability crosswalk; analyse dependencies and feasibility; and propose bounded implementation packages. It may not execute those packages.

### 7.1 Required architecture package

Submit one coherent, versioned architecture package containing:

1. **Architecture overview:** logical components, boundaries, responsibilities, authority, information/data flows, trust boundaries, dependencies and the proposed deployment/process model. Distinguish logical contracts from decisions about technology/process placement.
2. **R1 product architecture:** shell/workspace navigation, direct model path, fixed workflow path, settings ownership, evidence/recovery surfaces and the first-release vertical slice. State what is deliberately hidden, disabled or deferred.
3. **End-state architecture:** map future controller, capability registry, source-preserving memory, RPG and richer RAG destinations separately from R1. Show migration/evolution paths so the first release establishes reusable contracts without accidentally implementing the full end-state.
4. **Shared service contracts:** model and runtime identity/lifecycle, profile and configuration resolution, conversation/session/run identity, workflow orchestration, context handoff, validation, retrieval, policy, evidence and recovery. Define callers, inputs/outputs, authority, failure semantics and versioning.
5. **Benchmark subsystem:** generator/catalogue/seed contract; immutable manifest; planned-job, attempt and stage-generation identity; deterministic runner; single benchmark execution boundary; all benchmark entry routes; cancellation, preflight, partial setup, runtime failure, cleanup, restoration and crash-recovery semantics.
6. **Processor-policy technical design:** transaction/lock/journal lifecycle; AC/DC computation; active-scheme identity; effective-value verification; external-change handling; compare-before-restore; conflict UX and recovery state; concurrency and crash cases. Analyse the lock/baseline race raised in §6.3. List the OPEN-01 range options without selecting an unratified value for implementation.
7. **Configuration and settings architecture:** canonical setting ownership, profile types, revision/hash model, precedence/effective-value reporting, per-run/campaign freezing, safe update and rollback.
8. **Conversation and memory contracts:** source preservation, originating-conversation return mapping, event authority/status, corrections, rebuildable projections and future schema evolution. Keep full memory implementation out of R1 unless a specifically bounded R1 foundation is justified.
9. **RPG architecture destination:** state domains, agency/OOC boundaries, event validation, checkpoint triggers, explicit session-end signal alternatives and their dependencies. Preserve the distinction between round checkpoints and the last-playing-session checkpoint.
10. **RAG architecture:** original-source immutability, derived-index separation, independent user search and workflow retrieval, provenance-bearing evidence packets, safe rebuilds, and explicit R1 breadth options.
11. **Capability/requirement/evidence/test crosswalk:** every capability ID mapped to target requirement IDs, components/services, relevant current source paths and exact revisions/hashes where known, evidence maturity, dependencies, risks/data contracts, owner and QC acceptance criteria/tests. Normalize the one-status roadmap taxonomy. Do not fill unknown evidence with inference.
12. **Decision register and architecture decision records:** classify each OPEN item as blocking R1, needed for R2, or safely deferrable; provide options, trade-offs, recommendation, decision owner and latest decision point. Owner-reserved questions must be submitted to PM/owner, not decided unilaterally by Engineering.
13. **Dependency graph and delivery sequence:** vertical slices and bounded implementation packages in dependency order, with explicit assumptions, risks, acceptance gates and rollback/recovery needs. This is proposed decomposition, not permission to execute.
14. **QC and test architecture:** trace every accepted R1 requirement to deterministic/source tests, integration tests, failure-injection tests and target-verification evidence. Define where independent semantic review is required and where it is not. Keep QC independent from Engineering's production work.
15. **Implementation handoff:** identify which bounded packages should be assigned to Executioner, their prerequisites, inputs, expected outputs and QC evidence. No package is authorized to begin implementation until PM issues its separate controlling order.

### 7.2 Allowed work

- Read the accepted Design artifact and controlling project documents.
- Inspect specific repository source files and existing implementation contracts needed to ground the architecture.
- Run read-only static inspection or local non-target analysis of source material where required to verify a claim.
- Create architecture diagrams, schemas, interface definitions, decision records, dependency maps, test plans and documentation.
- Create a dedicated architecture documentation branch and a draft PR, keeping architecture-only changes separate from implementation.
- Raise specific factual contradictions, missing inputs and owner decisions to PM as soon as identified.

Any source inspection must identify exact path and revision. No new broad recursive inventory or indiscriminate legacy audit is authorized.

### 7.3 Prohibited work in this phase

- No application, PowerShell, BAT, configuration, installer, runtime or test-harness implementation.
- No code changes or implementation edits to existing source.
- No target workstation changes, file installation, cleanup, deletion, migration or state reset.
- No change to the existing Prepared 72-job ExecutionCampaign state. Preserve it pending a separate owner/PM recovery decision.
- No change to Windows power settings or processor ceiling on the user's machine.
- No runtime download/build/acquisition, model acquisition, model load, inference, semantic qualification or model/capability promotion.
- No benchmark run, queue build/release, campaign execution or retry.
- No changes to source libraries or data under `E:\RAG`.
- No PR merge, release, installer deployment or execution of proposed implementation packages.
- No assumption that Qwen4 is qualified; preserve its target technical/semantic qualification gates.
- No assumption that acceptance of this goal-line is authorization to resolve OPEN owner decisions.

Engineering must report architecture-level blockers to PM rather than silently change product scope or accepted requirements.

## 8. Review and authorization sequence

1. Engineering produces and submits the architecture package as a documentation-only draft.
2. PM reviews product alignment, R1 boundary, decisions, dependencies, risks and implementation-package decomposition.
3. QC independently reviews requirement traceability, evidence maturity, acceptance-test completeness, fail-closed/recovery properties and whether capability retention claims are supported.
4. PM resolves any cross-department or owner decisions and accepts/revises the architecture.
5. PM issues separate, bounded implementation orders. Executioner remains the implementation executor for work assigned under those orders. QC retains independent acceptance authority.

Architecture acceptance, when it occurs, will still not imply permission to modify the workstation or execute benchmarks unless a later order explicitly grants those operations.

## 9. Current authorization summary

**Authorized now:** Engineering architecture design and documentation within §§7.1–7.2; read-only source inspection specifically needed to ground that architecture; documentation-only branch/draft PR.

**Still not authorized:** implementation, code/configuration changes, target operations, power-setting changes, state migration/reset, runtime/model preparation, inference, benchmark/queue execution, Qwen qualification/promotion, RAG source/data changes, PR merge or release.

The controlling product baseline is accepted. The implementation gate remains separate and intact.
