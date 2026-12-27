# PM decision — comprehensive product goal-line and department assignments

**Document ID:** PM-DECISION-2026-12-27-02  
**Status:** Authoritative PM sequencing and assignment decision; product architecture remains pending Design and owner review  
**Owner:** Project Manager  
**Date:** 2026-12-27  
**Scope:** Comprehensive LocalAI product direction, department handoffs, processor-policy requirement and first-release governance

## 1. Decision summary

1. Proceed with **Comprehensive Product Goal-Line and System Design v0.1**. Design is defining the complete intended LocalAI product, not merely a cleaned-up version of the current launcher.
2. The complete controller and session-memory architectures are end-state design destinations. The first usable release remains constrained: fixed workflows, deterministic campaign generation, a controlled approved condition set, reliable execution and evidence capture. Do not infer that the first release includes adaptive autonomous orchestration or the entire eventual memory system.
3. The owner-configurable processor-ceiling clarification is **accepted and ratified**: the ceiling is mandatory for every benchmark execution path; the initial default is 80%; the owner can configure the percentage. This is benchmark policy, not a universal CPU cap on ordinary assistant chat or RPG inference.
4. Design must submit the complete goal-line to PM. **PM review and acceptance of that goal-line is a mandatory gate before Engineering produces implementation architecture or bounded implementation orders.**
5. Engineering is onboarded now for orientation only. It must not pre-empt Design or begin implementation architecture before the PM goal-line acceptance gate.

This decision does not approve target changes, state migration, runtime/model acquisition, inference, benchmark execution, queue release, preset/capability promotion, PR merge or implementation.

## 2. Corrected evidence provenance and current QC position

The user has clarified that both QC source collections were deliberately scoped. The initial 241-file collection was not a QC mistake or a failed attempt at a complete scan. The user selected a targeted evidence collection and had not requested a full recursive workstation inventory at that point.

Keep the collections distinct:

- **Source Recovery 01:** 241 selected source/configuration/backup files, drawn from 179 Backups, 52 Config and 10 Launcher files, after examining 478 backup candidates. It is a targeted hash inventory, not a complete C:\\LocalAI manifest.
- **Targeted Follow-up 02:** a separate fixed-path, read-only collection of 26 source files and two state files. Three requested paths were absent. It was not recursive; QC subsequently assessed the report and identified the absent requests as stale path assumptions or obsolete optional dependencies rather than proven runtime defects.

Do not combine these as though they were one recursive scan or use either to infer that arbitrary unlisted workspace files are absent. No broad repeat scan is requested.

### QC evidence reviewed

QC branch `qc-source-inventory-2026-12-27` at head `f320259a57beeb2d039e9f1f72d3269dc83362fc` contains:
- `QC_MASTER_REGISTER.md`, blob `75b013d7966cb262759f5299951d961a7fe73d4c`.
- `QC_DESIGN_REVIEW_INPUT_2026-12-27.md`, blob `1b9dd0d2c65771baa812daa073b11de540bdc977`.
- Source Recovery 01 handoff and compact inventory.
- Targeted Follow-up 02 preliminary and final assessment, including the final report's source/state evidence.

PR #17 is open and unmerged at that QC head. Its description still contains an outdated sentence saying the user has not informed PM of the targeted nature of Source Recovery 01; QC should correct that before the PR is treated as current handoff documentation.

### Accepted QC findings for Design input

- **QC-01:** the exact installed Campaign Center/PipelineRunner pair has a caller/callee parameter mismatch. Treat it as a confirmed defect in that specific target pair and source-lineage problem, not proof that every newer repository runner is defective.
- **QC-02:** the existing ExecutionCampaign state is tied to a historical manifest/runner snapshot. The fail-closed identity check is behaving protectively. Preserve the original 72-job Prepared state. Archival, migration or reinitialization remains a separate owner/PM decision; no target state operation is authorized.
- **QC-03:** the active collected ExecutionCampaignEngine explicitly loads StandaloneBenchmarkUtilities and verifies the atomic writer function before loading the processor-ceiling helper. The suspected missing dependency is resolved for the active collected source; the older backup was incomplete.
- **QC-04/05:** target Qwen35Inference v0.2.10 was recovered. Its preferred Qwen4 first-feasibility route is RustingStrata 1.8.9 Vulkan. PolyStrata is a separate optional AMD HIP comparison route; Qwen3.6 experimental Strata is separate. Source presence is not target qualification.
- **QC-06:** no general PipelineRunner defect is established. Archived records include heterogeneous multi-model pipelines; the old menu route #7 → #3 is a workflow locator only.
- **QC-07:** the earlier/later TaskScale and SequentialDrift JSON objects are identical; their raw hash differences are line endings (LF/CRLF). Preserve raw hashes but do not infer semantic scene drift from those byte differences.
- **QC-08:** the four Phi preset labels intentionally share temperature 0.0 and represent prompt/role modes, not four sampler conditions.
- **QC-09/10:** duplicate archive paths are mirrors, not repeated executions; stage Completed status does not establish a complete response when finish_reason is length.
- **QC-12:** the Qwen 1.8.9 technical API smoke is not semantic qualification.
- **QC-13:** GitHub uploader SSL remains a separate unresolved transport issue.
- **QC-14:** archive benchmark telemetry does not establish CPU temperature or GPU VRAM. Preserve user-reported cooldown observations without overstating their verification level.
- **QC-15/16:** deterministic campaign generation and complete provenance are real next-release capability gaps. Planned jobs, conditions, repetitions, attempts and stage generations must be distinct.

Historical benchmark evidence remains: 39 primary pipeline attempts; 90 stage records; 85 dispatched stage requests (70 stop, 15 length); 18 matched-pilot jobs with 12 completed and six failed, but only 24 actual stage dispatches against 51 planned; TaskScale and SequentialDrift each have seven attempts and none is fully qualified. QC's quantitative classifications remain evidence, not model qualification.

## 3. Accepted owner requirements and design constraints

### 3.1 Complete product vs first usable release vs verified current system

Design must keep three views separate throughout the document:

- **Intended product end-state:** the complete user-facing product, its workspaces, capabilities, system services, controller and memory architecture, and non-functional qualities.
- **First usable release:** the deliberately constrained, testable subset to ship first.
- **Verified current implementation:** what exists at an identified repository revision, installed target hash, runtime or qualification level. An intended capability is not evidence that it exists today.

Do not let the current launcher define the product boundary. Do not silently promote a future architectural destination into the first release.

### 3.2 Benchmark processor policy — ratified

The following are now binding owner requirements:

- Every supported benchmark path must pass through central enforcement before inference: single-module tests, generated campaigns, pipeline campaigns, retries and resumed jobs.
- The requested percentage is owner-configurable. **Default: 80%.** A campaign freezes its requested value and policy revision at execution start; changing the setting affects later campaigns, not a campaign already in progress.
- Apply AC and DC independently. For each side, the temporary applied value must be no higher than both the configured request and that side's original value. Example: request 80%, original AC 70% / DC 95% means apply AC 70% / DC 80%. Do not flatten both sides to 80%.
- Read the exact active power-scheme identity and original AC/DC values. Persist the recovery journal before the first write. Read back and verify applied values before any benchmark generation starts.
- Restore each side independently and verify exact original values after success, failure and cancellation.
- Before restoration, compare each current side with the value LocalAI applied. If an external actor changed a side, do not overwrite that change. Record a visible recovery conflict, preserve the journal and provide a safe recovery path. Restore an unchanged side only when its value still equals the value LocalAI applied.
- Failure to acquire, apply or verify the policy blocks benchmark execution. Failed restoration remains visible, unresolved and blocks another benchmark transaction until safely recovered.
- Record requested value, actual applied AC/DC values, active scheme identity, policy/configuration revision, application verification and restoration/conflict result in attempt evidence.

The 80% ceiling is a **benchmark execution policy only**. Product-wide resource safety still applies across chat, RPG, RAG and other workspaces, but this particular temporary processor cap must not automatically restrict ordinary assistant/RPG inference.

**Unresolved design detail:** allowed editable percentage range and the semantics of 100% remain to be specified. The currently reviewed helper validates 20–99%, while the Design/QC examples mention 100%. Design must expose this incompatibility and recommend a range/100% behaviour; do not assume the current helper supports 100%.

### 3.3 One benchmark execution boundary

Design must specify one supported benchmark execution boundary as the only route to benchmark execution. Every interface and workflow submits to that boundary; none directly invokes underlying execution machinery around the policy. This includes menu/UI actions, single-module runs, generated campaigns, pipelines, retries and resumes.

The design must include cancellation, policy-setup failure, partial apply, verification failure, runtime failure and cleanup/restoration failure cases. A successful-path-only design is insufficient.

This is a benchmark boundary, not a universal boundary that forces ordinary assistant chat or RPG inference through the benchmark processor policy.

### 3.4 Job, attempt and execution evidence identity

A planned job is not an execution attempt. Require:
- stable campaign and planned-job identities;
- a unique identity for each attempt;
- one immutable generated manifest describing the planned work;
- append-only attempt and stage-generation records describing what actually happened;
- explicit deviations where actual conditions differ from the plan;
- retry/resume links to the original planned job without rewriting the original manifest.

The runner must never rewrite the plan to make an execution appear compliant. Capture effective serialized request settings, scene/rubric identity, pipeline definition/source/runner hashes, model/runtime/profile identities, stage model bindings, finish reason, truncation/output-integrity state and restoration evidence.

### 3.5 Memory and session continuity

The complete product design should treat memory as a state/provenance architecture, not merely a summarizer. The proposed Level 0–3 model is a design candidate:
- Level 0: immutable source archive, including originating conversations and exact relevant prompts/responses/stage evidence.
- Level 1: structured source-linked events for decisions, facts, state changes, transactions, relationships, corrections and unresolved matters.
- Level 2: rebuildable active continuity projection from validated state, applicable instructions, open obligations and retrieved source events.
- Level 3: searchable index/discovery layer whose claims resolve back to source events.

**A recorded statement is not automatically a committed fact or state change.** Event type and status must remain distinct: user-reported, model-inferred, externally verified, proposed, accepted, committed/validated, rejected or superseded as applicable. Summaries may not manufacture authoritative RPG inventory, money, payer, chronology, relationship or other state changes. Corrections append provenance-bearing events rather than silently rewriting the past.

Pipeline-internal stages may have their own records, but the final user-facing result must return to the originating conversation. The user should not have to locate and continue in detached stage conversations.

#### Session-end RPG checkpoint clarification

The comprehensive end-of-session checkpoint is the full checkpoint on the **last round of the user's playing session for the day**, regardless of whether round 20 has been reached. It is not the same as an in-world calendar day ending. The user may finish a playing session halfway through an in-world day, or continue playing after an in-world day changes.

Keep the configurable round checkpoints (for example, rounds 5, 11 and 20) separate from this end-of-session checkpoint. The session-end trigger must not be inferred from the computer clock, the fictional calendar, a round-count threshold or ordinary fictional dialogue. Design should show an explicit session-end action/marker or equivalent unambiguous user signal.

The four-level memory architecture, event schema, storage and retention details remain design proposals until included in the PM-reviewed goal-line.

### 3.6 Capability disposition and roadmap are separate axes

For every atomic capability, record two separate fields:

- **Functional disposition:** retain as-is; retain and integrate differently; redesign; replace; archive; new capability.
- **Roadmap status:** first release; later release; deferred; future possibility.

Do not combine "retained from the existing system" with release priority. A retained capability can still be deferred. Modules are containers, not necessarily single capabilities.

### 3.7 Organizational principles, not mandatory departments

The current PM/QC/Design/Engineering structure is an organizational experiment and a source of useful observable practice. The product should preserve its successful principles: separated responsibilities, explicit authority, independent verification, durable handoffs, evidence-backed decisions and human approval for consequential actions.

Do not make the current departmental organization a mandatory LocalAI product feature or require a fully autonomous organizational agent structure in the first release. The producing role must not automatically be treated as an independent verifier of its own output.

The proposed book/simulation purpose is a philosophical hypothesis or future possibility, not evidence that proves the core product's purpose. Keep it separate from observed organizational results and do not use it as a core product requirement without a separate owner decision.

### 3.8 Product-wide quality attributes

The goal-line should treat these as product-level requirements across all workspaces: local-first/offline operation by default, owner control over data/configuration/consequential actions, traceable decisions and state changes, reliable persistence/recovery, resource-aware execution, privacy-preserving local records, visible progress and logs, and shared capabilities rather than hidden duplicate implementations.

These general principles do not extend the benchmark-specific temporary 80% processor cap to ordinary chat/RPG inference.

## 4. Department assignments

### QC — documentation correction and evidence stewardship

QC retains ownership of `QC_MASTER_REGISTER.md` and its evidence statuses. No new broad scan is requested.

QC should update the master register, QC Design Review Input and PR #17 description to:
1. Record the user's provenance clarification: Source Recovery 01 was deliberately targeted and Follow-up 02 was a separate fixed-path collection. Remove the stale statement that PM has not yet been informed.
2. Mark processor-ceiling configurability as **owner-ratified**: mandatory on every benchmark path, user-editable percentage, 80% default, benchmark-only scope.
3. Incorporate the user's corrections to memory checkpoint semantics, benchmark-only cap scope and the two-axis capability map.
4. Separate accepted requirements, design proposals, open decisions and unverified target behaviour.
5. Correct the Qwen menu count wording if the current register conflates numbered actions with the return option.
6. Preserve the distinction between QC's evidence/acceptance role and PM's integrated scope, priority and authorization authority.

Do not modify target files, state, runtime, installer or source implementation. Keep the private Follow-up 02 ZIP and benchmark outputs private. No more legacy archaeology is requested unless Design identifies one specific evidence-dependent question that blocks a requirement.

### Design — comprehensive product goal-line

Produce **LocalAI Comprehensive Product Goal-Line and System Design v0.1**.

It must define the complete intended product rather than the existing launcher cleanup. Cover complete product structure/workspaces, user experience and journeys, shared services/authority boundaries, controller and memory destinations, benchmark generator/runner/resource/evidence contracts, capability disposition and roadmap axes, non-functional requirements, privacy/local-first operation, data/state authority, evidence maturity, and first-release boundaries.

The first usable release should remain constrained to fixed workflows and deterministic campaign generation over an approved, manageable condition set, with reliable single-module benchmark execution and fixed/simple pipeline paths as justified by evidence. Keep adaptive controller behaviour and the full session-memory architecture as end-state destinations unless the goal-line expressly justifies a small first-release slice.

Every requirement should have a stable ID, authority/source classification (owner requirement, accepted decision, design recommendation, unresolved decision or future possibility), scope, acceptance criterion, evidence traceability, owner, dependency and roadmap status. Show the three views in section 3.1 separately. Include the user corrections in this decision. Submit the complete document to PM for review; do not send it to Engineering as an approved architecture before PM acceptance.

### Engineering — onboard now, architecture gated

Engineering is now onboarded for orientation. Its first assignment is read-only familiarization with the current PM State, Continuity Context, QC Master Register, QC Targeted Follow-up 02 Assessment and the Design Goal-Line brief when available.

Engineering may raise specific feasibility contradictions or missing technical facts to PM, but must not:
- choose the product architecture before PM accepts the Design goal-line;
- re-scope first release or redefine product requirements;
- begin code, branch, implementation plan, target operation, runtime, inference or benchmark work;
- treat the current launcher as the product blueprint.

After PM accepts the goal-line, Engineering will receive a separate assignment to turn it into implementation architecture, interfaces/contracts, migration/recovery designs and bounded work orders. Executioner remains the implementation owner for bounded, explicitly ordered work; Engineering does not replace the QC independence gate.

## 5. PM decision gates and immediate sequence

1. QC updates its stale documentation and keeps the evidence register current.
2. Design produces Comprehensive Product Goal-Line and System Design v0.1.
3. PM reviews it against owner requirements, source evidence, first-release scope, resource safety, memory/state preservation, privacy and the unresolved-decision register.
4. PM either accepts it, returns specific changes, or accepts it with explicit deferred decisions.
5. Only after acceptance does Engineering produce implementation architecture and bounded implementation orders.
6. QC defines corresponding evidence/acceptance checks independently of the producer.

The stale ExecutionCampaign state remains preserved pending a separate owner/PM recovery decision. Qwen4 remains unqualified pending its own target technical and semantic gates. The uploader SSL issue stays a separate infrastructure item. None of these authorizes unrelated broad scanning or target changes.

**Current authorization:** documentation, read-only orientation and Design goal-line synthesis only. No implementation, target operation, state reset/migration, runtime/model preparation, inference, benchmark/queue, promotion, merge or workstation setting change is authorized.
