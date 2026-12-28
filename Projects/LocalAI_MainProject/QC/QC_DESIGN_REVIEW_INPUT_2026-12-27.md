# QC Design Review Input — capability disposition, memory and document control

**Document ID:** QC-DESIGN-01  
**Status:** QC review criteria and acceptance inputs; includes separately identified owner-ratified requirements but is not an approved architecture specification  
**Owner:** Quality Control  
**Last reviewed:** 2026-12-27  
**Input sources:** UI/Design response supplied by product owner on 2026-12-27; QC Master Register; QC Targeted Follow-up 02 report blob 504bbb9ceab73843f27d5ebeb651c084528444a5

## 1. Purpose and authority

This document translates the supplied Design recommendations into testable QC criteria. It does not authorize implementation or independently approve product architecture. PM consolidates design decisions; the owner resolves any PM/QC disagreement under the project governance rules.

The next release remains one coordinated preparation and delivery effort: accepted benchmark semantics, redesigned/decluttered UI, and a constrained deterministic campaign generator with runner integration. The initial generator scope is single-module testing and may include a simple two- or three-stage pipeline.

## 2. Capability disposition framework

Design recommendation: classify each atomic functional capability under exactly one primary disposition:

1. **Retain as-is:** existing capability meets its target requirement and can be reused without behavioural change.
2. **Retain and integrate differently:** useful mechanics remain, but orchestration, entry point or integration changes.
3. **Redesign:** the capability is still needed but its user contract, workflow or architecture should change materially.
4. **Replace:** current implementation is unsuitable for the required capability and a new implementation is preferred.
5. **Archive:** no active next-release requirement depends on it; preserve source/history/evidence without keeping it in the active experience.
6. **New capability:** the target capability does not exist in a reusable form and must be introduced.

**Roadmap status is a separate axis**, not a seventh disposition. Assign each capability exactly one roadmap status: **First release; Later release; Deferred; Future possibility.** A retained capability may be deferred; a redesigned capability may be required in the first release. Never combine disposition and roadmap priority into one classification.

Each disposition row should include:
- Stable capability ID and plain-language purpose.
- Current source path/version/hash or an explicit "no current implementation".
- Exact target requirement IDs.
- Evidence maturity (repository, CI, package, target, runtime, semantic).
- Disposition and rationale.
- Dependencies, risks and affected data/state contracts.
- Design owner and downstream Engineering handoff.
- QC acceptance check or explicit evidence gap.

Treat modules as containers, not atomic capabilities. A module may contain capabilities with different dispositions. QC should challenge unsupported "retain as-is" claims, but Engineering decides whether retention requires an adapter, modification or replacement.

## 3. Tiered, event-based memory architecture

### 3.1 Proposed levels and source authority

| Level | Representation | QC authority rule |
|---|---|---|
| 0 | Immutable source archive: full conversation records, exact prompts/responses, timestamps, stage outputs and source references. | Canonical source for reconstructing what was said or executed. Never replaced by summary. |
| 1 | Structured event memory: decisions, facts, state changes, transactions, relationships, corrections and unresolved questions, with source links. | Curated, source-linked event record. Each event identifies its epistemic/authority class, at minimum: reported information, inferred information, verified fact, proposed change or validated state change. Corrections append a new event and preserve the original. Only an appropriately validated event may commit authoritative state in a stateful domain. |
| 2 | Active continuity context: recent conversation, validated state snapshot, active obligations, constraints, open threads and retrieved historical passages. | Rebuildable working projection; not a substitute for Levels 0 or 1. |
| 3 | Indexed long-term memory: searchable chunks, snapshots and distilled records. | Retrieval/discovery layer; claims must resolve to source references before they become authoritative. |

The levels are complementary. They are not four interchangeable copies of equal authority. Level 0 proves what was said or executed, not that every statement was true. If two levels conflict, the system must expose the discrepancy and resolve it against source events and the applicable decision authority, not silently choose the most recent summary.

### 3.2 Proposed preservation contract

A distillation/context-assembly operation must preserve, where applicable:
- Original user obligations and questions.
- Explicit constraints, prohibitions and instructions still in force.
- Numbers, names, dates, relationships and units.
- Important negations and qualifiers.
- Facts versus assumptions, inferences and hypotheses.
- Unresolved disagreements, unknowns and pending decisions.
- Source references sufficient to retrieve the original passage or event.

Important user instructions require explicit priority over model-generated condensation. A model must not delete an instruction merely because it is not mentioned in the latest conversation or appears low-salience to a summarizer.

### 3.3 Proposed assembly and recovery rules

Active context should be assembled from multiple sources, such as:
- Recent conversation rounds (the Design proposal suggests approximately five as a default, not a fixed correctness rule).
- Most recent validated state snapshot.
- Applicable user instructions and constraints.
- Open obligations, disagreements and unresolved questions.
- Historical passages retrieved because they are relevant to the current task.

No-recursive-compression rule: a new authoritative distillation must not automatically be based only on a prior summary. It should be derived from original archive events and source-linked records. A prior snapshot may be used as a cache or comparison, not as the sole source of truth.

A corrupted or incomplete continuity snapshot must be rebuildable from source archive and event records. A correction should create a new event/state version and preserve the original record.

### 3.4 RPG checkpoint and conversation-home requirements

The RPG checkpoint schedule must support configurable round checkpoints at rounds **5, 11 and 20**. It must also support a comprehensive checkpoint on the **last round of the user's playing session for that day**, whether or not round 20 has been reached. This is a player-session-end trigger, not an in-world calendar-day boundary. Fictional dialogue must not accidentally trigger it; Design must specify an explicit and reliable session-end signal. The session-end checkpoint must remain independent of the round-based schedule.

The original conversation remains the user's conversational home. Pipeline stage handoffs may have internal execution records or contexts, but the final pipeline response returns to the originating conversation and the user can continue there naturally.

RPG state changes also require domain validation. Level 0 may record a character saying that a transaction occurred; that utterance alone does not commit the transaction. Inventory, money, chronology, location, relationships and other authoritative state must change only through an appropriately validated event under the RPG state contract.

### 3.5 Proposed QC acceptance tests

| Test | Expected result |
|---|---|
| Early critical instruction followed by many unrelated turns | Instruction remains active or is retrievable with its original source reference. |
| Negation test ("do not change X") | Negation and target object survive distillation exactly. |
| Numeric/date/unit test | Values, units, dates and relationships remain exact; conversions are explicitly marked. |
| Fact/assumption conflict | Facts, assumptions, inferences and unknowns remain distinct. |
| Contradictory state updates | Conflict is exposed; previous event is not silently overwritten. |
| Correction test | Correction is appended and linked to the corrected source; historical record remains available. |
| Snapshot corruption test | Level 2 continuity can be regenerated from source/event records. |
| Retrieval provenance test | Retrieved statement points to the exact underlying source passage/event. |
| User-instruction priority test | A still-applicable instruction is not removed by model-generated relevance pruning. |
| Epistemic/state-commit test | Reported, inferred, verified, proposed and validated events remain distinct; unvalidated dialogue does not commit authoritative RPG state. |
| RPG round-checkpoint test | Configured fifth-, eleventh- and twentieth-round checkpoints trigger at the correct round boundaries. |
| RPG session-end test | A comprehensive checkpoint is created on the last round of the player's session for that day, including sessions ending before round 20; ordinary fictional dialogue does not trigger it. |
| Originating-conversation test | Pipeline output returns to the originating chat; internal stage records do not force the user into detached conversations. |

The precise archive format, storage quotas, privacy controls, retention and deletion policy, event schema, conflict-resolution rules and retrieval model remain design decisions. QC should not fill those product decisions by assumption.

## 4. Owner-ratified benchmark processor policy and QC acceptance

### 4.1 Accepted owner requirement

**Owner requirement ratified 2026-12-27:**
- Every benchmark execution path must pass through central processor-policy enforcement.
- The maximum processor-performance percentage is owner-configurable through Settings, with an initial default of **80%**. The owner may change the numerical value, for example to 90%.
- This is a mandatory benchmark execution policy. It does **not** impose a universal CPU ceiling on ordinary assistant chat or RPG inference.
- AC and DC are handled independently. For each side, the applied maximum is the lower of the configured ceiling and that side's stricter pre-existing value.
- Before changes, the policy must journal the original AC/DC values and active scheme. It must verify effective values after changes, detect external changes, restore the exact original values safely, and record the requested value, actual applied values and restoration outcome.

The 80% value stored in the existing campaign state is historical execution configuration, not a hardcoded product rule. The supported numerical range and input validation are open design details.

### 4.2 QC acceptance implications and implementation status

A single shared benchmark execution-policy boundary must cover single-module tests, generated campaigns, pipeline campaigns, retries, resumed jobs and failure/cancellation exits. UI routes may not invoke underlying benchmark execution around or below that boundary.

Follow-up 02 demonstrates resource-policy mechanics in the ExecutionCampaign route. It does **not** prove that every benchmark route currently passes through the same boundary. Universal implementation coverage remains unverified and must be tested.

QC acceptance should cover: policy setup and journal failure; independent AC/DC computation; effective-value readback; normal success; cancellation; process and runtime failures; failed cleanup; crash recovery; external setting changes and conflict handling. A detected external modification must not be silently overwritten during restoration; the conflict and recovery result must be visible and recorded.

### 4.3 Additional QC recommendations for Design consideration

- Freeze the selected percentage and policy/configuration revision for each executing campaign so a Settings change cannot silently alter a campaign already in progress.
- Record requested percentage separately from actual AC/DC values and the restoration outcome.
- Do not start benchmark work when the policy cannot be acquired, applied or verified.
- Preserve any pre-existing stricter AC/DC value; do not flatten the two sides to one shared number.

These are QC acceptance recommendations refining the owner requirement; the precise setting range and conflict-recovery user interaction remain Design decisions. The processor ceiling is operational resource policy, not a semantic-quality score. Output quality remains the primary model/pipeline evaluation; elapsed time and token speed are secondary telemetry.

## 5. Document status and provenance standard

### 5.1 Controlled-document header

Proposed header fields:
- Document ID
- Status
- Owner
- Last reviewed
- Source revision (branch + commit, package/version, or exact installed hash as applicable)
- Scope
- Supersedes / Superseded by
- Related requirement IDs

Allowed status values:
- authoritative
- draft
- historical
- superseded
- proposed
- implementation evidence

A document may be authoritative only within its stated scope and source revision. A historical document remains preserved but must not be presented as current instruction.

### 5.2 Stable requirement traceability

Every requirement should have one stable ID and at least:
- Requirement statement.
- Source/authority (owner instruction, PM decision, accepted design, policy).
- Acceptance criterion.
- Responsible department.
- Current status.
- Supporting/contradicting evidence references.
- Validation method/test and result.
- Related implementation/PR/package/installed revision.

Do not create near-duplicate statements in separate departmental handoffs. Link to the controlling requirement ID and record only the local interpretation.

### 5.3 Documentation index

A central index should list canonical path, title, document ID, status, owner, last-reviewed date, source revision, related requirement IDs and supersession links. Older documents should remain available but be clearly marked historical or superseded. The index itself needs a named owner and update policy.

## 6. Evidence maturity vocabulary

QC recommends that every project report distinguish these evidence levels explicitly:

1. **Repository presence:** file/path exists in a specified branch/commit.
2. **CI/source-test success:** named test suite passed against a specified source revision.
3. **Package/build artifact:** an artifact was produced and identified by hash.
4. **Target installation:** exact file/package is present on the target with matching hash.
5. **Runtime/lifecycle verification:** the installed component executed and its expected identity/behaviour was observed.
6. **Semantic qualification:** actual output quality/task obligations were assessed against an approved rubric, with review provenance.

These levels are not interchangeable. Repository presence does not prove installation; CI does not prove target operation; API smoke does not prove semantic quality; job completion does not prove response completeness.

## 7. Requested design/PM disposition

The comprehensive Design deliverable is **LocalAI Comprehensive Product Goal-Line and System Design v0.1**. It must cover the complete intended product and user experience, not merely a replacement launcher. At minimum, it must define:
- The complete product structure/workspaces and shared services, including their authority boundaries.
- Model/runtime, workflow/controller, memory/context and RAG responsibilities and destinations.
- An atomic capability map with the independent functional-disposition and roadmap-status axes above.
- The memory/state authority contract, preservation and checkpoint requirements, privacy and recovery.
- The generator, runner, shared execution-policy and evidence contracts.
- The full end-state versus the constrained first-release boundary.
- Stable requirement IDs with traceability to owner instructions, QC evidence, current implementations, acceptance criteria and open decisions.

The owner-approved processor requirement and specific RPG/session/home requirements above must be marked as accepted owner requirements. The exact product architecture, numerical range for the processor setting, session-end signal design, detailed memory schema/storage policy and other unresolved choices must remain identified as design decisions or recommendations until accepted.

**Governance gate:** PM reviews the completed goal-line, reconciles scope/dependencies and explicitly accepts it or returns it for revision. Engineering is orientation-only before that acceptance. It may identify specific technical contradictions or missing facts from the project records, but must not choose product architecture, redefine scope, code or begin implementation planning. No implementation authorization is created by this QC review input.
