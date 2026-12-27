# QC Design Review Input — capability disposition, memory and document control

**Document ID:** QC-DESIGN-01  
**Status:** Proposed cross-department QC review criteria; not an approved architecture specification  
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
| 1 | Structured event memory: decisions, facts, state changes, transactions, relationships, corrections and unresolved questions, with source links. | Curated, source-linked event record. Corrections append a new event and preserve the original. |
| 2 | Active continuity context: recent conversation, validated state snapshot, active obligations, constraints, open threads and retrieved historical passages. | Rebuildable working projection; not a substitute for Levels 0 or 1. |
| 3 | Indexed long-term memory: searchable chunks, snapshots and distilled records. | Retrieval/discovery layer; claims must resolve to source references before they become authoritative. |

The levels are complementary. They are not four interchangeable copies of equal authority. If two levels conflict, the system must expose the discrepancy and resolve it against source events and the applicable decision authority, not silently choose the most recent summary.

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

### 3.4 Proposed QC acceptance tests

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

The precise archive format, storage quotas, privacy controls, retention and deletion policy, event schema, conflict-resolution rules and retrieval model remain design decisions. QC should not fill those product decisions by assumption.

## 4. Processor resource-policy refinement

### 4.1 Binding invariant

**Requirement already established by the owner:** every benchmark execution path must pass through central processor-policy enforcement. Single-module tests, generated campaigns and pipeline campaigns may not bypass it.

### 4.2 Design proposal awaiting owner ratification

Design proposes:
- An owner-configurable numerical maximum processor-performance percentage.
- Initial default: **80%**.
- Example user settings: 80%, 90% or 100%.
- The setting belongs in central resource-policy configuration, not as repeated hardcoded menu logic.
- Existing stricter AC/DC limits must never be raised by LocalAI.

QC supports the separation between mandatory central application and configurable value. The universal enforcement invariant remains binding. The configurable-value refinement is proposed pending explicit owner ratification; do not silently change the requirement baseline.

### 4.3 Proposed acceptance criteria if ratified

1. A single central setting supplies the requested percentage to every benchmark execution boundary.
2. The setting is validated and its configuration revision is captured in the campaign/attempt.
3. The requested percentage is frozen for a campaign once execution begins; changing the setting applies to later campaigns, not half of a running campaign.
4. For each AC/DC side, LocalAI must not apply a value higher than the configured request or the stricter original value.
5. The active scheme identity and exact pre-change AC/DC values are journaled before any change.
6. Applied AC/DC values are read back and verified before model work.
7. Original values are restored and verified after success/failure; crash recovery and external-change conflict detection remain in force.
8. Evidence records requested percentage, actual applied AC/DC values, source configuration revision, application verification and restoration outcome.

The processor ceiling is a resource/thermal policy, not a semantic-quality score. Output quality remains the primary model/pipeline evaluation; elapsed time and token speed are secondary operational telemetry.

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

QC recommends that Design provide:
- A capability disposition matrix covering every atomic capability in the proposed release.
- A memory architecture diagram and data/source authority model.
- A distillation preservation contract and representative regression cases.
- A central resource-policy UI/configuration proposal with the 80% default and owner-configurability marked as pending owner approval.
- A document index and requirement traceability approach.

PM should reconcile the proposals, determine which become approved requirements, and pass the consolidated package to Engineering. No implementation is authorized by this QC review input.
