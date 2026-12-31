# Nightly batch revision specification - 2026-12-23

## Status

**Decision/specification recorded; runtime patch and revised queue are not yet installed or preflighted.** The 2026-12-23 original 100-job queue remains historical and must not be resumed unchanged or rewritten.

**Source-matrix correction (2026-12-23):** The user's Library contains `ExactRunMatrix.json` (version 1, 51,633 bytes, created 2026-12-23 05:47 UTC). It is a flattened 100-row export with `Models`, `Conditions`, and `Rows`, not the `NightlyExperimentPlan.json` shape (`ModelConditions` and `LaunchConditions`) required by the current builder. Its five model-to-four-scene assignments match the current `Registry.json` in both `main` and the intake snapshot, and its rows contain all five conditions for each model/scene. Filtering out the 20 DeepSeek rows yields exactly 80 ordinary-nightly rows. The export is therefore a usable transformation source, but it is not itself the executable plan and does not prove identity with the absent local plan file. Reconcile its condition/preset rows against the current registry and live workspace before generating a new plan; do not claim the new queue is already built.

## 1. One model-level output allowance

Add exactly one `OutputTokenAllowance` integer to each active model pack in `Config/Benchmarks/Standalone/Registry.json`. The runner and preflight must use this model-level value for every assigned scene, launch condition, and sampler preset for that model. Shared scene `MaxTokens` values must not override it. Keep the scene values as legacy scene metadata until a deliberate schema migration; do not edit fourteen scenes separately.

| Model | One output allowance | Use |
|---|---:|---|
| Phi-4-mini-instruct | 2048 | Standard nightly matrix |
| Nemotron-3-Nano-4B | 2048 | Standard nightly matrix |
| Gemma-4-26B-A4B | 2048 | Standard nightly matrix |
| L3-8B-Stheno-v3.2 | 2048 | Standard nightly matrix |
| DeepSeek-R1-Distill-Llama-8B-Uncensored | 3072 | Reserved for one dedicated reasoning-trace run, not the standard matrix |

These are requested completion-token allowances, not a promise that the full amount will fit in every context. Preflight must compute the actual applicable allowance from context limit, prompt tokens and the existing safety margin; record both requested and applied values. A reduced applied allowance is a visible warning/evidence field, not silent success. If it causes truncation, retain the run as truncated and continue the batch under the result-failure policy below.

The first revision uses the same 2048 cap for the four ordinary model families to remove a needless scene-by-scene budget variable. DeepSeek receives a separate 3072 allowance for its later long-form trace task. These values are a controlled initial revision, not yet empirically qualified.

## 2. Revised ordinary nightly scope

Exclude DeepSeek from the ordinary 20-cell model sweep. Do not spend twenty repetitive DeepSeek generations trying to score a final answer that this configuration does not reliably produce within its current budget. Keep the four other model packs and all five launch conditions per assigned scene. That yields an exact **80-job** ordinary nightly matrix (4 models × 4 scenes × 5 conditions).

Set the revised matrix target to 80 and disable the current fallback padding that adds substitute repeats when a registered model is excluded or unavailable. A missing model must be explicitly reported as excluded; it must not be disguised by fabricated repeat cells. If any of the four required standard models is unavailable, preflight should block the batch rather than quietly change its composition.

The revised queue must have a new PlanHash. It must not re-use the 100-job PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7`. Preserve the old plan, old queue and first truncated DeepSeek run unchanged as historical evidence.

## 3. DeepSeek: reasoning-trace-only evaluation

Remove DeepSeek's final answer from ordinary benchmark scoring immediately. Do not delete the raw response or pretend it did not exist: retain it, its hash, finish reason, token counts and truncation status as diagnostic provenance only. The useful evidence for the dedicated DeepSeek task is the automatically extracted model-emitted reasoning trace, with its `ReasoningText` and `ReasoningSource` recorded explicitly.

The trace is generated text, not a verified or necessarily faithful account of hidden internal cognition. Evaluate observable properties only: coverage of supplied evidence, explicit competing explanations, causal links, counterfactual checks, uncertainty/unknowns, and whether the trace reaches the required analytical milestones. Never award task success merely because a trace exists or is long. The ordinary final-answer JSON schema and final-answer quality score are Not Applicable / Not Scored for this mode.

Add one sophisticated, single-run DeepSeek task to the next results-batch/analysis-enabled batch, under a dedicated ID such as `BM-DEEPSEEK-TRACE-001`. It should include a deliberately difficult evidence pack with conflicting timeline entries, multiple plausible causes, at least one tempting but unsupported inference, and explicit unknowns. The task should require evidence-linked causal structure, competing hypotheses, disconfirmation tests, counterfactual reasoning, confidence boundaries and unresolved questions. Use one native baseline launch and one preset (D0-Base), with the reserved 3072 completion allowance. This is a diagnostic sample, not a repeatability qualification. The results-batch analyser should score the extracted trace and separately record extraction/source failures. Keep this one job outside the 80-job ordinary matrix.

## 4. Batch continuation versus critical interruption

Replace the current rule "pause on any Failed job" with an explicit per-run/per-attempt `BatchDisposition` (or equivalent `InterruptBatch` boolean). The default must be fail-closed for unknown infrastructure errors, but ordinary benchmark-result defects must not stop independent remaining jobs.

**Continue after recording the result** for:
- token truncation or finish-reason length;
- empty or malformed model content when the API request itself completed;
- raw-format/normalization warnings;
- JSON schema/structure failure;
- repeated-line or loop heuristic;
- semantic/task failure, refusal, weak answer, omitted evidence or classification mismatch;
- an analysis/classification outcome of **Not Reached**.

These outcomes remain visible as failed, incomplete, warning or Not Reached results. They are not converted to pass. The queue checkpoints the result, performs its cooldown, and proceeds to the next pending job.

**Interrupt the batch** for:
- runtime/API unavailability, lost process ownership, unexpected runtime identity change, crash, or model load failure;
- wrong model/GGUF, changed model fingerprint, launch profile, generation profile, scene or plan identity/hash;
- queue serialization/checkpoint failure or duplicate/missing job/run identity;
- inability to save/read back run evidence, raw output, or required qualification-index records;
- processor-ceiling apply/verify/restore failure or recovery-journal inconsistency;
- unclassified exceptions where the runner cannot establish that a valid inference completed and its evidence was safely persisted.

Preflight blockers stop the batch before inference. On an interrupt, record the active attempt as Failed or Interrupted according to whether inference completed, leave all remaining jobs Pending, retain the recovery journal if relevant, and do not automatically retry. A human must inspect the failure before explicit resume. A normal result failure can increment the failed count and still continue.

For a post-run results classifier, `Not Reached` is a non-critical analytical disposition. A classifier disagreement that concludes `Not Reached` is preserved as a classification mismatch, not interpreted as a runner fault. Only corrupted/missing source provenance or an analyser integrity failure should interrupt the analysis batch.

## 5. Hashing and preflight obligations

The implementation must:
1. Validate exactly one integer allowance per active model pack and reject missing, duplicate or out-of-range values.
2. Put `OutputTokenAllowance`, DeepSeek evaluation mode/participation, model inclusion status, and the exact ordinary matrix target into the immutable plan descriptor and PlanHash.
3. Ensure queue cells carry the resolved model allowance and evaluation mode; include both in the recomputed queue-cell descriptor.
4. Use the same per-model allowance in preflight scene-budget checks and in every inference request. Record requested/applied allowances for every run.
5. Treat all 80 standard jobs as serial, fresh-context requests with per-job checkpoints, cooldowns, and the existing 80% Windows processor maximum-performance transaction. Preserve exact restoration in `finally`.
6. Add tests proving: a truncated output continues; schema failure continues; a Not Reached classifier result continues; a critical runtime identity change interrupts; an evidence-write failure interrupts; processor restoration failure interrupts; and a subsequent job remains Pending after an interruption.
7. Run at least one benchmark/control optimization attempt in the revision workbench before calling the new implementation qualified.

## 6. Implementation draft and validation boundary — 2026-12-23

A draft implementation is available in [PR #2](https://github.com/ianbencher-hash/localai/pull/2), branch `codex/nightly-batch-revision-2026-12-23`. It is deliberately unmerged and not installed locally.

The branch contains:
- one `OutputTokenAllowance`, `EvaluationMode`, and nightly participation designation per registered model;
- the transformed 80-job `NightlyExperimentPlan.json`;
- runner changes to use the model cap for planned inference, store reasoning extraction separately, exclude the DeepSeek final answer from scoring, and continue after result-level failures;
- an explicit batch disposition helper and interruption path for critical errors;
- preflight changes to check the same model-level cap and include it in queue/plan identity hashes;
- a Windows PowerShell 5.1 regression script at `LocalAI/Tests/Benchmarks/Test-NightlyBatchRevision.ps1`.
- a `module.json` bump to `0.17.0`, with the new nightly plan, qualification engine and batch-disposition helper declared as required paths.

The plan transformation was cross-checked against all 100 rows in the Library `ExactRunMatrix.json` export and the current registry: the four ordinary models each retain their four assigned scenes and all five conditions, giving exactly 80 cells. Existing registry assignments and preset definitions were preserved.

**Validation boundary:** JSON parsing, matrix cardinality, registry preservation, and key source-anchor assertions passed in this review. The PowerShell 5.1 regression script has not been run because no PowerShell runtime/parser is available in this environment. The run-record persistence check also now reads the JSON back and verifies `RunId`, `QueueJobId` and `PlanHash` before the batch may continue. The repository has no GitHub Actions workflows, so no remote CI run is available. Consequently the implementation is not runtime-qualified. The dedicated DeepSeek trace scene/run is a reserved next-results-batch item and is not part of this ordinary 80-job plan.

No revised queue has been generated, no new PlanHash has been calculated, and no preflight has run. Do not merge/install this draft or invoke option 11 until Windows PowerShell 5.1 regression tests and the complete LocalAI preflight pass. Preserve the original 100-job queue and its PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7` as historical evidence; do not resume it unchanged.

The revised plan explicitly declares that exact 100-job PlanHash as its sole supersession target. When the new queue is built after installation, pending jobs may be superseded only if the active plan hash matches that value and no job is Running or Interrupted. The builder copies the active queue into `Logs/Benchmarks/StandaloneModel/QueueArchive/`, verifies the archive SHA-256 matches the source, parses the archived JSON, checks its job count and plan identity, and only then replaces the active queue. Any mismatch aborts without replacing the active queue.

## User installation interface

The target user should not be expected to execute or edit PowerShell commands. This is a narrow coding-capability boundary, not general computer illiteracy; the user has some HTML/PHP and general computer knowledge and deep expertise in specialised domains. Future LocalAI installers, diagnostics and test packages must include a double-clickable Windows `.bat` launcher with sensible defaults, numbered actions where appropriate, clear error handling and pause-on-exit behaviour. Do not present raw PowerShell commands as the normal workflow.

For this revision, use `Apply_LocalAI_NightlyBatchRevision_v0.17.0.bat` beside `Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1`. The BAT offers read-only preflight, guarded installation (automatically preflights first), and regression testing. The installer itself remains PowerShell internally, but the user does not need to type or edit PowerShell.
