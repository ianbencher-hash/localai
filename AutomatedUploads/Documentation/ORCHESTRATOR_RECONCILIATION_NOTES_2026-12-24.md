# Orchestrator Reconciliation Notes — 2026-12-24

**Status:** Working project note, based on the `uploaderworkaround` staging branch and the current orchestration chat.  
**Repository:** `ianbencher-hash/localai`  
**Reviewed branch snapshot:** `uploaderworkaround`, as of note commit `69a204c692390a55f47bb87fe323509fdd5daf28`  
**Scope:** Reconcile the completed standalone benchmark milestone, clarify the intended preflight reuse, record what the Kestrel pipeline evidence actually shows, and preserve implementation/collaboration context for the next chat.

This note is a synthesis, not an approval to merge the staging branch into `main`. Files under `AutomatedUploads/` remain uploaded evidence and snapshots. Preserve them. Promote only reviewed, reconciled changes to maintained project documentation.

---

## 1. Corrected project priority and milestone

The main work since the previous broad project review was:

1. Getting the standalone model benchmark workbench and its long sequential benchmark queue to execute successfully after repeated installer, preflight, queue and launcher problems.
2. Completing the 80-job multi-model qualification batch.
3. Preparing the next design layer: model/role qualification, pipeline comparison, deterministic output contracts, task-graph foundations and context handoff.
4. Using GitHub as the durable project/evidence repository across executor chats.

Do not describe the recent period primarily as Qwen runtime exploration or as implementation of a dynamic agent system. Those are separate future tracks. The immediate milestone is that the benchmark infrastructure finally completed a large, structured run after several cycles of repeated failure and repair.

The benchmark milestone is substantial, but it is not yet a model-quality ranking or proof that any model/preset is optimal. The current 80-run result set is awaiting human semantic review.

## 2. Preflight smoke-test reuse was intentional

The latest preflight is:

- Report: `AutomatedUploads/Logs/Diagnostics/NightlyPreflight/Preflight_20261224_023611_285_afbc52d5.json`
- Text report: `AutomatedUploads/Logs/Diagnostics/NightlyPreflight/Preflight_20261224_023611_285_afbc52d5.txt`
- Preflight ID: `20261224_023611_285_afbc52d5`
- PlanHash and recomputed PlanHash: `8d344dc924e290ae82be59c327d37cd5989d3b5e7c21d573f95a619e4f41bcbe`
- Prior matching preflight: `20261224_015524_551_604f917c`

The zero-new-smoke-test result was a deliberate recovery decision, not a missed step:

- The report explicitly defines its scope as `FailedOrMissingOnlyForMatchingPlanHash`.
- It planned 19 unique runtime/preset smoke configurations.
- It executed zero new smoke tests because all 19 had already passed under the matching PlanHash in the prior preflight.
- It carried forward 19/19 passing smoke configurations.
- It carried forward 48/48 passing scene output-budget checks.
- It revalidated all queue cells and input hashes in the current run.
- The repeated fresh checks had been failing at the same points despite the matching configurations already having passed. The last successful executor therefore chose to reuse valid results so the actual objective—getting the benchmark queue to run—could be achieved.

**Future rule:** Do not rerun an identical passing smoke test merely to make a preflight look fresh. Reuse is valid when the plan hash, scene/input hashes, model/runtime/profile identity and relevant configuration remain identical. Re-run only failed or missing checks, or checks invalidated by a changed hash, runtime, model, profile, sampler, script or other material input. Keep the source preflight ID and provenance visible.

This decision should not be retroactively reframed as negligence or as an unexplained omission.

## 3. The 80-job standalone qualification batch

Authoritative queue snapshot:

- `AutomatedUploads/Launcher/State/StandaloneBenchmarkQueue.json`
- Queue SHA: `d5a8c24ffedc20ba62f0a928181810431e203427`
- PlanHash: `8d344dc924e290ae82be59c327d37cd5989d3b5e7c21d573f95a619e4f41bcbe`

Queue facts:

- 80 jobs across four models, 20 jobs per model.
- 11 scenes and 19 unique runtime/preset configurations.
- Five experimental conditions, 16 jobs each: `BASELINE`, `CANDIDATE`, `CONTROLLED-CTX3072`, `SPECULATIVE-A`, and `SPECULATIVE-B`.
- Three launch-profile families: `NATIVE-BASELINE`, `CONTROL-CTX3072`, and `SPEC-A-CTX6144`.
- Job statuses: 54 `Completed`, 26 `CompletedWithWarnings`; no failed or interrupted queue jobs.
- All 80 post-run idle phases completed. 72 jobs used 30 seconds and 8 used 60 seconds, for 2,640 seconds (44 minutes) of scheduled idle time.
- One job explicitly records recovery of an already-saved completed inference and verification of its qualification evidence index. The other 79 records carry the normal inference/runtime/evidence-integrity disposition. Therefore, 80 queue slots completed; the evidence does **not** justify calling all 80 fresh generations.

Model-level queue statuses:

| Model | Completed | Completed with warnings |
|---|---:|---:|
| Gemma 4 26B A4B | 15 | 5 |
| Stheno v3.2 | 20 | 0 |
| Nemotron 3 Nano 4B | 10 | 10 |
| Phi-4-mini-instruct | 9 | 11 |

Warning classifications across the 26 affected jobs:

- 11 `PossibleRepeatedLoop`
- 8 `SchemaFailed`
- 7 `RawFormatNoncompliant`

Distribution by model/scene:

- Gemma: all five warnings occurred on `BM-AUDIT-001`; its other 15 cells were marked clean.
- Stheno: all 20 cells completed without an integrity warning across writing, dialogue, revision and integration tasks.
- Nemotron: all five `BM-KNOW-001` cells had schema failures; four of five audit cells were loop warnings. Its planning cells were clean and chronology was mostly clean.
- Phi: all five chronology cells and all five knowledge-boundary cells had warnings; the semantic-audit cells were clean; one audit cell had a warning.

**Interpretation limits:**

1. Queue status and output-integrity classification are not semantic quality scores. `Completed` means the generation/recording path completed, not that the answer was factually correct or fit for use.
2. The 80-run metadata marks the observed presets as replay-only (for example, `P0-Observed` / `N0-Observed` are `ReplayOnly_NotOriginalRun`). These are replays of observed settings, not the historical original outputs.
3. Jinja/thinking state is unverified in these records. The runner did not have a verified control for it. The `P1-Greedy` record says thinking OFF was specified by the source kit but not applied or verified. Do not attribute differences to thinking mode.
4. The `SPEC-A-CTX6144` launch condition changes more than one factor in the relevant comparison. Treat it as a combined speculative candidate, not an isolated context-only or sampler-only result.
5. Model fingerprints use first/last 1 MiB hashes plus file length and modification time; full GGUF SHA-256 was not computed for these large files.
6. CPU/GPU/thermal telemetry was unavailable. The fixed idle intervals are not temperature-aware cooling and do not demonstrate safe temperatures. The preflight explicitly reports telemetry unavailable and states it did not alter fan, BIOS, GPU-power or Windows power-plan controls.
7. The repository snapshot does not contain the temporary processor-ceiling recovery journal or an execution report proving the 80% Windows processor maximum-performance setting was applied and restored for this exact queue. The retained `TemporaryProcessorCeiling.lock` file is part of the designed lock mechanism and is not proof by itself that a transaction is active or completed. Do not infer the transaction outcome from that file alone.

### Initial output spot-checks, not a formal score

A limited spot-check of representative raw outputs confirms why semantic review is still needed:

- Nemotron `BM-CHRON-001` `N0-Observed` produced a seven-event response with null corrected estimates and no additional clock-comparison events in the inspected sample. This is the strongest initial signal for a chronology-specialist candidate, but it remains a replay of observed settings and is not yet human-scored.
- Nemotron `BM-KNOW-001` was schema-failed across all five conditions. The inspected baseline output misallocated evidence/knowledge between NPCs and introduced unsupported implications, so it is not currently qualified for NPC-knowledge boundaries.
- Nemotron `BM-AUDIT-001` had useful classifications in the inspected output, but it also treated the claim that the shed door was definitely never opened as supported even though the source only records no sensor opening and explicitly leaves remote use possible. Do not treat its audit output as uniformly reliable.
- Phi chronology's inspected `P0-Observed` output introduced later clock-comparison events into the event list, misattributed the P-3 comparison to Rin's notebook, and applied clock offsets to events despite the task explicitly prohibiting that. The Phi knowledge output mixed NPC evidence and added unsupported relationship/causal wording. A structurally or raw-format-compliant label does not resolve these semantic defects.
- Phi's seeded semantic-audit output identified multiple overclaims, but it needs claim-by-claim scoring against the exact rubric. Its seeded audit output also made at least one questionable/incorrect classification, so Phi should remain a candidate for targeted testing rather than be declared a generally reliable auditor.
- Gemma's inspected adjudication output handled competing claims plausibly, but the synthesis output invented major facts (including a calibrated-sensor claim and a 100%-to-91% reservoir reading that were not in the input). Its audit-loop warnings also require attention.
- Stheno had no integrity warnings in the queue, but the baseline scene outputs expose specific semantic failures:
  - `BM-DIALOGUE-001`: 295 words, within the 250–350 range, but invents a “no change in access controls” record and moves toward an unsupported internal-malfunction hypothesis; its required distributed correction behaviour is not clearly satisfied.
  - `BM-INTEGRATE-001`: 343 words, within 300–420, but the technician reveals a calibrated vibration-sensor result that she is not established as knowing, links the resident's sound to the east wall despite an explicit prohibition, and invents an acoustic scanner.
  - `BM-REVISION-001`: 103 words against a 60–100-word contract; it invents that Mara intervened after the alarm and does not clearly preserve the nominal-versus-measured distinction for pump volume.
  - `BM-WRITE-001`: 431 words against 450–650; it changes the handwritten card's exact wording, misstates what the shed sensor can establish, transfers clinic knowledge to Miro without evidence, and invents a sealed sample container and additional equipment/actions.
  
These baseline spot-checks are not a complete review of all 80 responses or all five conditions. They are enough to reject the inference that 20 clean Stheno queue statuses qualify Stheno as a reliable writer/integrator without semantic review.

Do not promote a model or preset on queue status alone. Human review should distinguish generation completion, schema validity, source fidelity, semantic task success and final usefulness.

## 4. Kestrel pipeline evidence and the matched-test requirement

The Kestrel benchmark is the best located historical comparison family for the user's stated pipeline goal. The following three pipeline records were checked directly. Their `OriginalInput` values are byte-for-byte identical in the parsed JSON and each is 5,682 characters:

1. Gemma council historical run:  
   `AutomatedUploads/Logs/Pipelines/20261219_073427_572_Kestrel_Shelf_Benchmark__Gemma_Adjudicator_and_Literary_Integration.json`
2. Nemotron chronology + Phi NPC specialists:  
   `AutomatedUploads/Logs/Pipelines/20261220_075626_771_Kestrel_Shelf_Benchmark__Gemma___Nemotron_timeline___Phi_NPC_specialists.json`
3. Gemma output-gated control variant:  
   `AutomatedUploads/Logs/Pipelines/20261220_080312_634_Kestrel_Shelf_Benchmark__Gemma_adjudication_with_deterministic_output_gates.json`

The original source and closed-scene facts are in:

- `AutomatedUploads/Documentation/Benchmarks/Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt`
- `AutomatedUploads/Documentation/Benchmarks/Kestrel_Shelf_Authoritative_Facts_v0.10.2.4.txt`
- `AutomatedUploads/Documentation/Benchmarks/Kestrel_Shelf_Authoritative_Facts_Phi_Specialists_v0.15.0.txt`

### What those runs establish

**2026-12-19 Gemma council run — `20261219_073427_572`**

- Five stages completed: DeepSeek trace, Gemma adjudication, Stheno draft, Phi audit, Stheno final integration.
- The final output is 262 words, despite the original request requiring 450–700 words.
- The Phi auditor returned only `PASS` (four characters) without a substantive correction report.
- This is an operationally completed historical council run, but it is not a quality-passing baseline. The final output missed a hard task requirement, and the auditor's PASS is not reliable evidence of fidelity.

**2026-12-20 Nemotron timeline / Phi NPC run — `20261220_075626_771`**

- All six stages ran: Nemotron chronology, Phi NPC knowledge, Gemma adjudication, Stheno draft, Phi audit, Stheno integration.
- The final stage produced 759 words against a 450–700 word contract. The deterministic output gate rejected it, so no final deliverable was presented as successful.
- The draft/final chain also mishandled Miro's watch correction: a fast watch means the corrected time is earlier than the watch reading, but the output described the sighting as closer to 02:14 instead of approximately 02:22. This is a concrete factual error that passed through the specialist/adjudication/writing path.
- This is evidence that completing every stage does not guarantee a valid final deliverable.

**2026-12-20 gated Gemma run — `20261220_080312_634`**

- DeepSeek, Gemma and Stheno completed; Phi's audit stage was truncated.
- Prompt used 3,399 of 4,096 context tokens. With the safety margin, only 441 output tokens could be applied from the 650-token request. The stage ended with `finish_reason=length`.
- No final output was produced. The deterministic gate correctly avoided presenting a partial audit as a completed result.

Other Nemotron specialist records show similar bottlenecks: some stop at the Phi audit because its 700-token output is exhausted; others reach final Stheno integration and then fail deterministic word-count/output contracts. The earlier DeepSeek specialist record `20261219_091753_392` stopped at its first chronology stage after consuming its 950-token output allowance. The original DeepSeek/Ornith council record `20261218_203152_280` stopped at the Ornith audit stage.

### Important missing evidence

A distinct one-shot, single-model output/run record for the exact 5,682-character Kestrel input was **not found in either the `uploaderworkaround` staging tree or the current `main` tree** during this review. The `main` tree contains the council pipeline definitions and council run archives, but no separate one-shot run artifact for this exact prompt. This does not prove that no such output exists in an older ChatGPT conversation or elsewhere; it means neither inspected GitHub branch currently provides it as a traceable artifact.

Before claiming a measured single-model-versus-council improvement, recover that exact single-model result from its original conversation/file if available. If it cannot be recovered, record that gap and create a clearly labelled new one-shot baseline with the exact same immutable Kestrel input, authoritative facts and scoring rubric. Do not compare against a different scene revision and call it matched.

## 5. Pipeline qualification strategy

The user's requirement is explicit:

- Reuse a test that has already been run.
- Compare single-model and council/pipeline results on the same task and source material.
- Start with short, simple pipelines.
- Do not jump immediately to a large specialist council.

The existing Kestrel input is a viable comparison source because the council variants above used an identical original prompt. The one-shot output must first be located or regenerated under a documented, matched condition.

Recommended test discipline:

1. Keep the original input, source facts, calculation plan, required output, runtime, model identities and equivalent generation presets constant wherever practical.
2. Change pipeline topology first. Do not simultaneously change model, prompt, sampler, context window and token budgets, then claim the topology caused the result.
3. Start with at most two model stages for the first pipeline proof. Give each stage one narrow responsibility and a bounded handoff. Expand only if the added stage demonstrates measurable benefit.
4. Reuse the exact historical task, not a newly invented substitute. If the full Kestrel scene is used, preserve the 450–700 word requirement, 07:40–07:45 limit, player agency, NPC knowledge boundaries and source-fidelity constraints.
5. Score the final output and each stage separately: original-obligation coverage, factual/source accuracy, chronology and uncertainty, NPC knowledge boundaries, unsupported additions, player agency, output contract, false auditor PASS, truncation, tokens, latency and model-switch cost.
6. Treat deterministic checks as structural gates, not semantic proof. A machine PASS, schema pass or successful HTTP response cannot certify factual quality.
7. Preserve each control and candidate definition and the full raw output. Record exact hashes, run IDs, profiles, presets, token budgets, finish reasons, applied limits and any unavailable telemetry.
8. Do not rerun a known failed configuration merely to repeat a known failure. Keep it as a regression record unless the input, runtime or configuration changed in a way that makes a new test informative.

The existing six-stage specialist topology remains useful as a research candidate, but it is too large to be the next default experiment. The next pipeline should be a smaller controlled proof, not another broad redesign.

## 6. Engineering foundations: what exists and what does not

Implemented or documented foundations include:

- Model-specific generation profiles and per-model presets.
- Serial multi-model runtime switching through the Runtime Manager.
- Model/context/tokenizer preflight and bounded stage handoffs.
- Pipeline stage checkpoints and failure classification.
- Deterministic output contracts and mechanical PASS-gate overrides.
- A declarative task-graph schema and deterministic validator.
- Prompt-obligation extraction contracts and source-quote provenance.
- Local hybrid retrieval foundations using BGE-M3 and FTS5, with source provenance.
- Standalone benchmark queue, plan hashes, run evidence, cooldown handling and qualification records.

Do not overstate the future components:

- The task-graph work is a schema and validator foundation, not a live dynamic planner or task-graph executor.
- The Context Handoff Manager manages per-stage context and token limits; it does not yet implement persistent cross-chat memory or autonomous agent-to-agent communication.
- Qwen 35B runtime documentation and verified downloads do not establish live inference qualification on the user's RX 6600M/gfx1032 hardware.
- A fully automatic RPG GM/campaign engine and a general Research Assistance pipeline are not complete.

## 7. Recent sampler-repair/preflight package reconciliation

Staged files reviewed:

- `AutomatedUploads/Data/upload/Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1`
- `AutomatedUploads/Data/upload/Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.7.bat`
- `AutomatedUploads/Data/upload/LocalAI_SamplerRepair_PreflightProbe_v0.7_README.txt`
- `AutomatedUploads/Data/upload/Apply_LocalAI_NightlyBatchSamplerRepair_Launcher_v0.17.2.bat`

Static source observations:

- The v0.17.3 PowerShell repair script targets Windows PowerShell 5.1, enables StrictMode 2.0, supports `-PreflightOnly`, prepares changes in memory, checks the exact 80-job plan/model/preset structure, and contains backup/rollback and UTF-8 BOM checks for apply mode.
- The v0.7 probe uses label/goto flow without parenthesized CMD IF blocks, calls v0.17.3 with `-PreflightOnly`, captures main and child logs, and pauses at completion. This specifically addresses CMD parsing problems in extraction paths containing parentheses, such as `Neuer Ordner (3)`.
- The v0.7 probe is read-only. It does not install the repair, change the queue, build the queue, load a model or run inference. Its README states the package has not been executed on the target PC.
- The staged v0.17.2 interactive launcher still points to the v0.17.1 PowerShell script. No matching v0.17.3 interactive apply BAT was found alongside the v0.17.3 script in this upload branch.

Therefore, do not treat the staged v0.17.2 launcher and v0.17.3 repair engine as a matched installer package. The v0.7 probe is the current read-only wrapper for v0.17.3; a matching apply launcher/package and target-PC verification are still a separate requirement. The earlier disappearing CMD window and StrictMode `Count` failure should remain explicit regression cases, not be treated as solved solely because the source looks plausible.

The separate NightlyPlan DisplayName hotfix notes record that v0.1 failed because a literal PlanId anchor did not match reserialized JSON, and v0.2 moved to parsed-object handling. Keep that history as evidence for testing JSON transformations semantically, not by fragile serialized-text anchors.

## 8. Orchestrator and executor collaboration contract

The current ChatGPT project role is **orchestrator/designer**:

- Maintain the project objective, architecture, authoritative state, evidence index, priorities and acceptance criteria.
- Inspect GitHub and relevant raw outputs before assigning work.
- Reconcile executor claims against source artifacts and test results.
- Decide which bounded task should happen next.
- Do not drift into implementing an unrelated subsystem while a benchmark or installer blocker remains unresolved.

Each executor chat should receive an explicit task packet containing:

- Role and single objective.
- Exact repository, branch and starting commit.
- Authoritative documents and exact source/run IDs.
- Allowed files/paths and forbidden scope.
- Required output artifacts and versioning.
- Acceptance criteria and exact tests to run.
- Distinction between static validation, Windows PowerShell 5.1 execution, live KoboldCpp inference and human semantic review.
- Stop conditions for repeated failures, ambiguous state or missing prerequisites.

Each executor must return:

- Exact changed files and hashes.
- Commit/branch and version.
- Tests performed and results, separated by test type.
- Runtime evidence, including what was not tested.
- Failures, assumptions and unresolved risks.
- Rollback/recovery instructions.
- A concise handoff of the next possible action.

Avoid simultaneous edits to the same files. If the same failure recurs without new evidence or a materially different attempt, stop the loop and return a diagnostic. Preserve failed experiments rather than overwriting them. Handoffs should be source-linked state summaries, not full transcript dumps.

Chats cannot autonomously contact one another. Until LocalAI implements real agent messaging/delegation, GitHub documents and explicit handoff packets are the bridge between executor chats. A future agent-coordination subsystem should add a persistent project ledger, versioned evidence index, bounded task messages, context-aware retrieval and provenance-preserving result returns. It should not treat a model's memory summary as authoritative project state.

## 9. Suggested next order

1. Complete a structured human review of the 80-run result set, prioritizing the warning clusters and the role-specific scenes. Do not promote presets before that review.
2. Recover the historical one-shot Kestrel result or mark it missing. Keep the December 19 Gemma council record as an operational historical control, not a passing quality baseline.
3. Define the smallest matched pipeline experiment using the same Kestrel source and exact one-shot/council comparison material. Start with no more than two model stages.
4. Only after the small pipeline demonstrates useful gains, test specialist decomposition and additional stages.
5. Reconcile the v0.17.3 repair engine with a matching apply launcher and explicitly test the CMD path-with-parentheses regression and StrictMode optional-property regression.
6. Update the authoritative project status on the maintained branch only after the relevant evidence and acceptance criteria are complete.

**Do not start another long benchmark batch merely because the first one completed.** The immediate value is in extracting reliable conclusions from the evidence already collected and using those conclusions to choose a small, controlled next experiment.
