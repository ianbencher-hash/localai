# Initial Post-Installation and Benchmark Workflow Assessment

**Assessment date:** 2026-12-27  
**Status:** PRELIMINARY — FOR QUALITY CONTROL REVIEW  
**Decision status:** NO PROPOSED PRODUCT, PRIORITY, IMPLEMENTATION OR SCOPE CHANGES ARE APPROVED BY THIS DOCUMENT  
**Prepared by:** Project Manager  
**Repository:** `ianbencher-hash/localai`

---

## 1. Purpose and boundary

This document consolidates the first PM assessment after the user-reported successful installation of the latest validation package, together with additional target-use observations supplied on 2026-12-27.

It is an evidence-organising assessment for the user's Quality Control review. It is not a change order, acceptance of the installed launcher as a final product, an implementation specification, or authorization to alter the workstation or repository implementation.

No proposed redesign, menu retirement, generator scope, runtime-preparation workflow, state migration, team reorganisation, benchmark activation or priority shift is approved here. Quality Control is to review the evidence, manage the consolidated defect list and return findings to the user before later design/engineering decisions.

Use these labels throughout:
- **USER-REPORTED:** observed or recalled by the user; PM has not independently reproduced the target behaviour.
- **REPOSITORY-VERIFIED:** confirmed in a named repository source/ref at the time of review.
- **INFERRED:** a plausible interpretation, not established target behaviour.
- **UNRESOLVED:** insufficient evidence to distinguish explanations.
- **PROPOSAL ONLY:** a possible future product or priority direction, not approved.

## 2. Target observations supplied by the user

### 2.1 Installation and launcher integration

- **USER-REPORTED:** Validation package installation succeeded.
- **USER-REPORTED:** The Benchmark Campaign Center reports an exception saying no parameter named `OpenBenchmarkCampaign` can be found.
- **USER-REPORTED:** The integrated execution campaign reports that existing campaign state belongs to a different manifest version and was not overwritten.
- **ASSESSMENT:** The manifest mismatch message appears to be a deliberate refusal to overwrite state. That protection should not be removed as a quick fix. The cause of the mismatch and the appropriate archive/recovery/migration behaviour remain unresolved.
- **ASSESSMENT:** The `OpenBenchmarkCampaign` error is a functional integration defect from the user's perspective. Its actual call site and installed source lineage have not been established.

### 2.2 Qwen menu discoverability and preparation

- **USER-REPORTED:** The Qwen inference submenu currently contains 25 numbered menu options. The required Qwen3.6 benchmark operations are difficult to locate and appear to be gone from the usable workflow.
- **REPOSITORY-VERIFIED:** The current Qwen module source does contain a 25-option menu. Its entries span Qwen3.6 runtime download/qualification/smoke/technical benchmark options, experimental RustingStrata actions, RustingStrata 1.8.9 actions, Qwen4 technical qualification and a PolyStrata Qwen4 comparison. Source presence does not establish that the installed target copy is identical or that each option works.
- **REPOSITORY-VERIFIED:** The Qwen4 lifecycle adapter is not a complete model preparation/download wizard. Its preflight requires the two model shards, an exact external PLE and the RustingStrata runtime to exist. The Qwen module has a Qwen4 technical qualification operation, but PM has not confirmed an end-to-end acquisition/preparation route for the exact selected Qwen4 model and PLE.
- **USER-REPORTED / SCOPE CONCERN:** The user did not agree to the additional experimental Strata preparation path now exposed in the menu. The exact menu option and experimental route should be recorded by QC and treated as outside the ordinary approved workflow unless the user explicitly decides otherwise.
- **ASSESSMENT:** This is at least a discoverability/product-boundary problem and may include missing capability. It should not be reduced to "the Qwen3.6 benchmarks were deleted." The repository still contains Qwen3.6 benchmark implementation paths, while the target menu's 25 choices obscure their practical access.

### 2.3 Single-model benchmarks and multi-model pipelines run before bed

The user supplied a more precise recollection of the completed work:

- **USER-REPORTED:** In the single-module benchmark path, the user ran all combinations for Phi, one combination-set for Nemotron and one set for Gemma.
- **USER-REPORTED:** In the pipeline path, the user ran multi-pipeline campaigns for Phi and Nemotron, to the best of their recollection.
- **USER-REPORTED:** The user also ran a few benchmarks several days earlier, using their original implementations before the subsequent bug-fixing work.
- **USER-REPORTED:** In the Phi and Nemotron pipeline activity, the observed sequence appeared to run about seven benchmarks using one model, followed by further benchmarks from that exact same model after the runtime had been terminated and restarted. The exact count, model identities, job boundaries and RunIds are uncertain from memory.
- **ASSESSMENT:** This is a high-priority QC question because it challenges whether the executed pipeline tests actually measured distinct-model collaboration. It must not be assumed to be valid just because the repository contains candidate definitions with different models.
- **UNRESOLVED:** The target RunIds and run JSON must establish whether each alleged sequence was a pipeline job, a batch of independent single-model jobs, a replication, a model-specific condition set, or a sequence whose stages accidentally resolved to the same model. The runtime shutdown/restart may be a per-job isolation behaviour, but that does not explain or validate repeated same-model stages by itself.
- **UNRESOLVED:** It is not yet known whether the same-model behaviour originated in the original pre-bug-fix implementation, later campaign integration, target state/configuration, or a mismatch between the installed source and the source currently visible in GitHub.

The benchmark review must retain the distinction between:
1. unique benchmark scene definitions;
2. models and roles assigned to a test;
3. setting/preset conditions;
4. repetitions;
5. pipeline jobs;
6. individual model-stage generations;
7. actual attempts and archived run outputs.

A statement such as "seven benchmarks" is not sufficient to establish which of these was counted.

### 2.4 Other working behaviour and tooling

- **USER-REPORTED:** Thermal cooldown/pacing worked.
- **USER-REPORTED:** The pipeline benchmark path worked in the sense that it ran, though the user has concerns about repeated same-model stages.
- **USER-REPORTED:** The GitHub uploader continues to fail with an SSL error. The exact uploader version, endpoint, TLS/certificate error and network path have not been supplied in this assessment.
- **ASSESSMENT:** Thermal cooldown/pacing should be preserved as a working foundation until QC has contrary evidence. The uploader SSL failure is a separate transport/tooling defect and should not block private evidence intake or benchmark analysis.

## 3. Repository observations checked by PM

The following observations were verified against repository source on 2026-12-27. They do not prove the target installation has identical files.

### 3.1 Campaign Center argument

On branch `validation-package-integration-2026-12-27`, PR #16 head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`:

- `LocalAI/Launcher/Modules/BenchmarkCampaigns/run.ps1` invokes PipelineRunner using the `-CampaignOnly` switch.
- `LocalAI/Launcher/Modules/PipelineRunner/run.ps1` declares `[switch]$CampaignOnly` in its parameter block.
- The inspected Campaign Center wrapper therefore does not explain the reported `OpenBenchmarkCampaign` parameter error.
- The actual target call site remains unknown. Possible explanations include stale/different installed module source, a different caller or wrapper, or a version mismatch. These are hypotheses only.

### 3.2 Current pipeline campaign definitions

At the same PR #16 head:

- The Benchmark Campaign Center describes the current matched support-model pilot as 18 pipeline jobs and 51 serial model-stage generations.
- The manifest constructs three scenarios, three preset sets, and control/candidate arms.
- The inspected candidate definitions include genuinely distinct-model routes, including Phi → Gemma and DeepSeek trace → Gemma. The corresponding direct controls use one model.
- PipelineRunner's campaign path checkpoints job state and attempts, runs serially, and offers explicit matched replication after the first set completes.
- This source supports the intended test design but does not prove the user's target run followed those definitions or produced the expected stage model identities.

### 3.3 Execution campaign state mismatch

At PR #16 head:

- The execution campaign engine compares the existing state's schema version, CampaignId and ManifestSHA256 to the loaded manifest.
- If they differ, it throws the message that state belongs to another manifest version and is not overwritten.
- This is fail-closed preservation behaviour. A supported archive/recovery/migration workflow may be needed, but the existing state must be preserved until QC has identified the old and new manifest identities and affected RunIds.

### 3.4 Qwen3.6 and Qwen4 source paths

At PR #16 head:

- The integrated Execution Campaign menu still contains Qwen3.6 semantic pilot and 48-request matrix operations.
- The Qwen35Inference module has 25 top-level options and intermixes Qwen3.6, experimental RustingStrata, RustingStrata 1.8.9, Qwen4 and PolyStrata comparison operations.
- Qwen4 lifecycle preflight checks local availability and identity of model shards, external PLE and runtime. It does not itself download and prepare all required assets.
- The presence of Qwen3.6 operations in source does not establish that the target user can find or launch them successfully.

### 3.5 Benchmark source inventory and architecture proposal

Repository review found:

- 16 base standalone scene definitions in the reviewed benchmark source tree.
- Four additional staged draft scenes under `AutomatedUploads/NextBenchmarkBatch`: BM-TRACK-001, BM-DISTILL-001, BM-ROUTE-001 and BM-TRACE-001.
- The staged README identifies these as draft, inactive and not run. BM-ROUTE is a synthetic routing fixture.
- BM-TRACE-001 also exists in the base scene set, so a duplicate ID/version conflict must be reconciled.
- The older campaign specification's 42/48+ totals refer to planned request/cell counts, not necessarily unique scene definitions.
- A separate campaign-generator/controller/evidence architecture proposal exists on branch `benchmark-controller-generator-design-2026-12-27`, commit `2249b62c6e6038413d5408144a48e8b30151c283`. It is design-only and is not an approved implementation order.

## 4. QC defect register: initial triage, not accepted classifications

The following list is a starting register for Quality Control to reproduce, merge duplicates, assign severity and hand findings onward. Statuses are intentionally provisional.

| ID | Issue | Current evidence | Initial QC question |
|---|---|---|---|
| QC-01 | Benchmark Campaign Center parameter exception | User-reported `OpenBenchmarkCampaign`; inspected source uses `CampaignOnly` | Identify exact target caller, installed file hashes, exception stack and source mismatch. |
| QC-02 | Execution campaign state rejects current manifest | User-reported; fail-closed check repository-verified | Identify old/new manifest hashes and state identity; specify archive/recovery UX without overwriting evidence. |
| QC-03 | Qwen menu discoverability | User-reported 25 options; 25-option source menu verified | Locate every required Qwen3.6 benchmark action in the installed menu and test reachability without running inference. |
| QC-04 | Qwen4 preparation gap / unexpected experimental Strata path | Source requires existing shards/PLE/runtime; menu exposes experimental actions | Establish agreed Qwen4 target assets and preparation steps; separate supported setup from unapproved experimental routes. |
| QC-05 | Pipeline appears to use same model in successive stages | User-reported recollection for Phi and Nemotron; exact run identity unknown | Reconstruct actual job/stage/model/runtime sequence from RunIds and JSON, including restart boundaries. |
| QC-06 | Multi-setting benchmark loops and campaign generation | User asks for more than one setting condition per launch; current pilot has three fixed sets | Distinguish existing fixed campaign features from the general generator requirements. |
| QC-07 | Preservation and comparison of pre-fix runs | User reports several runs used original implementation | Identify source version, manifest, model/runtime/profile/preset and outputs for each historical run. |
| QC-08 | GitHub uploader SSL failure | User-reported; no trace | Capture full error, uploader version, URL/host, timestamp and network conditions; test a safe alternative transfer route. |
| QC-09 | Thermal cooldown/pacing regression risk | User-reported working | Record exact successful run evidence and retain as a preservation requirement. |

QC should add further defects when found. Do not treat this starting list as complete.

## 5. Evidence package recommended for Quality Control

The user's runs should be reconciled from original records rather than recollection wherever possible.

Recommended intake archive, preserving original folder structure:

- The run JSON and text records for the full Phi single-module combinations.
- The Nemotron and Gemma single-module combination-set records.
- The Phi and Nemotron pipeline campaign state, job manifests, Run JSON/TXT records and any campaign review exports.
- Relevant original pre-bug-fix benchmark runs from the earlier implementation.
- Campaign manifest(s), pipeline definition files and preset/profile snapshots corresponding to those runs.
- Runtime start/stop records needed to establish whether model changes and restarts occurred between jobs.
- A small README listing what the user believes was run, with uncertainty stated rather than silently resolved.

Do not include model GGUF files, mmproj files, runtime executables, credentials, API keys, private unrelated chat/RPG material or the entire workspace. Do not edit or rename the original run records. Include a SHA-256 inventory when practical.

QC's first output should be a run reconciliation table with one row per actual job/attempt and, where applicable, one row per stage generation. Required fields include RunId, campaign/job ID, source implementation/version, scene/input hash, model ID, runtime ID, preset/setting identity, stage index, start/end time, status, finish reason, prompt/completion token counts where available, output archive path and reviewer disposition. Missing values remain unknown.

The benchmark reviewer should then distinguish scene-level quality from campaign coverage and pipeline contribution. A valid pipeline assessment needs direct controls and actual stage-specific model identity evidence, not merely a campaign label.

## 6. Handoff route directed by the user

The user has directed that this assessment go to Quality Control first:

1. **Quality Control:** owns and maintains the consolidated buglist, obtains reproduction evidence, reconciles duplicates and severity, and hands its findings to Engineering. QC should also flag which issues affect workflows likely to be redesigned.
2. **UI/Design:** follows QC's initial evidence consolidation and designs the replacement workflow/navigation. Benchmark semantics and QC findings should inform the design; the UI/Design role should not make unreviewed runtime or benchmark-policy changes.
3. **Engineering:** is consulted after UI/Design, using the QC findings and design artifacts to define technical architecture, module contracts, state handling, implementation slices and verification. No implementation is authorized by this assessment.
4. **PM:** the user intends to return to PM for organisational problems or questions requiring scope/priority decisions, rather than using PM as the routine defect-triage coordinator.
5. **Benchmark review:** the Benchmark chat can independently assess submitted benchmark assets and historical run evidence. That evidence should be coordinated with QC's run reconciliation; benchmark definitions must remain distinct from executed run records.

This section records the user's requested handoff process. It does not constitute approval of a new team structure, staffing decision, implementation scope or product redesign.

## 7. Benchmark archive transfer recommendation

**Recommended first step: upload one ZIP privately to the Benchmark chat for inspection and review. Do not manually upload dozens of files to the public repository as the first step, and do not ask the Benchmark chat to mirror the entire ZIP into GitHub before its contents are inventoried.**

The Benchmark chat should first:
1. Verify archive readability and enumerate every member.
2. Produce a manifest with relative path, size and SHA-256.
3. Separate unique scene definitions, settings/presets, campaign manifests, job state, individual run outputs and documentation.
4. Identify duplicates, version collisions and missing files.
5. Review candidate benchmark value as submitted, without rewriting originals.
6. Produce a proposed GitHub staging set and explain why each file belongs there.

After QC and benchmark review, persist only the approved benchmark definitions, manifests, non-sensitive metadata and review reports to a dedicated GitHub branch/PR. Preserve raw result archives privately unless they have been checked for personal content, credentials, secrets or other material inappropriate for a public repository. A ZIP uploaded to a public repository or attached to a public issue may be publicly accessible.

The current uploader's SSL failure should be diagnosed separately. If browser upload is considered as a manual fallback, GitHub's current documentation sets a 25 MiB per-file limit for browser repository uploads and allows up to 100 files per upload; command-line Git supports larger files up to 100 MiB, while files above 100 MiB require Git LFS. These are transport constraints, not a reason to store an unreviewed raw archive in the repository.

## 8. Questions deliberately left open

1. What exact RunIds, pipeline state and source version correspond to the Phi and Nemotron sequences recalled as roughly seven runs each?
2. Did each pipeline contain multiple model stages, or was the observed sequence a set of single-model benchmark jobs and replications?
3. Were the stage model identities in the actual requests different from the displayed campaign/pipeline label?
4. Which manifest hash caused the execution-campaign state mismatch, and what historical evidence is tied to that state?
5. Which Qwen3.6 benchmark entry points are inaccessible or missing on the target, despite source-level implementations still existing?
6. What exact Qwen4 GGUF, PLE and runtime combination is intended for a supported preparation route?
7. What is the precise GitHub uploader SSL error and which transfer path failed?
8. Does "40+" refer to unique benchmark scene definitions, or to run cells/conditions/repetitions from the user's recent and earlier runs?

## 9. Explicit non-decisions and safety boundary

This assessment does not:
- Confirm that the current UI will be replaced.
- Approve retirement or removal of any menu option.
- Approve a new campaign generator, controller, registry or data schema.
- Confirm that the Phi or Nemotron pipeline executions were faulty; it identifies a high-priority question to verify.
- Confirm that any existing run is semantically valid or invalid.
- Approve a state reset, archive, migration or overwrite.
- Approve Qwen4 model/runtime acquisition, experimental Strata/PolyStrata work or model loading.
- Authorize target modifications, inference, new queue/benchmark runs, profile changes, installer retry or PR merge.
- Confirm staffing or appointment of any new role.

**Current requested next action:** Quality Control receives this document and the private evidence archive, manages the buglist, and returns its evidence-based findings to the user. Product and implementation decisions remain open.
