# LocalAI — Master QC Register

**Owner:** Quality Control  
**Last consolidated:** 2026-12-27
**Document ID:** QC-MASTER-01
**Status:** Working authoritative QC register (not a release acceptance report)
**Source revision reviewed:** Follow-up 02 report blob `504bbb9ceab73843f27d5ebeb651c084528444a5` on `uploaderworkaround`; Source Recovery 01 inventory on QC branch.  
**Status:** Working register; not a release acceptance report  
**Release focus:** one coordinated release-preparation effort culminating in a constrained deterministic campaign generator/runner integration and a redesigned, decluttered UI.

## 1. Scope and rules

QC evaluates the mechanics needed by the next release. It does not attempt to certify every legacy menu item or preserve obsolete navigation. A legacy menu path is retained as a diagnostic locator only when it identifies a relevant underlying capability.

The first generator rollout is expected to support single-module benchmark testing and may support simple two- or three-stage pipelines. It is not required to deliver an unrestricted adaptive controller.

Use explicit evidence labels:
- **Evidence:** directly observed source, archive record, hash or user report. Identify which.
- **Assumption:** plausible but not verified.
- **Inference:** conclusion derived from evidence.
- **Unknown:** evidence not presently available.
- **Requirement:** explicit project-owner or authorized project constraint.
- **Recommendation:** QC proposal, not authorization.
- **Decision:** authorized resolution and its authority.

PM owns consolidated project direction. QC retains independent acceptance/rejection authority within assigned QC scope. If PM and QC disagree on a QC finding, neither unilaterally overrides the other; the user resolves after reviewing both cases. Department investigations are requested through PM authorization.

## 2. Source and provenance guardrails

### 2.1 Source Recovery 01 was a targeted scan

**Evidence:** Source Recovery 01 collected 241 selected files from a fixed set of paths and related backup candidates: 179 from Backups, 52 from Config and 10 from Launcher. It examined 478 backup candidates. It did not create a complete inventory of C:\LocalAI.

**User addendum:** The user has not yet informed PM how that file collection was produced. The user intends to explain in the next PM communication that it was a targeted scan. Until that communication occurs, QC must not imply PM already knows this provenance detail.

**Requirement for all consumers:** Do not use the 241-file CSV as a complete workspace manifest, as an exhaustive list of installed files, or as evidence that an unlisted file is absent. It is a scoped hash inventory only.

### 2.2 Repository source and installed target are separate

A GitHub branch snapshot is not proof of the installed file version. A package, a branch, an installer payload and the user's current workspace must each be identified by exact path and hash before conclusions are transferred between them.

PR #17 remains open and unmerged at the time of this register. It publishes the Source Recovery 01 inventory and handoff. This register is QC documentation, not implementation authorization.

## 3. Master finding register

| ID | Area | Current QC status | Finding and evidence | Next QC action / release relevance |
|---|---|---|---|---|
| QC-01 | Campaign Center caller/callee | **Confirmed local source defect** | Source Recovery 01 records local BenchmarkCampaigns/run.ps1 SHA-256 8542774611a71f8ff8957b3f171f543fce9c2d01ff89a504cbe4c60fce3d38f0. It calls PipelineRunner with -OpenBenchmarkCampaign. The paired local PipelineRunner/run.ps1 SHA-256 is 60b554cc85080cf876bf7e2a221b0f218400e72af85710d08bdeaf7b512ba8d3 and declares/dispatches -CampaignOnly. This explains the reported parameter error for that local pair. | Retain as a legacy integration/source-lineage defect. For the next release, verify the new dispatcher-to-runner contract as one versioned package. Do not spend effort repairing old navigation unless PM says it blocks required testing. |
| QC-02 | Execution Campaign state/manifest mismatch | **Cause identified; fail-closed protection behaves as designed; recovery decision open** | Follow-up 02 reports the exact target state: 150,795 bytes, SHA-256 `dacae5f3181ff6d107c7417d361c3b45a064374f00139e4a752962d52301fd71`, SchemaVersion 1, CampaignId `LocalAI_Execution_Campaign_v0.5`, Status `Prepared`, JobsCount 72, stored ManifestSHA256 `644de90c5cbf8c664638dde25a79501f911794c6f98b9ecd6a496df20dfbc894`, RunnerSHA256 `bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5`. Source Recovery 01 inventory identifies the stored manifest hash as the historical backup at `Backups/LocalAI_ExecutionCampaign_v0.5/20261227-081834-259/Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json`; the current installed manifest is `adc84d11fde704bbc909cd4fcf4d3433f5618b9a4e6c8dfb05d1e62c8c5c727c` (last write 2026-12-27 07:18:21 UTC). The active engine recomputes the manifest SHA and rejects a mismatch. The stored RunnerSHA also matches the older engine backup. | This is a stale state bound to a prior manifest/engine snapshot, not evidence that the guard is defective. Preserve it. PM/user must authorize whether to archive and initialize a new state or define a migration. Do not edit, reset or overwrite it during QC. |
| QC-03 | Atomic JSON writer load path | **Resolved for active target source; earlier backup was incomplete** | Follow-up 02's collected active `ExecutionCampaignEngine.ps1` sets `ECJsonUtilityPath` to `Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1`, checks that the path exists, dot-sources it, and verifies `Get-Command Write-LocalAIJsonAtomically` succeeds before continuing. It later dot-sources `TemporaryProcessorCeiling.ps1`. The helper's journal writer calls `Write-LocalAIJsonAtomically`. The earlier dated backup inspected in Source Recovery 01 omitted the utility import, which produced the false-positive suspicion. | Close as a target dependency defect. Preserve the explicit load and function-existence gate in any retained/new execution host. CI/source review is not a substitute for target installation verification. |
| QC-04 | Qwen35Inference source / experimental runtime path | **Target source recovered; module v0.2.10 confirmed** | Follow-up 02 embeds the target-installed `Qwen35Inference/module.json` and `run.ps1`. The module manifest is version 0.2.10 and requires `Qwen4RustingStrataLifecycle.ps1`. The entry point explicitly dot-sources both Qwen3.6 and Qwen4 lifecycle adapters and declares separate Qwen4 1.8.9 gate/state/run paths. The target source has 25 visible menu choices (including the return option), with 25 numbered actions plus the return option, including distinct Qwen3.6 stable, experimental, 1.8.9 and Qwen4 paths. | The old menu is a locator, not a preservation target. For the new UI, separate model/runtime capabilities and their qualification status visibly. Do not conflate Qwen3.6 experimental runtime build with the Qwen4 1.8.9 path. |
| QC-05 | Qwen4 preparation and lifecycle | **Preferred 1.8.9 route identified; target qualification remains unproven** | The target Qwen module's `Get-RustingStrata189Qwen4ModelDefinition` requires `PreferredRuntimeId = RustingStrata-1.8.9-Vulkan`, verifies exact runtime path/hash against the runtime registry, verifies both GGUF shard identities, verifies external PLE path/size/hash, and pins the technical profile (4096 context, Q8 KV, four CPU threads, one parallel request, disk PLE, port 8081). Menu option 22 performs three technical API smoke requests followed by unload/stop; option 23 recovers/stops the exact owned server. Options 24/25 are a separate PolyStrata v0.2.20-poly.16 AMD HIP staged-comparison build/benchmark route. Qwen3.6 experimental Strata options are separate again. | The previous confusion is explained by several runtime routes sharing one menu. The first Qwen4 feasibility path does not require the separate PolyStrata build. Keep target status Unqualified until actual target smoke, unload and stop evidence is reviewed. Review stale guardrails against the exact 1.8.9 path, not against PolyStrata prerequisites. |
| QC-06 | Pipeline same-model sequence / #7 → #3 | **No general engine defect established** | User identifies old current-release menu route #7 → #3 as the route associated with the remembered “run both pipelines” sequence. Archive evidence independently shows 22 of 39 primary pipeline attempts dispatched more than one distinct model; 14 used one model; 3 had no dispatch. Heterogeneous routes are real in the archived executions. | Treat #7 → #3 only as a locator for the old workflow. Verify reusable stage-model binding, model-switch ownership/verification, handoff and stage-result mechanics needed by the generator. Do not certify old menu numbering or assume the whole PipelineRunner is defective. |
| QC-07 | TaskScale / SequentialDrift scene identity | **Resolved substantive discrepancy** | All four requested earlier/later scene files were recovered with exact recorded hashes. Parsed JSON objects are identical; whole-file hash differences are due to LF versus CRLF line endings. | Preserve raw file hashes in historical run provenance. Canonical content identity may normalize line endings. No substantive scene-version split is supported by recovered content. |
| QC-08 | Phi preset-condition labels | **Methodological limitation confirmed** | The historical Phi generation profile (SHA-256 71a9c922dd4f03ec78c27a0d016c8cdc338ce324f8899fd1edf282aafd97b070) defines four separately named preset IDs with the same sampler values, including temperature 0.0. The profile notes describe prompt/stage differences, not sampler differences. | Do not report these as four different sampler experiments. Generator must distinguish condition identity from human-readable label and store effective serialized request settings. |
| QC-09 | Duplicate archive entries | **Resolved for archive reconciliation** | 36 identical-content path groups were identified: 18 matched-pilot JSON records and 18 TXT renderings, each with three archive copies. | Count canonical RunIds/attempts, not archive paths. Preserve duplicate paths as provenance/mirroring metadata. |
| QC-10 | Stage completion vs response finish | **Evidence discrepancy confirmed** | Four stages marked Completed have finish_reason=length; 15 of 85 dispatched responses finish with length. | Stage lifecycle completion must not imply semantic/output completion. Generator/evidence model must retain finish reason, truncation state and output integrity. |
| QC-11 | Universal benchmark processor ceiling | **Universal enforcement binding; configurable-value refinement proposed** | User requires the processor-performance ceiling to be applied centrally to every benchmark execution path. Current campaign manifest records 80% and exact restoration. Design proposes making the percentage an ordinary owner-configurable resource-policy setting with initial default 80%, rather than a hardcoded constant. Existing stricter AC/DC limits must never be raised by LocalAI. This configurability proposal has not yet been explicitly ratified by the owner. | Preserve mandatory shared-boundary enforcement across single-module runs, generated campaigns and pipelines. Pending owner ratification, treat 80% as the current default. If configurability is approved, freeze the requested value into campaign metadata, apply each AC/DC value as no higher than both the configured ceiling and its original stricter value, read back/verify, journal before writes, restore exact original values, detect external changes, and record requested and actual applied values plus restoration outcome. UI/Design and Engineering own design/implementation consolidation. |
| QC-12 | Qwen runtime smoke vs qualification | **Qualification boundary established** | RustingStrata 1.8.9 produced three visible marker responses with stop, but request settings differ from 1.8.8 tests. | Treat as technical API smoke only, not semantic qualification and not controlled proof of runtime-version superiority. |
| QC-13 | GitHub uploader SSL | **Open; independent infrastructure issue** | User/PM report SSL transport failure. No full trace, endpoint or certificate context in archive package. | Keep separate. Do not block private evidence review or infer a benchmark defect. |
| QC-14 | Thermal instrumentation | **Measurement limitation established** | TaskScale/Drift harness records timer-based pacing and does not measure CPU temperature or GPU VRAM. User reports temperatures in low 80s since cap; this is not archive-verified telemetry. | Preserve cooldown/pacing as operating policy. Do not make unsupported temperature/VRAM claims. Universal cap requirement is recorded separately at QC-11. |
| QC-15 | Deterministic randomized campaign generator | **Required capability gap / next-release scope** | Current execution foundations have manifests, serial jobs, checkpointing, per-stage execution evidence and some model switching. No randomized generator is established in reviewed sources. | Design should generate a fully materialized manifest from approved catalogue/constraints and recorded seed; runner then executes deterministically without additional random decisions. Start with single-module conditions and optional simple 2–3 stage pipelines. |
| QC-16 | Provenance completeness | **Systemic evidence gap** | Run records have detailed per-stage request/response identities, but source version, exact pipeline definition hash and immutable scene/rubric identity are not consistently bound across historical run classes. | New generator/runner must stamp source/runner hash, manifest hash, scene/rubric identity and effective request payload per attempt/stage. Keep missing historical values unknown. |

## 4. Archive findings retained as quantitative evidence

From the private benchmark archive intake and raw JSON reconciliation:

- ZIP: 321 entries including the seven additional Benchmark handoff files; original 299-file set reconciles with its manifest.
- Original source set: 299 files; 146 JSON files parse.
- 39 primary pipeline attempts: 17 Completed, 22 Failed.
- 90 stage records: 74 Completed, 11 Truncated, 5 Failed.
- 85 dispatched stage requests: 70 stop, 15 length.
- 22 attempts contain more than one distinct dispatched model identity; 14 contain one; 3 do not dispatch a generation.
- Matched v0.16.0 pilot: 18 jobs, 12 completed, 6 failed, 24 actual stage dispatches against 51 planned.
- Five of six failures are pre-dispatch strict-context rejections; one is a dispatched output-contract failure.
- TaskScale: 7 attempts; SequentialDrift: 7 attempts; all CompletedWithLimit and none fully qualified.

Duplicate copies, planned work, failed pre-dispatch jobs, generation attempts and stage generations must remain distinct in the ledger.

## 5. New-release QC acceptance focus

QC will assess reusable mechanics, not old menu polish:

1. **Deterministic campaign generation:** accepted catalogue/schema, condition and repetition semantics, reproducible seed, complete materialized manifest, uniqueness and no silent condition collisions.
2. **Single-module execution:** exact model/runtime/profile/scene identity, effective request settings, output/finish validation, append-only evidence and recovery.
3. **Simple pipelines:** explicit per-stage model binding, verified model switching, handoff contracts, stage checkpoints, finish reason and output integrity.
4. **Universal resource policy:** mandatory temporary 80% ceiling around all benchmark work, safe restoration, recovery journal and execution audit.
5. **Campaign state integrity:** exact manifest identity, restart/recovery semantics, preserve old evidence and no silent state overwrite.
6. **Redesigned UI:** menu restructuring is a separate design deliverable, delivered with the generator release. QC will check that UI paths cannot bypass the shared execution boundary.

The generator need not be an adaptive controller, arbitrary graph authoring system or fully generalized orchestration platform in its first rollout.

## 6. Targeted Follow-up 02 — completed

The user ran the fixed-path, read-only collector and published `QC_TARGETED_FOLLOWUP_02_REPORT.md` on `uploaderworkaround` (blob `504bbb9ceab73843f27d5ebeb651c084528444a5`, collected 2026-12-27 18:40:51 UTC). It collected 26 source files and 2 runtime-state files; 3 requested paths were absent. No recursive scan was performed.

Key outcomes:
- Active ExecutionCampaignEngine explicitly loads and verifies StandaloneBenchmarkUtilities before TemporaryProcessorCeiling; QC-03 is resolved.
- The actual state is bound to the historical manifest/engine snapshot; QC-02 diagnosis is complete, but state recovery/migration remains an owner/PM decision.
- The actual Qwen35Inference target module is v0.2.10, and its preferred Qwen4 route uses RustingStrata 1.8.9; PolyStrata is a separate AMD HIP comparison path. Qwen target qualification remains unproven.
- Missing `ExecutionCampaignCenter` files and `Qwen36SemanticCampaign.ps1` are stale collector requests rather than proven missing runtime dependencies: the target has `BenchmarkCampaigns`/`ExecutionCampaign`, and Qwen module v0.2.10 does not list the Qwen36 semantic file as a RequiredPath.

**Source package limitation:** The Markdown report contains selected source text and state identity summaries. Its companion private ZIP contains the full collected state/source payload and remains private. QC has not independently examined that ZIP in this cycle; where full local binary/source hashes are needed, rely only on the published report and previously inventoried hashes, or request the exact inventory separately.

The final reconciliation is recorded in `TargetedFollowup02/QC_TARGETED_FOLLOWUP_02_ASSESSMENT.md`. Design-related proposed QC acceptance criteria are recorded separately in `QC_DESIGN_REVIEW_INPUT_2026-12-27.md`.

## 7. Design review inputs — proposed, not implementation authorization

The UI/Design response introduces useful principles. QC accepts them as review criteria and proposed requirements, not as owner-approved architecture decisions unless separately ratified.

### 7.1 Capability disposition map

Every atomic functional capability in the next-release scope should receive one primary disposition: **Retain as-is; Retain and integrate differently; Redesign; Replace; Archive; New capability.** Each row should identify current source/revision where applicable, target requirement IDs, evidence, rationale, dependencies, design owner and proposed acceptance test. Do not classify a whole module as one capability when it contains several independent capabilities. QC will assess classification completeness and traceability; Engineering decides implementation shape after PM consolidation.

### 7.2 Tiered, event-based memory — proposed design requirement family

The proposed four levels are complementary representations, not equal-authority copies:
- **Level 0 — Immutable archive:** source conversation history, exact prompts/responses, timestamps, stage outputs and references. Summaries must never replace this source.
- **Level 1 — Structured event memory:** source-linked decisions, state changes, facts, transactions, relationships, corrections and unresolved questions. Corrections should be appended as events, not silently rewritten into history.
- **Level 2 — Active continuity context:** a rebuildable projection assembled from recent conversation, latest validated state, active obligations/constraints, unresolved threads and retrieved history.
- **Level 3 — Indexed long-term memory:** searchable chunks and distilled records that point back to source events/passages; an index is a discovery mechanism, not the authority for resolving conflicts.

Proposed memory acceptance checks: (a) immutable source remains retrievable; (b) active context can be rebuilt without summarizing a prior summary; (c) user obligations, prohibitions, numbers, names, dates, units, relationships, important negations, fact/assumption distinctions, disagreements, unknowns and source references survive distillation; (d) still-applicable user instructions cannot be dropped solely by model relevance scoring; (e) a corrupted snapshot can be regenerated from source records; and (f) retrieved claims retain source provenance. The exact retention/privacy/deletion policy and event schema remain design decisions.

### 7.3 Processor-policy refinement

Mandatory central enforcement on every benchmark route remains the owner requirement. UI/Design proposes an owner-configurable percentage with an initial default of 80%, rather than a hardcoded 80% constant. QC supports the separation between mandatory application and configurable value, subject to owner ratification. If approved, no AC/DC value may be raised above its stricter original value; the requested setting, actual applied AC/DC values, active scheme identity, restoration outcome and policy revision must be recorded. The value should be frozen for each campaign so a mid-run settings edit cannot silently change execution conditions.

### 7.4 Documentation and requirement traceability

Proposed controlled-document header fields: stable Document ID, Status (`authoritative`, `draft`, `historical`, `superseded`, `proposed` or `implementation evidence`), Owner, Last Reviewed, exact Source Revision, scope and supersession links. Stable requirement IDs should link to source, acceptance criterion, owner, current evidence status and relevant test/PR/artifact. A central documentation index should show canonical location, status, owner and supersession relationship. Historical material is retained but must not masquerade as current instruction.

### 7.5 Evidence maturity vocabulary

Every claim should distinguish, at minimum: **repository presence; CI/source-test success; package/build artifact; target installation with matching hash; runtime/lifecycle verification; semantic qualification.** These are separate evidence levels. A file existing in GitHub does not prove installation; CI passing does not prove target operation; API smoke does not prove task quality; a completed job does not prove a complete response.

## 8. Explicit non-decisions

This register does not authorize:
- target file modification, installation, runtime start/stop, model inference or benchmark execution;
- state reset, overwrite, migration or deletion;
- runtime acquisition or experimental Strata builds;
- PR merge or implementation;
- publishing raw benchmark archive, runtime-state JSON, private RPG content, credentials or machine-local operational records;
- preserving or repairing obsolete menu options merely to make the old UI look consistent.

The next release remains a coordinated benchmark-semantics, UI/workflow design and deterministic generator preparation effort, with implementation to be consolidated by PM and Engineering after QC and UI/Design inputs.
