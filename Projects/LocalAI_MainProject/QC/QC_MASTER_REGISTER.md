# LocalAI — Master QC Register

**Owner:** Quality Control  
**Last consolidated:** 2026-12-27
**Document ID:** QC-MASTER-01
**Status:** Working authoritative QC register (not a release acceptance report)
**Source revision reviewed:** Follow-up 02 report blob `504bbb9ceab73843f27d5ebeb651c084528444a5` on `uploaderworkaround`; Source Recovery 01 inventory on QC branch.  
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

**Owner clarification (2026-12-27):** Source Recovery 01 was deliberately scoped as a targeted collection. This bounded scope was intentional, not a QC collector error. A full recursive workspace inventory was not specified as a requirement for that collection. Any later need for a whole-workspace inventory is a separate task requiring its own explicit scope.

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
| QC-04 | Qwen35Inference source / experimental runtime path | **Target source recovered; module v0.2.10 confirmed** | Follow-up 02 embeds the target-installed `Qwen35Inference/module.json` and `run.ps1`. The module manifest is version 0.2.10 and requires `Qwen4RustingStrataLifecycle.ps1`. The entry point explicitly dot-sources both Qwen3.6 and Qwen4 lifecycle adapters and declares separate Qwen4 1.8.9 gate/state/run paths. The target source has **25 numbered actions plus one return option**, including distinct Qwen3.6 stable, experimental, 1.8.9 and Qwen4 paths. | The old menu is a locator, not a preservation target. For the new UI, separate model/runtime capabilities and their qualification status visibly. Do not conflate Qwen3.6 experimental runtime build with the Qwen4 1.8.9 path. |
| QC-05 | Qwen4 preparation and lifecycle | **Preferred 1.8.9 route identified; target qualification remains unproven** | The target Qwen module's `Get-RustingStrata189Qwen4ModelDefinition` requires `PreferredRuntimeId = RustingStrata-1.8.9-Vulkan`, verifies exact runtime path/hash against the runtime registry, verifies both GGUF shard identities, verifies external PLE path/size/hash, and pins the technical profile (4096 context, Q8 KV, four CPU threads, one parallel request, disk PLE, port 8081). Menu option 22 performs three technical API smoke requests followed by unload/stop; option 23 recovers/stops the exact owned server. Options 24/25 are a separate PolyStrata v0.2.20-poly.16 AMD HIP staged-comparison build/benchmark route. Qwen3.6 experimental Strata options are separate again. | The previous confusion is explained by several runtime routes sharing one menu. The first Qwen4 feasibility path does not require the separate PolyStrata build. Keep target status Unqualified until actual target smoke, unload and stop evidence is reviewed. Review stale guardrails against the exact 1.8.9 path, not against PolyStrata prerequisites. |
| QC-06 | Pipeline same-model sequence / #7 → #3 | **No general engine defect established** | User identifies old current-release menu route #7 → #3 as the route associated with the remembered “run both pipelines” sequence. Archive evidence independently shows 22 of 39 primary pipeline attempts dispatched more than one distinct model; 14 used one model; 3 had no dispatch. Heterogeneous routes are real in the archived executions. | Treat #7 → #3 only as a locator for the old workflow. Verify reusable stage-model binding, model-switch ownership/verification, handoff and stage-result mechanics needed by the generator. Do not certify old menu numbering or assume the whole PipelineRunner is defective. |
| QC-07 | TaskScale / SequentialDrift scene identity | **Resolved substantive discrepancy** | All four requested earlier/later scene files were recovered with exact recorded hashes. Parsed JSON objects are identical; whole-file hash differences are due to LF versus CRLF line endings. | Preserve raw file hashes in historical run provenance. Canonical content identity may normalize line endings. No substantive scene-version split is supported by recovered content. |
| QC-08 | Phi preset-condition labels | **Methodological limitation confirmed** | The historical Phi generation profile (SHA-256 71a9c922dd4f03ec78c27a0d016c8cdc338ce324f8899fd1edf282aafd97b070) defines four separately named preset IDs with the same sampler values, including temperature 0.0. The profile notes describe prompt/stage differences, not sampler differences. | Do not report these as four different sampler experiments. Generator must distinguish condition identity from human-readable label and store effective serialized request settings. |
| QC-09 | Duplicate archive entries | **Resolved for archive reconciliation** | 36 identical-content path groups were identified: 18 matched-pilot JSON records and 18 TXT renderings, each with three archive copies. | Count canonical RunIds/attempts, not archive paths. Preserve duplicate paths as provenance/mirroring metadata. |
| QC-10 | Stage completion vs response finish | **Evidence discrepancy confirmed** | Four stages marked Completed have finish_reason=length; 15 of 85 dispatched responses finish with length. | Stage lifecycle completion must not imply semantic/output completion. Generator/evidence model must retain finish reason, truncation state and output integrity. |
| QC-11 | Benchmark processor policy and universal enforcement | **Owner requirement ratified; current all-path implementation coverage unverified** | Owner requirement (2026-12-27): every benchmark execution path must pass central processor-policy enforcement. The maximum processor-performance percentage is owner-configurable through Settings, with an initial default of 80% (for example, it may be changed to 90%). The policy applies AC and DC independently: each effective value must be no higher than the configured ceiling or its stricter pre-existing value. Before changes, the policy must journal the original AC/DC values and active scheme; it must read back and verify applied values, detect external changes, restore exact original values safely, and record the requested value, actual applied values and restoration outcome. The 80% value in the existing campaign state is historical execution configuration, not a hardcoded product rule. | Design must specify the supported numerical range and validation. The mandatory policy is benchmark-specific; it does not impose the same CPU ceiling on ordinary assistant chat or RPG inference. The recovered source demonstrates resource-policy mechanics in the ExecutionCampaign route, but does **not** prove coverage of every benchmark entry path. The next release must use one shared execution-policy boundary covering single-module tests, generated campaigns, pipeline campaigns, retries, resumed jobs and failure/cancellation exits; UI routes must not bypass it. QC must test route coverage and safe failure/restoration. |
| QC-12 | Qwen runtime smoke vs qualification | **Qualification boundary established** | RustingStrata 1.8.9 produced three visible marker responses with stop, but request settings differ from 1.8.8 tests. | Treat as technical API smoke only, not semantic qualification and not controlled proof of runtime-version superiority. |
| QC-13 | GitHub uploader SSL | **Open; independent infrastructure issue** | User/PM report SSL transport failure. No full trace, endpoint or certificate context in archive package. | Keep separate. Do not block private evidence review or infer a benchmark defect. |
| QC-14 | Thermal instrumentation | **Measurement limitation established** | TaskScale/Drift harness records timer-based pacing and does not measure CPU temperature or GPU VRAM. User reports temperatures in low 80s since cap; this is not archive-verified telemetry. | Preserve cooldown/pacing as operating policy. Do not make unsupported temperature/VRAM claims. The configurable processor ceiling at QC-11 is mandatory for benchmark execution only; it is not a universal CPU restriction on ordinary chat or RPG inference. |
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
4. **Benchmark processor policy:** Settings-owned configurable maximum processor-performance percentage (initial default 80%), enforced through the single shared benchmark execution boundary. Apply AC/DC independently using the lower of the configured ceiling and each stricter pre-existing value; journal before writes, verify readback, detect external changes, restore safely and record the complete outcome. This policy does not automatically govern ordinary chat or RPG inference.
5. **Campaign state integrity:** exact manifest identity, restart/recovery semantics, preserve old evidence and no silent state overwrite.
6. **Redesigned UI:** menu restructuring is a separate design deliverable, delivered with the generator release. QC will check that UI paths cannot bypass the shared execution boundary.
7. **Plan-versus-execution evidence:** distinguish immutable generated plans from actual execution attempts; record retries, deviations, failures and recovery outcomes without rewriting the plan.

The generator need not be an adaptive controller, arbitrary graph authoring system or fully generalized orchestration platform in its first rollout.

## 6. Targeted Follow-up 02 — completed

The user ran a separate fixed-path, read-only collector and published `QC_TARGETED_FOLLOWUP_02_REPORT.md` on `uploaderworkaround` (blob `504bbb9ceab73843f27d5ebeb651c084528444a5`, collected 2026-12-27 18:40:51 UTC). It collected 26 source files and 2 runtime-state files; 3 requested paths were absent. No recursive scan was performed. Follow-up 02 is a distinct collection, not a continuation that turns Source Recovery 01 into a complete workspace audit.

Key outcomes:
- Active ExecutionCampaignEngine explicitly loads and verifies StandaloneBenchmarkUtilities before TemporaryProcessorCeiling; QC-03 is resolved.
- The actual state is bound to the historical manifest/engine snapshot; QC-02 diagnosis is complete, but state recovery/migration remains an owner/PM decision.
- The actual Qwen35Inference target module is v0.2.10, and its preferred Qwen4 route uses RustingStrata 1.8.9; PolyStrata is a separate AMD HIP comparison path. Qwen target qualification remains unproven.
- Missing `ExecutionCampaignCenter` files and `Qwen36SemanticCampaign.ps1` are stale collector requests rather than proven missing runtime dependencies: the target has `BenchmarkCampaigns`/`ExecutionCampaign`, and Qwen module v0.2.10 does not list the Qwen36 semantic file as a RequiredPath.

**Source package limitation:** The Markdown report contains selected source text and state identity summaries. Its companion private ZIP contains the full collected state/source payload and remains private. QC has not independently examined that ZIP in this cycle; where full local binary/source hashes are needed, rely only on the published report and previously inventoried hashes, or request the exact inventory separately.

The final reconciliation is recorded in `TargetedFollowup02/QC_TARGETED_FOLLOWUP_02_ASSESSMENT.md`. Design-related proposed QC acceptance criteria are recorded separately in `QC_DESIGN_REVIEW_INPUT_2026-12-27.md`.

## 7. Design review inputs and accepted requirements

This section distinguishes owner-approved requirements from QC recommendations and unresolved design details. Inclusion of an accepted requirement does not imply that the current implementation has been shown to satisfy it. The comprehensive product architecture and roadmap remain Design's deliverable, followed by PM's explicit acceptance gate.

### 7.1 Capability disposition and roadmap status are separate axes

Each atomic functional capability must have two independent classifications:

**Functional disposition** (exactly one):
1. **Retain as-is**
2. **Retain and integrate differently**
3. **Redesign**
4. **Replace**
5. **Archive**
6. **New capability**

**Roadmap status** (exactly one):
1. **First release**
2. **Later release**
3. **Deferred**
4. **Future possibility**

A capability's disposition does not determine its delivery priority. For example, a capability may be retained but deferred, or redesigned for the first release. Do not combine both dimensions into one field. Each row should also identify a stable capability ID, purpose, current source/path/version/hash (or explicitly no current implementation), target requirement IDs, evidence maturity, rationale, dependencies, risks, affected data/state contracts, design owner, Engineering handoff and QC acceptance check/evidence gap. Modules are containers, not atomic capabilities.

### 7.2 Tiered, event-based memory and state-authority contract

The four levels are complementary representations, not equal-authority copies:

- **Level 0 — Immutable source archive:** records what was actually said or executed, including original conversation history, exact prompts/responses, timestamps, stage outputs and source references. It is evidence of the utterance or execution, not proof that every statement was true. Summaries never replace it.
- **Level 1 — Structured event memory:** source-linked events distinguish **reported information, inferred information, verified facts, proposed changes and validated state changes**. Corrections append a new event and preserve the original. In stateful domains, only an appropriately validated event may commit authoritative state.
- **Level 2 — Active continuity context:** a rebuildable projection assembled from recent conversation, latest validated state, applicable instructions, active obligations/constraints, unresolved threads and retrieved history.
- **Level 3 — Indexed long-term memory:** searchable chunks and distilled records pointing back to source events/passages. The index is a discovery mechanism, not an authority for resolving conflicts.

Preservation requirements for distillation/context assembly include original user obligations and questions; active constraints/prohibitions; names, numbers, dates, relationships and units; important negations and qualifiers; fact/assumption/inference distinctions; unresolved disagreements and unknowns; and source references. Important user instructions must not be dropped solely by model relevance scoring. Recursive compression is prohibited as the sole source: new authoritative context must derive from original archive events/source-linked records. Corrupt continuity snapshots must be rebuildable from those sources.

**RPG checkpoint requirements:** the checkpoint policy must support configurable round checkpoints at the fifth, eleventh and twentieth rounds. It must also support a comprehensive checkpoint on the last round of the user's playing session for that day, regardless of the current round number. This is a **player-session end** trigger, not an in-world calendar-day boundary; fictional dialogue must not be mistaken for a session-end instruction. Design must define an explicit, reliable session-end signal and make the checkpoint schedule configurable.

**Conversation-home requirement:** the user's original conversation remains the conversational home. Internal pipeline-stage handoffs may have their own execution records, but the final pipeline response returns to the originating conversation so the user can continue there naturally.

QC acceptance checks should cover source retrievability, no summary-only recursion, preservation of obligations/negations/numbers/dates/units, epistemic distinctions, conflict exposure, append-only corrections, snapshot rebuilding, provenance, instruction priority and the RPG checkpoint triggers above. Archive format, quotas, privacy, retention/deletion, event schema and conflict-resolution details remain design decisions.

### 7.3 Accepted benchmark processor-policy requirement and QC acceptance focus

**Owner requirement ratified 2026-12-27:**
- Every benchmark execution path must pass through central processor-policy enforcement.
- The maximum processor-performance percentage is owner-configurable through Settings, with an initial default of **80%**; the owner can change it, for example to 90%.
- The policy is mandatory for benchmark execution. It does **not** automatically impose a CPU ceiling on ordinary assistant chat or RPG inference.
- AC and DC are handled independently. For each side, the applied maximum is the lower of the configured ceiling and that side's stricter pre-existing value.
- The policy must journal original AC/DC values and active scheme before changing settings, verify the effective values after change, detect external changes, restore exact original values safely, and record the requested value, actual applied values and restoration outcome.

The existing campaign state's 80% value is historical execution configuration, not a hardcoded product rule. Design may determine the allowed numerical range and input validation. Capturing the policy revision/requested value per campaign and freezing it for an executing campaign is a QC recommendation for Design to resolve, not an additional owner-approved rule.

**Implementation/evidence boundary:** Follow-up 02 demonstrates resource-policy mechanics in the ExecutionCampaign path. It does not prove that every benchmark entry path is covered. The next release requires one shared execution-policy boundary for single-module tests, generated campaigns, pipeline campaigns, retries, resumed jobs and failure/cancellation exits. No UI route may invoke benchmark execution below or around that boundary. QC must test route coverage, setup failure, readback failure, normal cleanup, cancellation, process failure, crash recovery and external-change conflict handling. On a detected external modification, cleanup must not silently overwrite it; the conflict and recovery outcome must be recorded.

The supported percentage range remains a design decision. The exact conflict-recovery interaction is also a design detail, subject to the safety requirement that an external change is not silently overwritten.

### 7.4 Benchmark generator, runner and evidence contracts

QC recommends that Design keep four responsibilities distinct:

| Component | Contract |
|---|---|
| Campaign generator | Select only approved conditions, apply recorded randomization and materialize a reproducible campaign. Record the seed, generator version, approved condition-catalogue revision, selected conditions and manifest identity. |
| Campaign runner | Execute the materialized campaign without new random selections or silent changes to planned conditions. |
| Shared execution policy | Enforce benchmark resource, runtime, concurrency and execution-safety rules through the single supported execution boundary. |
| Evidence system | Preserve the plan and separately record what actually ran, deviations, failures, retries and recovery outcomes. |

A planned job is not an execution attempt. Use stable campaign/job identities and a unique identity for every attempt. A retry or resumed execution appends its own attempt record; it does not rewrite the generated manifest or prior evidence to make the run appear compliant. Attempt evidence should include actual runner/source revision, effective settings, model/runtime identities, request details, outputs and finish reasons. A manifest is evidence of what was planned, not proof that it ran as planned.

### 7.5 Human-agent organizational workflow — design input

The current PM/QC/Design/Engineering workflow is an observed operating pattern, not a requirement to reproduce those department names as product features. Design should consider its useful properties: distinct responsibilities and authority; coordination without one role becoming the source of every technical fact; independent verification; durable evidence and handoffs; implementation after an accepted design; and human authority over priorities and consequential decisions. The producer of a result must not automatically count as its independent verifier.

### 7.6 Documentation and requirement traceability

Proposed controlled-document header fields: stable Document ID, Status (`authoritative`, `draft`, `historical`, `superseded`, `proposed` or `implementation evidence`), Owner, Last Reviewed, exact Source Revision, scope and supersession links. Stable requirement IDs should link to source/authority, acceptance criterion, owner, current evidence status and relevant test/PR/artifact. A central documentation index should show canonical location, status, owner and supersession relationship. Historical material is retained but must not masquerade as current instruction.

### 7.7 Evidence maturity vocabulary

Every claim should distinguish, at minimum: **repository presence; CI/source-test success; package/build artifact; target installation with matching hash; runtime/lifecycle verification; semantic qualification.** These are separate evidence levels. A file existing in GitHub does not prove installation; CI passing does not prove target operation; API smoke does not prove task quality; a completed job does not prove a complete response.

## 8. Explicit non-decisions

This register does not authorize:
- target file modification, installation, runtime start/stop, model inference or benchmark execution;
- state reset, overwrite, migration or deletion;
- runtime acquisition or experimental Strata builds;
- PR merge or implementation;
- publishing raw benchmark archive, runtime-state JSON, private RPG content, credentials or machine-local operational records;
- preserving or repairing obsolete menu options merely to make the old UI look consistent.

The next project gate is Design's **LocalAI Comprehensive Product Goal-Line and System Design v0.1**, followed by PM's explicit acceptance or return for revision. Engineering remains orientation-only until that gate is passed; implementation planning and code are not authorized before PM acceptance.

## 9. Engineering Architecture Independent Review — 2026-12-28

**Review record:** `QC-ENG-ARCH-001`, version 0.1.0.  
**Canonical report:** `EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_REVIEW_2026-12-28.md`  
**Reviewed PR #18 head:** `f0155615410534980c1d70ddd609df7511bfb6c6`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`.  
**Disposition:** Return for correction; not accepted as final architecture.

### 9.1 Executive findings

- **ARCH-01 — Blocking:** Crosswalk capability-to-requirement and reverse mappings disagree. After excluding explicitly cross-cutting wildcard requirements, QC counted 18 forward-only and 15 reverse-only relationships.
- **ARCH-02 — Blocking:** CAP-RPG-01 through CAP-RPG-04 are marked Deferred in the crosswalk despite PM's required Later release normalization. Expected corrected roadmap counts: 29 First release, 10 Later release, 5 Deferred, 2 Future possibility.
- **ARCH-03 — Blocking for P6-B:** GT-08/GT-09 process-based benchmarks are named, but the P6-B interface lacks an explicit process-launch contract and its tests do not assert zero benchmark process starts on failed prerequisites.
- **ARCH-04 — Concern / P6-A gate:** P6-A needs explicit Global Mutex and ProgramData ACL provisioning, existing-object ACL verification and owner-thread lifecycle tests. The API path is technically plausible; target execution is unverified.
- **ARCH-05 — Not demonstrable / hard P6-B gate:** Open WebUI request admission at the real transport boundary is not established. Engineering/Design/PM must choose a concrete supported integration or prevent the direct unsupported route and provide a supported alternative.
- **ARCH-06 — Concern:** Route Inventory §10.4 retains stale wording that the Qwen35Inference action map is incomplete, although §10.5 and Engineering's slate say it is complete.
- **ARCH-07..10 — Pass at architecture-document level:** ID counts and independent capability state dimensions; 16 BR/6 IR/6 NR/9 GT route inventory and 25-action Qwen map; host transaction/restore invariants; immutable plan/attempt and P6-A-before-P6-B gate. These are document/source-level findings, not executed tests.

### 9.2 Evidence maturity and limits

QC independently checked the 46 capability IDs and 70 requirement IDs against the PM-accepted Design v0.1.0 baseline hash in the Library. The package's declared source scan was independently bounded by fetching PR #16 candidate tree `83e9dcbe8155a8b91d1af60bc308428c88c38c61`: 727 blobs total and 58 files matching the specified LocalAI paths/extensions. The tree count and selected-file count are verified; the scan remains static and bounded. It does not cover external Open WebUI source, target-local files, arbitrary scripts or runtime behavior.

No P6-A/P6-B tests, package, installation, runtime, power-setting operation, inference or benchmark was performed. All pass findings in the report are architecture/repository-evidence findings only. Open WebUI remains a hard future P6-B acceptance gate. P6-B remains dependent on independently verified P6-A.

### 9.3 Next QC action

Engineering owns all corrections to its five PR #18 documents. QC must not edit those documents. After Engineering submits a revised PR head, QC will identify the exact new head and changed paths and perform a delta review. No conclusion transfers automatically to a changed revision. The full independent matrix, source identities, acceptance implications and Microsoft API references are in the canonical report linked above.

## 10. Engineering Architecture Delta Review — PR #18 (2026-12-28)

**Review record:** `QC-ENG-ARCH-002`, version 0.1.0.  
**Canonical report:** `EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_DELTA_REVIEW_2026-12-28.md`  
**Exact reviewed PR #18 head:** `be212e8d5d3183755f76da70a6f77037dbafb50c`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. All five fetched path blobs matched OM-ORD-005's exact pins.

### 10.1 Executive disposition

- **ARCH-01 PASS:** independent parse of 46 unique capability rows and 70 unique requirement rows; 159 forward and reverse direct pairs with exact set equality; no unmapped direct product requirement among the 65 non-overlay/non-governance requirements. Four overlays and GOV-002 governance gate handled as directed. All 32 disputed-pair decisions/rationales reviewed.
- **ARCH-02 PASS:** 29 First release / 10 Later release / 5 Deferred / 2 Future possibility; all four RPG capability rows Later release and outside R1.
- **ARCH-03 PASS with future conditions:** typed GT-08/GT-09 process dispatch, identity/evidence and separate ProcessStartCount negative oracle are now present. Clarify boundary-owned process factory, enumerate all negative classes, and test abrupt owner-process death while child inference remains active.
- **ARCH-04 PARTIAL:** explicit Framework 4.8 Mutex/ProgramData/ACL/thread design is much improved. The constructor's existing secured-object UnauthorizedAccessException → limited-rights OpenExisting transition is not explicit; T26 should test it. Owner-enrollment record storage/integrity also needs a direct test.
- **ARCH-05 conditional PASS:** Open WebUI direct-runtime is unsupported/unavailable until real request-boundary HGC proof or effective prevention is independently verified. AI Assistant direct chat remains first-class through InteractiveRequest. P6B-T19 needs concrete oracles for either supported-path alternative.
- **ARCH-06 PASS:** §10.4 now says Qwen35Inference action mapping is complete; §10.5 retains all 25 actions and bounded scan limitations.

### 10.2 P6 test-contract review

QC independently parsed 30 unique P6-A cases and 34 unique P6-B cases. P6-A covers arbitration, journal/write/restore failures, power-side conflicts, race honesty, create/open ACLs, ProgramData and thread/abandoned ownership. P6-B covers the enumerated BR/IR/NR routes, HTTP transport and OS process-start oracles, attempt/evidence lineage and GT-08/GT-09 positive/negative process tests.

Required additions/clarifications:
- explicit P6-B Busy/request identity tests for RequestId, AdmissionAttemptId, no DispatchId on Busy, unsent prompt preservation, duplicate suppression, OutcomeUnknown and no blind resend;
- explicit T19 request-boundary mediation or supported-configuration prevention oracle;
- T31/T33 enumerate owner/thread/lease, recovery-blocked, working-directory and environment-identity failures;
- T34 tests abrupt parent/coordinator-owner death while child inference is active;
- process factory is HGC-owned and cannot be supplied as an arbitrary route-caller delegate;
- P6A-T26 tests the exact Framework constructor exception/open-existing branch.

**No P6 test was executed.** This is a test-contract/document review only.

### 10.3 Documentation-coherence checks

- **Engineering slate §16.7:** confirmed self-blob placeholder remains. Embedding the current file's own SHA inside its contents is self-referential and cannot yield a stable current blob. Replace the placeholder with a non-self-referential instruction to resolve the self blob from the containing Git tree; keep the exact blob externally in PR/OM/PM records.
- **Engineering slate §16.8:** confirmed stale. Publication and OM pin/dispatch have occurred; only Design/QC reports and PM final architecture decision remain.
- **P6 section order:** confirmed §11 precedes §10; move the complete §10 block before §11 without substantive edits.

The exact source/API evidence and detailed findings are in the canonical report. This review did not modify Engineering/Design files or perform target operations.


## 11. Engineering Architecture PM06 Delta Review — PR #18 (2026-12-28)

**Review record:** QC-ENG-ARCH-003, OM-ORD-008 / OM-TRACK-009.  
**Canonical report:** `EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_PM06_DELTA_REVIEW_2026-12-28.md`  
**Exact reviewed PR #18 head:** `036816e2ca1b0b208aacc3e13b7316ef8915d175`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. All five changed path blobs were independently re-fetched at this head and matched OM-ORD-008.

**Disposition: PARTIAL.** The PM06 document corrections are substantially present. QC confirms the two-stage eligibility rule; RequestId/AdmissionAttemptId/DispatchId contract; distinct Busy and OutcomeUnknown presentation; Open WebUI availability distinction and Open AI Assistant fallback; protected owner enrollment and deterministic Mutex branches; internal HGC/P6-B ProcessFactory ownership; expanded GT-08/GT-09 negative classes; T19 alternatives; and the complete proposed test inventory.

Remaining material findings:
- P6-B does not mandate a suspended process-creation API for the documented Windows PowerShell 5.1 / .NET Framework 4.8 host or prohibit an unsuspended Process.Start fallback. Require native CREATE_SUSPENDED or an equivalent approved mechanism, Job Object assignment/verification, durable ProcessStartedInJob, then resume; fail closed otherwise.
- P6B-T36 needs discrete process-creation/owner-death fault points and explicit child-exit/InterruptedOwnerDeath evidence assertions.
- T43 needs authoritative durable actual-boundary proof that a prior attempt had no handoff. T37/T38 should prove unique AdmissionAttemptId across repeated Busy/retry cycles. No case directly tests Stage 1 eligibility precedence while HGC is occupied.
- The owner-enrollment flow is materially improved, but its exact principal × object × rights matrix is not listed in the architecture; integrity-key custody remains a provisioning decision for review before implementation.
- Engineering slate §16.8 still says OM-ORD-006 is in execution; §17.7 still lists OM pin/dispatch as the next control point after those actions completed.

Regression checks PASS: 46 capabilities, 70 requirements, 159/159 exact direct pairs, zero unmapped direct product requirements, roadmap 29/10/5/2, all RPG capabilities Later release and outside R1, and all 25 Qwen35Inference options mapped. P6 §10 remains before §11 and is byte-for-byte identical to the prior pinned P6 §10 block. QC parsed 31 unique P6-A and 44 unique P6-B IDs with no gaps/duplicates; all 75 remain proposed and unexecuted.

Full evidence and official API references are in the canonical report. QC did not modify Engineering/Design documents, execute tests, create a harness, or perform target/runtime/power/ProgramData/Mutex/API/inference/benchmark/queue/RAG operations. PR #18 remains open, draft and unmerged; PM final architecture acceptance remains pending.


## 12. Engineering Architecture PM07 Delta Review — PR #18 (2026-12-28)

**Review record:** QC-ENG-ARCH-004 / OM-ORD-010.  
**Canonical report:** `EngineeringArchitectureReview/QC_ENGINEERING_ARCHITECTURE_PM07_DELTA_REVIEW_2026-12-28.md`  
**Report blob:** `fe66dc52b1d294bc76effd324419afba817f8d70`  
**Exact reviewed PR #18 head:** `e77ed09c41971d3208715ead26d22c0dda7e1eba`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`. All five order-pinned document blobs were re-fetched at this head and matched.

**Disposition: PARTIAL.** QC confirms the PM07 suspended-process sequence, six T36 fault windows/evidence fields, repeated T37/T38 Busy/retry identity, T43 HTTP/process boundary and no-handoff rules, T45 Stage 1 precedence, and 31/45/76 test accounting at the static/proposed-test level. The following material gaps remain:

- **T36 / Job Object lifetime:** the ProcessFactory retains a sole production Job Object handle with KILL_ON_JOB_CLOSE. On coordinator death, closing the last handle terminates associated processes and destroys the Job Object. The next coordinator's required job-inspection step has no surviving handle or alternative exit-proof path specified. T36 is therefore PARTIAL until the design defines a recovery steward/retained handle or a complete post-destruction process-identity/exit proof.
- **Mutex rights matrix:** exact matrix is now present, but it requires SYSTEM ownership for the LocalAI/Coordination parent directories while the selected non-SYSTEM virtual-service provisioner receives no WRITE_OWNER or SeRestorePrivilege. The described provisioner cannot create those SYSTEM-owned directories under the permissions specified. Microsoft confirms new objects take their owner from the creator token and setting another owner requires the relevant privilege/rights. A supported least-privilege provisioning context must be defined.
- **Signed enrollment / key custody:** the RSA/CNG and explicit rotation/loss/compromise proposal is materially improved. However, signed revision/sequence alone is not rollback protection absent an independent trusted high-water/revocation state; the CNG key object itself lacks a complete owner/DACL/provider-specific security contract and proposed negative test.
- **Open WebUI:** request-boundary mediation or effective direct-path prevention remains a future hard gate, not demonstrated by documentation.

PASS regressions:
- 31 unique consecutive P6-A IDs and 45 unique consecutive P6-B IDs; 76 total proposed, no gaps/duplicates, none executed.
- 46 capabilities, 70 requirements, 159/159 exact direct mapping pairs, zero unmapped direct product requirements.
- Roadmap 29/10/5/2; all four RPG capabilities Later release and outside R1.
- 25 distinct Qwen35Inference options 1–25.
- P6 §10 remains before §11 and byte-for-byte identical to the preceding reviewed P6 §10 block.
- Engineering slate §§16.8/17.7 are corrected as historical/current handoffs; §18 is an as-submission checkpoint.

QC independently recommends **Option C** (short trigger with authoritative links and exact pins) as the default handoff style; Option B for unrecorded nuance; Option A only when durable sources are unavailable or materially incomplete. The canonical report contains the detailed example template.

No P6 test, harness, implementation, target process, ProgramData/Mutex/ACL/key provisioning, power/runtime/model/API/inference/qualification/benchmark/queue/campaign/RAG operation was performed. Engineering and Design artifacts were not modified. PR #18 remains open, draft and unmerged; PM final architecture acceptance remains pending.


## 13. Engineering Steward Feasibility Review — OM-ORD-014 (2026-12-28)

**Review record:** QC-ENG-ARCH-005 / OM-ORD-014.  
**Canonical report:** `EngineeringArchitectureReview/QC_ENGINEERING_STEWARD_FEASIBILITY_OMORD014_REVIEW_2026-12-28.md`  
**Report blob:** `c9aa5d10076266e9348247d9a3ac06c6c0f56b3b`  
**Engineering submission:** OM-ORD-013 feasibility note, Issue #5 comment [8137499017](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137499017).  
**Controlling PM direction:** PM Decision 11, Issue #5 comment [8138003573](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138003573), blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`.  
**Exact source:** PR #18 branch `engineering-architecture-slate-2026-12-27`, head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`; Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`; P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`; Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`; Engineering Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`. All pins were re-fetched and matched. PR #18 remains open, draft and unmerged.

**Disposition: PARTIAL.** The Engineering note provides a useful fail-closed proposal for separating HGC request/power authority from process lifecycle, but important issues remain: the PR P6 contract still places ProcessFactory inside HGC; PM Decision 11 has since superseded the service-first default with a same-user-session Runtime/Process Broker as the preferred hypothesis, not a verified selection; child-token isolation and Session 0 / user-session target compatibility are unverified; PROC_THREAD_ATTRIBUTE_JOB_LIST is only a candidate and does not prove creator-death recovery; Security audit 4688/4689 evidence is conditional, lacks LocalAI identity fields/creation FILETIME and has access/continuity/privacy constraints; Steward/Broker death and user logoff lack a distinct complete T36-style test matrix; no adapter has a verified graceful-stop contract and the proposed 15-second interval is unapproved; the SYSTEM bootstrap resolves the owner-creation issue directionally but matrix parent-add rights/fixed-slot semantics need reconciliation; TPM counter/CNG key custody remains target- and provider-unverified. Same-OwnerSid AC/DC restoration remains PASS at architecture-boundary level only. Open WebUI request-boundary mediation/prevention remains NOT DEMONSTRATED and a future hard gate.

All test oracles remain **PROPOSED / UNEXECUTED**. No Engineering/Design artifact or target was modified. No implementation, harness, test, service/broker/process/API operation, ACL/Mutex/TPM/CNG provisioning, power operation, runtime/model/inference/benchmark/queue/campaign/RAG or `E:\\RAG` operation was performed. PM final architecture acceptance and all later implementation/target authorization remain withheld. Adapter-cancellation addendum remains intake only, not an order.

The report includes the 10-area disposition matrix, exact evidence and subsection references, full findings, future negative-test oracles, official Windows references, PM11 topology implications and explicit evidence limits. QC reported directly to PM at Issue #5; the next architecture/adapter-cancellation order remains PM/OM's decision after receipt of this report.


## 15. PM Decision 14 First-RC Architecture QC Review — OM-ORD-020 (2026-12-28)

**Review record:** QC-ENG-ARCH-006 / OM-ORD-020.  
**Canonical report:** `EngineeringArchitectureReview/QC_PM14_FIRST_RC_ARCHITECTURE_REVIEW_2026-12-28.md`  
**Report blob:** `0d2a8657a2df6c8680b98053e6a921afbdeb2c87`  
**Exact decision:** PM Decision 14 commit `3608c6fe635f5b8b4288ce11249d7e66aafb9185`; document blob `042a3b6b4c5a7132dd8809f2b0f991c081b53528`. QC receipt: Issue #5 comment [8142103055](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142103055).

**Exact baseline independently re-fetched:** live main `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`; PR #18 remains open/draft/unmerged at `e77ed09c41971d3208715ead26d22c0dda7e1eba` / base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, five expected Markdown paths/blobs; PR #16 remains open/non-draft/unmerged at `83e9dcbe8155a8b91d1af60bc308428c88c38c61` / base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`, with all five dispatched source blobs matched.

**Disposition: PARTIAL.** PM14 accurately reconciles Design product criteria, Engineering source feasibility, PM11/13 direction and user-recalled Open WebUI history without claiming final acceptance or target proof. The following areas PASS as documentary contracts: report/authority reconciliation; historical frontend/backend provenance; HGC sole admission/outcome authority; persistent interactive server versus bounded CLI topology; bounded RPG fixture; staffing/single-owner integration; and the no-change/authorization boundary. Same PASS scope is limited to document consistency, not implementation.

Material PARTIAL findings:
- **Ingress completeness / no bypass:** the pinned route scan is a bounded 58-file source scan, not an exhaustive target/client inventory. Open WebUI backend source and arbitrary clients are outside scope. The distinct Single Model Launcher path is preserved historically but not classified as first-RC supported, supported legacy Gateway client or unsupported route. PM14 states the no-bypass invariant but does not choose/prove effective direct runtime-port prevention.
- **HGC / Broker ownership:** PM14 assigns exact process/runtime handles and facts to Broker, but PR18 P6 §4.5.2 still makes the production ProcessFactory an HGC/P6-B dependency. The P6-B-to-Broker typed launch/evidence/handle transfer contract is not specified.
- **Broker/process recovery:** exact process-object wait/exit and parent/descendant distinctions are correct, but Broker death/logoff, destroyed Job handles, descendant/output reconciliation and the recovery observer/authority remain open.
- **Cancellation:** PM14 correctly avoids a universal per-request Stop/CancelConfirmed promise. OM-ORD-017 documents RustingStrata prefill disconnect limits and KoboldCpp keyed-abort candidate restrictions/terminal-proof gap. The complete RequestId + AdmissionAttemptId + DispatchId + adapter-instance binding should be explicit in the next interface contract.
- **Model/runtime:** Qwen3.6/RustingStrata v1.8.9 selection is a source-feasibility candidate only; target artifacts and semantic qualification remain unverified. Exact installed KoboldCpp baseline model/runtime/profile/template/context/output envelope remains to be frozen.
- **Quality rubric:** scoring, repeats, weights and promotion threshold are specified, but the critical-failure taxonomy and case-to-dimension evidence/adjudication worksheet remain undefined.
- **Offline gate:** manifest requirements and future 72-hour no-network demonstration are substantive, but no closed artifact/dependency manifest, staged bundle or 72-hour evidence exists.
- **Technical/CLI benchmark:** P6/Broker ownership mismatch and per-workload GPU/Vulkan drain/unload/reinitialization/return-to-ready proof remain unresolved.

All future oracles in the report are **PROPOSED / UNEXECUTED**. No tests, CI/harness, source edits, target/Open WebUI data inspection, endpoint/API/process/server operation, installation/build/download/launch/inference/qualification, power/provisioning/runtime migration, benchmark/queue/campaign or RAG/`E:\\RAG` access occurred. Product Goal-Line v0.1.0, PR #16/#18, model/runtime identities, qualification history, Open WebUI data, E:\\RAG and the prepared 72-job campaign remain preserved. PM final architecture acceptance and all implementation/target authorization remain withheld.

**Direct PM delivery:** Issue #5 comment [8142261058](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142261058). PM retains the next architecture/staffing/authorization decision; this QC report issues no Engineering correction or implementation order.
