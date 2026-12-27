# LocalAI — Master QC Register

**Owner:** Quality Control  
**Last consolidated:** 2026-12-27  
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
| QC-02 | Execution Campaign state/manifest mismatch | **Mechanism confirmed; stored state identity unknown** | The target backup engine compares schema version, CampaignId and raw ManifestSHA256 and refuses to overwrite a mismatch. Current manifest at collection time: Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json, SHA-256 adc84d11fde704bbc909cd4fcf4d3433f5618b9a4e6c8dfb05d1e62c8c5c727c, CampaignId LocalAI_Execution_Campaign_v0.5, SchemaVersion 1, Status Staged_NotApproved. | Target state file Launcher/State/ExecutionCampaign_v0.5.json was not in Source Recovery 01. Its exact hash, stored schema, CampaignId, ManifestSHA256 and RunnerSHA256 remain unknown. Targeted Follow-up 02 requests it. Do not reset, overwrite or migrate state during QC. |
| QC-03 | Atomic JSON writer load path | **Probable integration defect; active target engine pending** | The user-linked TemporaryProcessorCeiling.ps1 (Git blob SHA 351415dc2074b4e32caf4adae11b3fb8fc0c48c2) calls Write-LocalAIJsonAtomically when saving its recovery journal. The writer is defined in StandaloneBenchmarkUtilities.ps1 (uploaderworkaround source blob 4e75a7de153a998c44c3967e577c90d4e0f2a7a5, function at line 184). StandaloneBenchmarks explicitly dot-sources that utility. The recovered ExecutionCampaign module manifest lists the utility as a RequiredPath, but launcher RequiredPaths validation only checks path existence. ExecutionCampaign/run.ps1 dot-sources ExecutionCampaignEngine.ps1. The recovered dated backup of that engine dot-sources PipelineEngine, RuntimeManager, TemporaryProcessorCeiling and ThermalPacing, but not StandaloneBenchmarkUtilities. Inspected PipelineEngine and RuntimeManager backup candidates did not define the writer. | Follow-up 02 must recover the active local ExecutionCampaignEngine, helper, utility and exact module entrypoint, then confirm the complete call chain. Until then do not state that the active engine definitely omits the writer. If the active chain matches the backup, the helper may fail before benchmark work when it writes its journal. |
| QC-04 | Qwen35Inference source / experimental runtime path | **Repository/target lineage unresolved** | uploaderworkaround snapshot 78f12ed0ecf0d39652a8d175ca1055a05d916875 has Qwen35Inference module v0.2.9, 21 menu options. It exposes stable RustingStrata 1.8.8, experimental RustingStrata build/qualify/start/stop/benchmark actions, and 1.8.9 actions. Its module manifest has a RequiredPath to Build_RustingStrataExperimental.ps1. That branch’s active Qwen35Inference directory does not contain Qwen4RustingStrataLifecycle.ps1. Source Recovery 01 recovered a dated local backup containing Qwen4RustingStrataLifecycle.ps1, but not the active local Qwen module source. | Follow-up 02 collects exact local dispatcher and Qwen source, lifecycle, module manifest and installer/build support. Assess whether there is one supported Qwen4 route using the already-used RustingStrata 1.8.9 runtime, and whether experimental routes/old guardrails are stale. Legacy menu discoverability itself is low priority because UI is being replaced. |
| QC-05 | Qwen4 preparation and lifecycle | **Unresolved workflow/contract question** | User reports unexpected experimental Strata preparation and asks why Qwen4 is not simply installed with the already-running 1.8.9 runtime. The collected dated ExecutionCampaign backup’s Qwen module folder contains a Qwen4 lifecycle adapter; the current uploaderworkaround branch Qwen35Inference directory does not. The local ExecutionCampaign module manifest lists Qwen4RustingStrataLifecycle.ps1 as a RequiredPath. | Verify actual target file and exact intended GGUF/PLE/runtime dependencies in Follow-up 02. Distinguish stale guardrails from real asset/lifecycle dependencies. Do not authorize new runtime acquisition or experimental build as a QC action. |
| QC-06 | Pipeline same-model sequence / #7 → #3 | **No general engine defect established** | User identifies old current-release menu route #7 → #3 as the route associated with the remembered “run both pipelines” sequence. Archive evidence independently shows 22 of 39 primary pipeline attempts dispatched more than one distinct model; 14 used one model; 3 had no dispatch. Heterogeneous routes are real in the archived executions. | Treat #7 → #3 only as a locator for the old workflow. Verify reusable stage-model binding, model-switch ownership/verification, handoff and stage-result mechanics needed by the generator. Do not certify old menu numbering or assume the whole PipelineRunner is defective. |
| QC-07 | TaskScale / SequentialDrift scene identity | **Resolved substantive discrepancy** | All four requested earlier/later scene files were recovered with exact recorded hashes. Parsed JSON objects are identical; whole-file hash differences are due to LF versus CRLF line endings. | Preserve raw file hashes in historical run provenance. Canonical content identity may normalize line endings. No substantive scene-version split is supported by recovered content. |
| QC-08 | Phi preset-condition labels | **Methodological limitation confirmed** | The historical Phi generation profile (SHA-256 71a9c922dd4f03ec78c27a0d016c8cdc338ce324f8899fd1edf282aafd97b070) defines four separately named preset IDs with the same sampler values, including temperature 0.0. The profile notes describe prompt/stage differences, not sampler differences. | Do not report these as four different sampler experiments. Generator must distinguish condition identity from human-readable label and store effective serialized request settings. |
| QC-09 | Duplicate archive entries | **Resolved for archive reconciliation** | 36 identical-content path groups were identified: 18 matched-pilot JSON records and 18 TXT renderings, each with three archive copies. | Count canonical RunIds/attempts, not archive paths. Preserve duplicate paths as provenance/mirroring metadata. |
| QC-10 | Stage completion vs response finish | **Evidence discrepancy confirmed** | Four stages marked Completed have finish_reason=length; 15 of 85 dispatched responses finish with length. | Stage lifecycle completion must not imply semantic/output completion. Generator/evidence model must retain finish reason, truncation state and output integrity. |
| QC-11 | Universal 80% CPU ceiling | **Binding product-owner requirement** | User explicitly requires the temporary 80% maximum processor-performance ceiling on every benchmark execution path in the next release, because the HP OMEN has previously reached approximately 100–103°C during sustained workloads. Existing legacy entry paths applied the ceiling inconsistently. The user accepts slower execution; speed is secondary to result quality and machine safety. | New architecture must enforce the cap at a shared execution boundary so no single-module, generated campaign or pipeline route can bypass it. Preserve exact original AC/DC values, journal before writes, readback verify, restore exact values and record application/restoration outcome. UI/Design and Engineering decide implementation; this is not authorization to patch now. |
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

## 6. Immediate bounded follow-up

QC Targeted Follow-up 02 is a fixed-path collector, not a recursive workstation scan. It requests:
- Start_LocalAI.bat and Launcher/Core/Launcher.ps1;
- current local BenchmarkCampaigns, ExecutionCampaign, ExecutionCampaignCenter, PipelineRunner, StandaloneBenchmarks and Qwen35Inference module files;
- ExecutionCampaignEngine, PipelineEngine, StandaloneBenchmarkUtilities, TemporaryProcessorCeiling and ThermalPacing;
- Qwen runtime registry and relevant installer/build scripts;
- ExecutionCampaign manifest and exact execution/pipeline/Qwen/processor-ceiling state files.

It creates a private ZIP with selected source/state files, a SHA-256 inventory, and a Markdown report with selected state identity fields. The private ZIP may contain local machine paths, process IDs and runtime metadata; do not publish it publicly without review. The Markdown report is intended for curated GitHub handoff, but should also be reviewed before publication.

**Next action:** user runs QC Targeted Follow-up 02 and supplies the Markdown report (can be added to a GitHub branch if chat upload remains unavailable) plus the private ZIP when feasible. QC then closes the dispatcher, Qwen source-lineage, manifest-state and atomic-writer load-path gaps before the master register is promoted from preliminary to stable.

## 7. Explicit non-decisions

This register does not authorize:
- target file modification, installation, runtime start/stop, model inference or benchmark execution;
- state reset, overwrite, migration or deletion;
- runtime acquisition or experimental Strata builds;
- PR merge or implementation;
- publishing raw benchmark archive, runtime-state JSON, private RPG content, credentials or machine-local operational records;
- preserving or repairing obsolete menu options merely to make the old UI look consistent.

The next release remains a coordinated benchmark-semantics, UI/workflow design and deterministic generator preparation effort, with implementation to be consolidated by PM and Engineering after QC and UI/Design inputs.
