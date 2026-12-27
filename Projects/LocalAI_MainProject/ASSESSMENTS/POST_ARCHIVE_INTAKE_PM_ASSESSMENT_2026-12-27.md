# PM assessment of benchmark archive intake — 2026-12-27

**Status: PRELIMINARY — FOR QUALITY CONTROL REVIEW.**  
**This is an evidence interpretation and handoff clarification, not a QC acceptance, product decision, priority approval or implementation order.**

## 1. Source and verification boundary

The user supplied the Benchmark department's read-only archive intake report dated 2026-12-27. It identifies the source archive as `benchmarks.zip`, 1,232,706 bytes, SHA-256 `fe77c77469304396fe814b15e50eda36e32816a0e0322ccba956ebb55cf44449`.

This PM assessment is based on the supplied intake report, not an independent re-computation against the original ZIP or its companion CSV/JSON files. The report says the original archive was not modified and that no raw outputs were uploaded to GitHub. The original ZIP and its file-level evidence remain private. The companion manifest CSV/JSON, duplicate map and execution register are referenced by the report but were not attached to this PM conversation at the time of this assessment. QC should receive them together with the private archive.

## 2. PM assessment of the approach

The existing sequence remains appropriate:

1. Preserve and inventory the private archive.
2. Have Quality Control own the consolidated defect/evidence register and reconcile the run-level findings.
3. Have UI/Design use QC's initial findings to design workflow/navigation.
4. Consult Engineering after UI/Design, using the reconciled evidence and design artifacts.
5. Keep PM involved for organisational questions, scope, priority, authorization and acceptance decisions.

The Benchmark intake has substantially completed the read-only evidence-inventory task. It should now hand its report and companion evidence to QC. It should not proceed directly to implementation design, registry activation, raw-data publication or new benchmark execution.

The report's section 9 lists generator and evidence-system acceptance requirements. They are useful candidate requirements for QC to evaluate, but they are not approved product requirements or an implementation specification.

## 3. Main findings that materially strengthen or refine the preliminary assessment

### 3.1 Archive inventory and duplicate handling

The report records 299 files and 15 directory entries, including 146 JSON files that all parse. It identifies 36 groups of identical non-empty content: the 18 matched-pilot JSON records and 18 corresponding TXT renderings each have three archive copies. Those are duplicate paths, not additional executions or repetitions. QC must count canonical RunIds/attempts, not archive paths.

### 3.2 Planned workload is not executed workload

The December 25 matched pilot contains 18 cells: three scenarios, control/candidate arms and P0/P1/P2 conditions. The report says 12 cells reached the planned completed state and six failed, with 24 dispatched stage generations against 51 planned. Every cell has one replication and one attempt. P0/P1/P2 are conditions, not repetitions.

The 80-run nightly plan is a plan, not evidence that 80 jobs were queued or run. The report distinguishes campaign, cell, repetition, attempt, stage generation and diagnostic/recovery records. QC should preserve these as separate countable objects.

### 3.3 TaskScale/SequentialDrift integrity

The report identifies four Phi TaskScale preset labels that share the same effective recorded sampler payload, generation-profile hash and byte-identical outputs at matching task tiers. The corresponding Drift runs also record the same temperature and byte-identical turn outputs across the four labels. On the supplied evidence, these records do not establish four independent sampler conditions. The actual final request payload, not the preset label, must be treated as the evidence for what was applied.

The report also identifies two TaskScale scene hashes and two SequentialDrift scene hashes across attempts. The recorded qualification key did not include the benchmark scene identity/hash. These attempts must not be pooled as one immutable test until the original scene versions are recovered and reconciled. The ZIP does not contain the source scene bodies.

### 3.4 Heterogeneous pipeline evidence changes the earlier interpretation

The report reconstructs 85 dispatched pipeline stage requests across 39 primary pipeline records, using stage/request/response model identity rather than relying on the pipeline-level `Model` field. It documents actual heterogeneous routes, including two-model and four-model chains, and examples where the same model intentionally performs adjacent specialist stages before handing off to other models.

Therefore, the earlier concern must not remain phrased as a blanket claim that pipeline runs used only one model. The archive establishes that heterogeneous pipelines did run in at least some recorded cases. It does **not** identify which exact menu/workflow produced the user's reported sequence of repeated single-model runs. QC must distinguish:
- a campaign containing several separate single-model jobs;
- a multi-stage pipeline where every stage uses one active model; and
- a stage-specific heterogeneous pipeline with explicit per-stage model bindings.

The user's observation remains a valid target-workflow question, but it is not yet a confirmed pipeline-engine defect. The exact menu, campaign/job identity, source version and stage model bindings must be correlated.

### 3.5 Completion and truncation are separate

The report records four pipeline stage entries marked `Completed` even though the response `finish_reason` was `length`. It also distinguishes five pre-dispatch fit failures from actual generation failures. QC should not infer semantic completion from a stage status alone; response finish reason and the actual output must be checked independently.

### 3.6 Qwen runtime smoke has a narrow meaning

The report says the 1.8.8 API smoke batches were invalid because all responses reached the token limit with empty visible content, while a later 1.8.9 smoke completed three exact visible markers with `finish_reason=stop`. This supports a technical API-smoke distinction only. It does not establish semantic benchmark quality, model qualification, menu discoverability or Qwen4 readiness.

### 3.7 Thermal and privacy limitations

The report states that the benchmark harness does not measure GPU VRAM or CPU temperature. It therefore cannot validate thermal performance. The user's report that cooldown worked remains USER-REPORTED and should be preserved, but it must not be promoted to a harness-verified thermal result.

Raw archive content includes prompts, outputs, local paths, process IDs, runtime command lines, machine metadata and private RPG continuity content. A limited credential-pattern scan is not a publication clearance. Keep the raw archive and run records private. Any later repository staging must be a separate, curated and reviewed decision.

## 4. Revised QC register interpretation

The original preliminary register should be refined as follows. These are triage directions for QC, not PM severity assignments or implementation orders.

| Existing concern | Updated interpretation for QC |
|---|---|
| Campaign Center parameter exception | Still unresolved. The archive report does not establish the installed caller, exact invocation or target source hash. Preserve the original exception and obtain the exact call site/stack and installed file identities. |
| Execution campaign manifest mismatch | Still unresolved and remains fail-closed. Do not delete, overwrite, reset or bypass the existing state. Establish the stored and current manifest identities and the safe recovery/migration evidence. |
| Qwen3.6 menu discoverability | Still unresolved. Runtime smoke evidence does not prove the relevant target menu entries are accessible. |
| Qwen4 preparation / unexpected experimental Strata route | Not resolved by this archive report. Keep experimental preparation and promotion outside ordinary workflow until separately decided. |
| Same-model pipeline observation | Reframe as a workflow/topology reconciliation question. The archive proves heterogeneous routes exist, but does not identify the exact target path that produced the user's observation. |
| Multi-setting loops / campaign generation | Strengthened into a concrete experiment-integrity finding: different preset labels can collapse to the same effective settings. Actual applied payload and unique cell/condition identity need QC verification. |
| Pre-fix result preservation | Strengthened: scene hashes changed between attempts. Preserve all originals and do not pool across versions until source scene bodies are recovered. |
| GitHub uploader SSL failure | Still unresolved; not explained by this archive intake. |
| Thermal cooldown preservation | Preserve the reported working behaviour, but record that this archive's harness cannot establish CPU-temperature or GPU-VRAM outcomes. |
| Duplicate archive copies vs repetitions | Add an explicit count-integrity item. Duplicate file copies are mirrors, not repetitions or new generations. |
| Completed status vs truncation | Add an explicit stage-integrity item. Validate finish reason/output independently of runner status. |
| Qwen technical smoke vs model qualification | Add an explicit qualification-boundary item. Passing API smoke is not semantic qualification. |

## 5. Recommended QC work on receipt

QC should own one consolidated evidence/defect register and:

1. Obtain the original ZIP and all three companion artifacts identified by the intake report: file manifest (CSV/JSON), duplicate map and execution register. Preserve the archive SHA-256 and original paths.
2. Reconcile the 39 primary pipeline records to their exact source pipeline definitions, campaign/job identity, stage order, per-stage model/profile and request/response identities. Do not use the pipeline-level `Model` field as the topology source of truth.
3. Recover both original TaskScale and SequentialDrift scene versions from the installed workspace or a versioned backup. Compare exact scene/rubric content before pooling or comparing their runs.
4. Inspect the four Phi-labelled conditions' final request payloads, profile identities and outputs. Classify them as one effective condition unless evidence demonstrates otherwise.
5. Rebuild the counts by campaign, cell, planned repetition, attempt, dispatched generation, pre-dispatch failure, truncation and duplicate archive copy.
6. Separate runner/preflight defects, harness measurement limitations, scene/version/provenance issues, UI discovery problems and semantic model-performance findings. Do not convert a benchmark-method limitation into an assumed product-code defect.
7. Keep the original Campaign Center exception, manifest mismatch, Qwen-menu issue and uploader SSL issue open unless independent target evidence resolves them.

Use one row per job/attempt and one row per dispatched stage generation where applicable. Preserve unknown values as unknown. Do not invent missing scene content, RunIds, setting payloads or menu paths.

## 6. Decisions deliberately not made

This PM assessment does not approve:
- a generator/controller implementation, new evidence database or new data schema;
- a menu redesign, option removal or new ordinary workflow;
- any sampler/profile/model promotion or capability certification;
- a change to scene definitions or retrospective rewriting of run results;
- state reset, overwrite, migration or recovery that changes target data;
- raw archive or run-output publication to GitHub;
- runtime/model acquisition, inference, smoke, queue or benchmark execution;
- thermal/power/GPU/driver/workstation setting changes;
- Engineering implementation or PR merge.

**Next handoff:** Quality Control receives the preliminary post-installation assessment, this archive-intake PM assessment, the private ZIP and all companion inventory/reconciliation artifacts. QC owns the buglist and evidence reconciliation. UI/Design follows QC's initial findings; Engineering is consulted after UI/Design. All product and implementation decisions remain open pending that process.
