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
- The model-specific experimental sampler values are registered in `LocalAI/Config/Benchmarks/Standalone/NightlyExperimentPlan.json` on the nightly PR branch. Their provenance is the actual KoboldCpp API Request payload captured during successful preflight `20261223_165918_045_b7a6101f`; the plan records them as observed hypotheses, not optimized or proven-best settings:
  - **Phi:** candidate `P1-Greedy`; exploratory Spec A `temperature=1.2, top_p=0.98, top_k=40, rep_pen=1, presence_penalty=1`; conservative Spec B `temperature=0.2, top_p=0.9, top_k=20, rep_pen=1, presence_penalty=0.5`.
  - **Nemotron:** candidate `N1-HighTopP`; exploratory Spec A `temperature=1.15, top_p=1, top_k=40, rep_pen=1, presence_penalty=0.5`; conservative Spec B `temperature=0.3, top_p=0.9, top_k=40, rep_pen=1.05, presence_penalty=0.5`.
  - **Gemma:** candidate `G3-Temp07`; exploratory Spec A `temperature=1.2, top_p=0.98, top_k=80`; conservative Spec B `temperature=0.5, top_p=0.9, top_k=40`.
  - **Stheno:** no distinct candidate sampler was registered. The CANDIDATE condition intentionally repeats `S0-Base` (`CandidateIsRepeat=true`). Spec A `temperature=1.35, top_k=60, min_p=0.05, rep_pen=1.05`; Spec B `temperature=0.65, top_k=40, min_p=0.1, rep_pen=1.15`. Do not interpret Stheno's baseline/candidate pair as a sampler comparison.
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

### Initial baseline-output review, not a formal score

The baseline examples were checked against their actual scene definitions and rubrics. The raw-output review now covers all 20 Stheno outputs across its four assigned scenes and the 16 model/scene baseline examples. Warning-cluster metadata was checked across all conditions for the Phi chronology/knowledge scenes, Nemotron knowledge scene and Gemma audit scene. This is still not a human-scored review of every one of the 80 outputs or every sampler/launch condition.

- **Nemotron `BM-CHRON-001` `N0-Observed`:** The inspected output returns exactly seven events, passes all deterministic structure checks, keeps corrected estimates null, and places later clock comparisons in ordering limits rather than adding them as incident events. It is the strongest initial chronology-specialist signal in this sample. It still needs human review for source fidelity and details; queue status is not a semantic score.
- Across the five Nemotron `BM-CHRON-001` conditions, two produce plausible seven-event extractions with clock comparisons kept out of the incident-event list (the baseline and Speculative-B samples). The other three expose fragility: N1 applies the later watch offset to Rin's earlier sighting despite the explicit instruction not to; the controlled-context output substitutes a clock-comparison observation for Mara's impact and misattributes the sighting/impact evidence; Speculative-A fails the certainty enum and mislabels clock/source fields. This makes Nemotron a chronology candidate for a narrow, controlled follow-up, not a robustly qualified specialist.
- **Nemotron `BM-KNOW-001`:** The task is schema-failed across all five conditions. The repeated failure is now localized: four outputs parse as JSON but supply `player_control` as a plain string instead of the required string array; the fifth speculative output is malformed JSON. The validator is correctly rejecting these. The inspected baseline also mixes evidence across NPCs and asserts knowledge/limits not established by the source. Correcting the root field type would be necessary but not sufficient to qualify this as an NPC-knowledge specialist.
- **Nemotron `BM-AUDIT-001`:** The five outputs consistently identify the nominal-volume, contamination and no-observed-action issues, but they also show repeated classification weaknesses. All five label C3 (the claim that the shed door was definitely never opened by anyone) `CONTRADICTED`, although E4 establishes only that the sensor recorded no opening and does not support a contradiction; the appropriate response is uncertainty/overstatement, not proof of the opposite. All five label C5 (Miro identified the figure) `AMBIGUOUS`, although E5 explicitly says the silhouette was unidentified. The baseline also cites nonexistent evidence ID `E10` for C10. All five leave `global_limits` empty despite the prompt asking for global limits. Four of five carry `PossibleRepeatedLoop`, but all five finish with `stop`, so this is a heuristic warning, not proven truncation. Nemotron is not qualified as an audit specialist on this sample.
- **Nemotron `BM-PLAN-001`:** The observed baseline produced a detailed tool-use plan. It is a candidate worth reviewing for exact capability names, path assumptions, validation steps and unsupported claims; do not count a plausible plan as proof of tool execution. The condition variants are not uniformly valid: the baseline has duplicate `verification` keys and an inappropriate `calculator` use for extracting line ranges; N1 omits the explicitly prohibited-action list and references an undefined earlier hash checkpoint; Speculative-A and Speculative-B outputs are invalid JSON. Do not qualify this planner from queue completion alone.
- **Phi `BM-CHRON-001`:** The inspected `P0-Observed` output adds later clock-comparison observations as events, misattributes Ilya's P-3 comparison to Rin's notebook, and applies offsets to times despite the explicit instruction not to do so. Across the five conditions, two runs fail structural chronology checks (one adds an eighth event and has missing/duplicate event fields; another fails the certainty enum), two are classified as raw-format noncompliance because the output is Markdown-fenced JSON, and one is tagged by the possible-loop heuristic. All five carry a warning, but the causes differ. This is not a chronology-specialist pass.
- **Phi `BM-KNOW-001`:** All five outputs are recorded as `MarkdownFencedJson` / `RawFormatNoncompliant`; that formatting defect is consistent across conditions. The semantic defects are separate and vary by preset: the baseline gives Tamsin evidence IDs for C-1 and Rin's notebook despite the explicit statement that she has seen neither, and gives Ilya Mara's statement M-1 as an evidence source; the controlled-context output transfers Mara's impact to Rin and treats Mara's hearing as an explicit limit; Speculative-A gives Rin C-1 and Tamsin both C-1/R-1; Speculative-B transfers Mara's impact to Rin and assigns R-1/C-1 evidence to other NPCs who have not seen those sources. The greedy variant is closer to the access boundaries, but one condition is not enough to establish reliability. The raw-format warning and semantic knowledge-boundary defect are distinct issues. Do not qualify Phi as an NPC-knowledge specialist.
- **Phi `BM-AUDIT-001`:** The inspected P0 output marks C3, “The shed door was definitely never opened by anyone,” as `SUPPORTED`, while its own reason says remote use cannot be ruled out. That is internally inconsistent and the classification is not justified. This was the Phi audit output, not Nemotron's. Across all five conditions, the other outputs more often reject or qualify that claim, but the controlled-context output also marks C4 (remote-panel operation remains possible) as `UNSUPPORTED` despite E1 explicitly listing a remote main-building panel as possible. Some outputs use pseudo-quotes or paraphrases in a field requiring the smallest source fragment. The audit task shows useful detection of many seeded errors but unstable claim-by-claim classification and evidence quotation. Keep Phi as a bounded audit candidate only, with a second independent verifier.
- **Phi `BM-SEMANTIC-001`:** Across all five conditions, the outputs identify several seeded overclaims (false precision, unsupported figure action/identity, contamination certainty, and investigator-agency violations), but four of five accept the statement that 145.2 L was delivered into the reservoir even though the evidence only supports nominal arithmetic and does not establish the destination. One condition catches the destination issue. Another labels the investigator-suspicion claim `SUPPORTED` while its explanation says it is unsupported. The outputs are Markdown-fenced JSON. This is a candidate for bounded auditing with deterministic/source checks, not a reliable final authority.
- **Gemma `BM-ADJ-001`:** The inspected output correctly rejects unsupported panel attribution and the causal link between the silhouette and pump operation, and preserves the nominal arithmetic distinction. It is one of the stronger adjudication signals in the current sample. However, the raw output is wrapped in a Markdown JSON fence despite the instruction to output JSON; this is a format defect even though this scene has no machine-enforced schema score.
- Across all five Gemma `BM-ADJ-001` conditions, the central adjudication is broadly consistent: they reject assigning the panel operation to a local/remote location without evidence and reject linking Miro's silhouette to the operator. One G0 variant nevertheless says the door sensor confirms no physical breach, which overstates what a no-opening sensor record establishes. All five outputs are Markdown-fenced JSON despite the JSON-only instruction. Gemma is a promising adjudication candidate, not yet an accepted winner.
- **Gemma `BM-AUDIT-001`:** The inspected baseline classifies the ten seeded claims plausibly and distinguishes nominal arithmetic, measurement uncertainty, remote operation and contamination uncertainty. All five conditions carry `PossibleRepeatedLoop`, but their `finish_reason` is `stop`; this heuristic is not, by itself, proof of truncation or an actual runaway generation loop. The repeated warning still deserves investigation, but should not be treated as a failed answer without examining what triggered the classifier.
- **Gemma `BM-SEMANTIC-001`:** It catches most seeded overclaims, including false precision, unsupported figure actions and contamination certainty. One proposed correction says the evidence suggests the remote panel may have been used, which is stronger than the source supports: the panel is a possibility, not an established use. This is an auditor candidate with a specific inference-control weakness.
- **Gemma `BM-SYNTH-001`:** The inspected output's 100%-to-91% calibrated-sensor decline is explicitly supported by F1; it was not invented. The synthesis largely preserves the distinction between the primary calibrated reading, lower-quality secondary gauge, uncorroborated rumor and unknown cause. Its source list for the established decline could be tighter (F1 is the direct measurement; F6 is a specialist restatement), but the earlier claim that this output fabricated the reading was incorrect and is withdrawn.
- Across the five Gemma `BM-SYNTH-001` conditions, four broadly preserve the distinction between the primary calibrated measurement, lower-quality secondary gauge, uncorroborated rumor and unknown cause. The speculative-A output incorrectly treats the 9% primary result and 9–13% secondary range as a substantive conflict, even though F1 is the calibrated primary measurement and F2 is explicitly lower quality. Source attribution is also sometimes padded with F6/F8 specialist restatements rather than the direct primary source F1. The output family is promising for evidence synthesis, but the specialist/source hierarchy must remain explicit.
- **Stheno `BM-DIALOGUE-001`:** Across all five conditions, three outputs are below the 250-word minimum (188, 227 and 230 words); the other two are within range (270 and 295). The 295-word output invents a “no change in access controls” record. Other variants misstate the 08:15-to-08:30 interval as “almost an hour,” move the alarm to 08:05 instead of about 08:20, invent a one-to-two-minute alarm duration, or introduce unsupported hypotheses. The required correction by each of the three characters is not consistently achieved.
- **Stheno `BM-INTEGRATE-001`:** Across all five conditions, none cleanly satisfies the knowledge/provenance contract. Four outputs disclose the east-wall vibration-sensor result to the technician/resident despite no established access; the remaining output invents a sudden physical vibration and an acoustic expert. Two outputs also fall below the 300-word minimum (152 and 253 words); the other three are within range. Some outputs explicitly link the resident's sound to the east wall or use unsynchronized sensor/clock readings as if they could be compared.
- **Stheno `BM-REVISION-001`:** Four of five conditions exceed the 100-word maximum (103, 118, 114 and 155 words). The one output within range (97 words) still adds an unsupported claim that operations resumed. Other variants invent Mara investigating or shutting down the pump, suggest a likely action the source explicitly does not establish, or add unsupported testing/causal sequence. The task is not reliably solved by changing the sampler.
- **Stheno `BM-WRITE-001`:** All five conditions fall below the 450-word minimum (316, 353, 431, 405 and 341 words). Across those outputs, recurring defects include invented handwritten-card text, false claims about what the shed sensor proves, unsupported panel/log access, transfer of symptom/medical knowledge to Miro, invented evidence or equipment, and unsupported actions by Leena/Tomas/Miro. None qualifies as a grounded final-scene writer on this test.

These baseline examples show why the warning classifications and the semantic rubric must be considered separately. A clean queue record may still contain factual, knowledge-boundary, task-contract or format errors. Conversely, a warning can be an integrity heuristic rather than a direct semantic verdict. No model should be promoted based on these spot-checks alone.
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

A distinct one-shot, single-model output/run record for the exact 5,682-character Kestrel input was **not found in the `uploaderworkaround`, `main`, `codex/nightly-batch-revision-2026-12-23`, `codex/single-model-launch-qualification-v0.1.0`, or `feature/single-model-launch-qualification-v0.17.0` trees** during this review. The working branches contain the council definitions and council run archives, but no separate one-shot run artifact for this exact prompt. This does not prove that no such output exists in an older ChatGPT conversation or local archive; it means the inspected repository branches do not currently provide it as a traceable artifact.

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

## 9. Repository branch roles and source reconciliation

The GitHub branches have distinct purposes and must not be treated as interchangeable:

- **`main`** currently points to `e17161946bf8b4ae919cbc5fccf30a19c63e0939`. Its tree contains the older launcher/queue state and does not contain the newer `NightlyQualification.ps1`, `NightlyExperimentPlan.json`, dedicated nightly regression test or BAT-window diagnostic.
- **`codex/nightly-batch-revision-2026-12-23`** points to `75af86f968112e4c3b3a7151c7afde81e3eb1351`, is 90 commits ahead of `main` and zero behind, and is the forward-only source branch for the nightly revision. It contains the 80-job plan builder, `NightlyQualification.ps1`, the updated benchmark runner, `Test-NightlyBatchRevision.ps1`, the BAT-window diagnostic, and substantially expanded installation/recovery documentation. PR #2 (`Revise nightly batch: model-level token caps and critical-only interruption`) remains **open, draft and unmerged**. Its branch contents are not proof that those exact files were installed on the user's laptop.
- **`uploaderworkaround`** is the evidence/patch staging branch. It contains the current 80-job queue and qualification evidence, raw output logs, diagnostic reports, uploaded patch packages and this reconciliation note. Do not merge the entire `AutomatedUploads/` tree wholesale into `main`.
- **`feature/single-model-launch-qualification-v0.17.0`** is diverged from current `main` (5 commits ahead, 58 behind); its changes affect the KoboldCpp and RuntimeManager launch paths plus StandaloneBenchmarks. It is a prototype to inspect and selectively port, not a safe wholesale merge.
- **`codex/single-model-launch-qualification-v0.1.0`** is also diverged (4 ahead, 58 behind) and includes duplicate/add-remove attempts around the launch qualification workbench. Do not use it as the current base.

### Exact source-copy comparison

The uploaded snapshots were compared against the nightly PR branch:

- `AutomatedUploads/Launcher/Engine/Benchmarks/NightlyQualification.ps1` is text-identical to `LocalAI/Launcher/Engine/Benchmarks/NightlyQualification.ps1` on the nightly PR branch after removing the UTF-8 BOM and normalizing CRLF/LF line endings.
- `AutomatedUploads/Launcher/Modules/StandaloneBenchmarks/run.ps1` is byte-identical to the nightly PR branch version.
- `AutomatedUploads/Tests/Benchmarks/Test-NightlyBatchRevision.ps1` is **not** identical to the PR-branch regression test. The uploaded version adds a UTF-8 BOM assertion for the nightly engine script and the test script itself (the new check reads the first three bytes and requires EF BB BF). The PR branch version lacks this check. This is a legitimate regression-test improvement to reconcile, not evidence that it is already in the PR branch or installed locally.
- The staging branch's uploaded source copy of `NightlyQualification.ps1` has a BOM; after removing it, its text matches the PR branch's no-BOM content. Keep the BOM distinction explicit because Windows PowerShell 5.1 has already had an observed no-BOM/ANSI-decoding failure on non-ASCII patch anchors.

### Current source-of-truth rule

Use the nightly PR branch as the current source-development line for the 80-job revision, the upload branch as the evidence intake/patch snapshot, and `main` as the current merge base. Before promotion, reconcile the uploaded BOM regression-test addition and the current target-machine installed hashes. The fact that the 80-job run succeeded establishes that the user's actual installed/runtime path got through the run; it does not, by itself, establish that every current PR-branch file or staging snapshot is installed.

The nightly handoff and incident catalog are chronological. Newest addenda supersede old “blocked” statuses. The relevant progression includes the disappearing BAT launcher, CMD path-with-parentheses parsing, missing `DisplayName`, missing `QueueWaitSeconds` in the evidence index, recovery of the first completed inference, and a later recovery atomic-replacement defect. Preserve each incident and regression guard; do not collapse them into a vague “installer problems fixed” note.

## 11. Additional benchmark inventory and next-campaign preparation

A further scan of the staging branch identified 75 older machine-readable standalone JSON run records dated 2026-12-20 under `AutomatedUploads/Logs/Benchmarks/StandaloneModel/`:

- Phi-4-mini-instruct: 20
- Nemotron-3-Nano-4B: 17
- DeepSeek-R1-Distill-Llama-8B-Uncensored: 12
- Stheno v3.2: 12
- Gemma 4 26B A4B: 8
- Six early records omit the model name in the filename, but their JSON metadata has now identified them: four Phi chronology records (run IDs `20261220_160346_824_93d63688`, `20261220_160346_994_308fb694`, `20261220_160347_032_62683d54`, `20261220_160347_071_7fc03364`), one Phi NPC-knowledge record (`20261220_161336_717_5c2386d6`), and one Nemotron NPC-knowledge record (`20261220_161336_757_c8701362`). These are already included in the counts above.

These records include earlier chronology, NPC-knowledge, audit, planning, semantic, causal, hypothesis, consistency, adjudication, synthesis, writing, integration, dialogue and revision tests. Reuse them where source version, model identity, runtime and request settings match. They are not automatic quality passes. The December 20 manual review remains a separate source of evidence and should be reconciled with raw JSON outputs rather than replaced by a single summary.

The full original Kestrel scene prompt is also present as `AutomatedUploads/benchmark1.txt` and `LocalAI/benchmark1.txt`; these are identical (Git blob `eb6e98a96c4675ebbe92c0b49474748fa524893c`, normalized content length 7,923 characters). The archived `Kestrel_Shelf_Benchmark_Original_Source_v0.10.2.txt` differs only by a trailing newline. These are prompt/source files, not the corresponding model output. The shortened 5,682-character council input remains a separate, matched input used by the historical pipeline runs.

Three new candidate scene definitions have been staged under `AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/`:

- `BM-TRACK-001`: narrow exact-entity tracking, with ambiguous custody, unverified movement and same-prefix decoy records.
- `BM-DISTILL-001`: compact handoff retaining provenance, hard constraints, uncertainty and next permitted action.
- `BM-ROUTE-001`: synthetic capability registry and context-budget route selection, including a required distiller route, a direct route, an untested wide model and a retired model.

The staged campaign design is `AutomatedUploads/NextBenchmarkBatch/CAMPAIGN_DESIGN_2026-12-24.md`; its README is `AutomatedUploads/NextBenchmarkBatch/README.md`. These are design assets only. The new scenes are not active registry entries, there is no runnable queue, and no inference/runtime/installation was performed as part of this preparation.

The design explicitly separates the full Kestrel scene task from the matched 5,682-character council input, and treats Qwen3.6 and Swift Qwen4 as separate runtime/model tracks. Qwen runtime qualification must precede Qwen semantic and pipeline benchmarking. The campaign also treats context-distillation utility as a paired downstream experiment: a compact packet must be tested by the same specialist against the full-source control, not scored only for brevity.

## 10. Suggested next order

1. Complete a structured human review of the 80-run result set, prioritizing the warning clusters and the role-specific scenes. Do not promote presets before that review.
2. Recover the historical one-shot Kestrel result or mark it missing. Keep the December 19 Gemma council record as an operational historical control, not a passing quality baseline.
3. Define the smallest matched pipeline experiment using the same Kestrel source and exact one-shot/council comparison material. Start with no more than two model stages.
4. Only after the small pipeline demonstrates useful gains, test specialist decomposition and additional stages.
5. Reconcile the v0.17.3 repair engine with a matching apply launcher and explicitly test the CMD path-with-parentheses regression and StrictMode optional-property regression.
6. Update the authoritative project status on the maintained branch only after the relevant evidence and acceptance criteria are complete.

**Do not start another long benchmark batch merely because the first one completed.** The immediate value is in extracting reliable conclusions from the evidence already collected and using those conclusions to choose a small, controlled next experiment.


---

## 12. Cross-read addendum — role parameters, speculative A/B outputs, executor delta (2026-12-24)

This addendum follows a closer cross-read of the last benchmark/design cycles. It supersedes the earlier temporary assumption that the December 24 raw run records were absent from the staging branch.

### 12.1 Exact archive location and review scope

The full December 24 archive is present at [`AutomatedUploads/Logs/Benchmarks/StandaloneModel/`](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel). It contains 80 timestamped JSON records with matching text outputs for PlanHash `8d344dc924e290ae82be59c327d37cd5989d3b5e7c21d573f95a619e4f41bcbe`.

The first cross-read missed these files because it filtered the tree using an incorrect path/date pattern. That earlier claim of a missing archive is withdrawn. The 80 files were not missing and the user should not rerun the 80-slot campaign merely to recreate evidence that is already stored.

The current human review is not a formal scored review of every one of the 80 outputs. It includes all 20 Stheno outputs, the 16 model/scene baseline examples, warning-cluster metadata across conditions, and direct comparison of all 32 Speculative-A/Speculative-B outputs in the four assigned scenes for each of the four models. Keep those evidence scopes distinct.

### 12.2 What the 32 speculative outputs show

The exact sampler payloads remain those listed in Section 3 above. The conditions are compound:
- Speculative A: exploratory sampler plus context 6144.
- Speculative B: conservative sampler plus context 3072.
- The prompts generally fit within 3072 tokens, but context still differs, so A/B is not a pure sampler-only comparison. Model-specific samplers also changed several dimensions at once (temperature, top_p, top_k, min_p, repetition and/or presence penalty).
- All compared speculative generations finished with `finish_reason=stop`; the meaningful differences were output content, schema/format compliance and task fit, not runtime crashes or output truncation.

Condition-specific highlights:

**Nemotron chronology — strongest single A/B distinction**

- Spec A run `20261224_004325_694_6a0324d1`: emitted seven records but used invalid certainty `estimate`, mislabeled the P-3 clock status, and allowed a one-time clock-comparison observation to contaminate the chronology. Deterministic schema failed.
- Spec B run `20261224_004325_701_df793a19`: emitted the intended seven evidence events, left corrected times null, and placed P-3/D-2/wristwatch one-time clock comparisons in ordering limits. Deterministic schema passed. It is one of the two plausible Nemotron chronology samples in the five-condition review (the other is baseline).
- This is a legitimate narrow follow-up candidate, not a repeatability or qualification pass. Re-test with context fixed at 3072 and separate temperature/top_p changes.

**Nemotron knowledge, planning and audit**

- Both speculative knowledge variants remain unqualified. Spec A is malformed JSON; Spec B fails the `player_control` type contract and still assigns cross-source knowledge to characters who did not have access.
- Spec A planning output is malformed JSON (including comments and a missing separator). Spec B is parseable but makes ungrounded filesystem/path/output-folder assumptions. Neither is a verified executable plan.
- Both speculative audit outputs misclassify the lack of door-sensor evidence and the figure's unobserved actions as contradictions rather than unsupported/overstated claims; both leave requested `global_limits` empty. Their claim-level analysis catches some seeded errors, but neither qualifies the role.

**Gemma adjudication and audit**

- Spec A and B both reject the unsupported local/remote panel attribution and the proposed causal link between the silhouette and pump operation. Spec B is more cautious in marking the silhouette/operator relationship unresolved rather than categorically rejecting it.
- Both speculative audit outputs are broadly sensible on most claims. Both misuse `global_limits` by filling it with claim IDs rather than actual limitations. The difference between them is not sufficient to establish a sampler winner.

**Gemma synthesis and semantic audit**

- Spec A synthesis run `20261224_004326_033_99299601` treats the 9% primary calibrated reading and the 9–13% lower-quality secondary gauge range as a substantive conflict.
- Spec B synthesis run `20261224_004326_039_4285db40` preserves the calibrated-primary versus lower-quality-secondary distinction more accurately, although its source list relies too heavily on specialist restatements instead of the primary F1 record.
- On BM-SEMANTIC-001, Spec A accepts the claim that 145.2 L was delivered into the reservoir, despite the source supporting nominal arithmetic rather than measured destination/output. Spec B correctly marks that claim as overstated. Both catch most of the other seeded problems, but both state too strongly that absence of door activity suggests remote-panel use instead of saying remote operation remains merely possible.
- These runs suggest B is the better source-hierarchy/measurement-control candidate in these tasks, not a general Gemma sampler recommendation.

**Phi chronology and NPC knowledge**

- Both speculative chronology variants produce seven records but fail the required event identity set: they introduce clock-comparison observations as incident events and omit required witness events (Rin and/or Mara). Both are Markdown-fenced despite JSON-only instructions; shape/schema success must not be mistaken for task success.
- Both knowledge variants cross-contaminate character knowledge. Spec A assigns C-1 to Rin and C-1/R-1 to Tamsin despite explicit access restrictions. Spec B transfers Mara's impact to Rin and spreads evidence references across characters without access. Neither is qualified.
- On BM-AUDIT-001, Spec A is somewhat more complete in evidence citation; Spec B leaves C7 without an evidence ID or quotation. Both still contain classification defects.
- On BM-SEMANTIC-001, Spec B corrects the player-agency/suspicion item that Spec A contradictorily labels supported despite explaining it as unsupported. Both miss the nominal-arithmetic versus measured-delivery distinction. Neither should be treated as a reliable final auditor.

**Stheno writing, dialogue, integration and revision**

- BM-WRITE-001: Spec A produced 406 words; Spec B 346. Both missed the 450-word minimum. A was closer on length but still invented or overstated scene facts.
- BM-INTEGRATE-001: A produced 323 words and B 256. A met the 300-word minimum; B did not. Both exposed east-wall vibration-sensor information to a character whose access was not established.
- BM-DIALOGUE-001: A produced 194 words and B 273. B met the 250-word minimum, A did not; output length alone does not establish dialogue/knowledge-contract success.
- BM-REVISION-001: A produced 117 words and B 159, both exceeding the 100-word maximum. Neither reliably obeyed the concise revision contract.
- The aggressive A setting did not create a repeatable quality improvement. Keep Stheno's existing role candidacy separate from sampler success; do not widen it based on clean queue status.

### 12.3 What to test next from these findings

- **Gemma:** preserve G0 baseline and G3-Temp07 as role-specific candidates. The B profile is worth a matched, context-fixed follow-up on BM-SYNTH-001 and BM-SEMANTIC-001 because it handled source-quality distinctions better in these samples. Isolate temperature first; then independently test top_p/top_k. Do not carry all three A/B changes forward as one “better” preset.
- **Nemotron:** retain the narrow chronology candidate. Compare the Spec B outcome with the official reasoning baseline by changing only temperature first at context 3072; then separately test top_p. Repeat at least three times. Preserve the corrected uncertainty rule and event set. Do not yet rerun knowledge until the JSON field/type/access-boundary issue is addressed in the prompt/validator design.
- **Phi:** keep a bounded audit hypothesis only. Compare P1 greedy, Spec A-like and Spec B-like temperatures at fixed context and fixed other samplers, using BM-AUDIT-001 and one strict semantic-audit case. Evaluate evidence citation and claim classification, not just output JSON shape. Do not continue chronology/knowledge qualification without a meaningful task/prompt/role change.
- **Stheno:** do not launch another broad sampler sweep. Its A/B profiles did not repair source leakage, unsupported detail or word-limit failures. First determine whether a rewritten task contract or a different role is worthwhile; test the existing one-factor temperature 0.8 analytical candidate only if there is a specific factual-review use case.
- **DeepSeek:** it was not included in this 80-run batch. Its known pipeline issue is reasoning/output-budget exhaustion; tune output budget/role fit, not temperature as a proxy fix.
- **Qwen:** no generation tuning until each runtime/model passes independent technical qualification on the user's RX 6600M/gfx1032 machine.

These are hypotheses for controlled follow-up, not promotions. Because the 2026-12-24 A/B comparison changed context and multiple sampler variables, the next tests should pin context to 3072 (where prompt+output budgets fit), then vary one sampler dimension at a time. Use at least three independent generations per condition, retain exact request payloads and compare against existing runs before adding queue cells.

### 12.4 Executor delta and source map

The focused post-benchmark handoff is [`EXECUTOR_DELTA_HANDOFF_2026-12-24.md`](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/NextBenchmarkBatch/EXECUTOR_DELTA_HANDOFF_2026-12-24.md). Model-specific parameters and A/B interpretation are in [`PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md`](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/NextBenchmarkBatch/PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md). The complete campaign design and the three new candidate scenes remain under `AutomatedUploads/NextBenchmarkBatch/`.

The existing pipeline work is already recorded in Section 4 and the v0.14.1/v0.15.0 review documents. It is evidence of operationally completed and failed-quality pipelines, not a qualified end-to-end pipeline winner. The next executor should not spend its next task re-running old pipeline topology. Implement and qualify Qwen runtimes/model lifecycle as a distinct gated engine track first; then build the corresponding short role/technical benchmarks. Keep the broader campaign orchestrator separate until engine adapters and their stop/recovery behavior are proven. Reconcile the runtime/benchmark evidence with the orchestrator before any Qwen pipeline qualification.

---

## Qwen-family handoff update — 2026-12-25 (v0.2.5)

Use [QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md) as the latest Qwen executor handoff. It supersedes Qwen handoff v0.2.4.

Important target evidence correction:
- RustingStrata 1.8.8 Qwen3.6 server lifecycle passed: correct API model ID, explicit API unload acknowledgement, ownership revalidation and exact PID stop.
- The three API smoke calls did not return a visible answer. They all finished with finish_reason=length, empty message.content and partial reasoning_content.
- The prior SmokeStatus=Passed was a controller classification false positive. The old smoke accepted reasoning_content alone.
- v0.2.8 fixes this and requires three exact visible completions with finish_reason=stop. This new smoke has not yet been run on target hardware.

Current code/docs:
- v0.2.8 code stages RustingStrata 1.8.9 side-by-side; v1.8.8 is preserved.
- New options 17-21 download, preflight, start/smoke, stop and optionally benchmark 1.8.9.
- The package workflow and regression suite exist, but CI and target installation must be verified before claiming release readiness.
- No runtime binary was installed on the user's machine by the GitHub source/documentation updates.

Project runtime decision:
- RustingStrata is the preferred Qwen-family runtime candidate, subject to target validation.
- KoboldCpp remains the established general-purpose runtime/launcher; do not replace or reconfigure it.
- llama.cpp remains an optional comparison/fallback.
- PolyStrata stays experimental due unresolved gfx1032 Windows support.
- RustingStrata 1.8.9 is the preferred first Qwen4 PLE-disk feasibility candidate; no Qwen4 runtime lifecycle is yet exposed or target-qualified.
- Gemma remains a possible specialist on RustingStrata only if its exact model/runtime and role quality earn qualification.

Benchmark policy reaffirmed:
- The goal is reliable, correct, complete task and pipeline output, not maximum tokens/sec. Long processing times are acceptable when quality and completion are good.
- The existing EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2 remains authoritative for its already-defined baseline queue.
- Suitable later campaigns must include the unchanged baseline plus a notable set of speculative compound parameter bundles (multiple related settings changed together), followed by refinement of promising bundles. One-factor tests may diagnose bundles but must not replace that established compound exploration.
- Qwen-family capability/parameter supplement: [QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md](QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md).
- BM-CODE-001 has been added as a later coding-role scene. It is not part of the approved first Qwen entry battery.

Do not launch semantic Qwen benchmark queues until the corrected visible API smoke and clean unload/stop pass for the exact model/runtime version.

### v0.2.8 package validation update (2026-12-25)

The Windows CI status referenced by the Qwen handoff is now resolved:
- Run 51707364108 completed successfully.
- PowerShell parser/regression suite, exact package assembly and artifact upload all passed.
- Artifact ID 17816718960, package name LocalAI_Qwen35Inference_v0.2.8.
- Extracted installer ZIP: 71,853 bytes, SHA-256 fa57505160b3512ebf392d0ad3a75d58f4cdcdd5053a4b4791868f2b18c6be30.
- The 13 expected payload files were independently listed and verified after extraction.

The legacy v0.2.7 workflow has been replaced with a valid manual-only retirement workflow after malformed leftover trigger lines caused unnecessary old-workflow failures on push events. The v0.2.8 workflow remains the active packaging workflow.

This resolves package/CI validation only. Target-side v1.8.9 download, device preflight, three exact visible smoke responses and unload/stop are still outstanding. See the latest Qwen handoff v0.2.5.

---

## Qwen-family executor update — 2026-12-25 v0.2.6

Latest Qwen handoff:
[QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.6.md)

Chat-specific execution memory:
[EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md](EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0550_v0.1.md)

Current Qwen campaign authority:
[EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.3.md)

Current Qwen capability/runtime/preset supplement:
[QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md](QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md)

### Target runtime evidence correction

The user downloaded RustingStrata v1.8.9 and verified its SHA-256 at the target. Option18 preflight passed exact Qwen3.6 model/runtime hashes, RX6600M/gfx1032 Vulkan and device-coherent memory. Option19 started the server on port8081 (PID9056) and Qwen3.6 loaded far enough to enter the API smoke code. The smoke crashed because the controller assumed optional reasoning_content existed. This is a PowerShell response-shape bug, not a Vulkan preflight failure. Option20 then received explicit POST /api/unload success=true/unloaded=true/waiting=0, revalidated ownership and stopped the exact PID. Archive: Qwen36RustingStrata189Server.json.stopped-20261225_053519.json.

### v0.2.9 patch and package

Module v0.2.9 adds optional JSON property reads for PSCustomObject/IDictionary responses; synthetic tests cover content-only and dictionary responses plus missing content, reasoning-only/truncated, wrong marker and request errors. Windows CI passed in run51728746455; artifact17825827940. Extracted installer size75,956 bytes, SHA-256 fb6f7eaf0b661d1acb59a8077769a3ac95796b376dcd8af011a58845fa608664. This proves package/regression integrity, not target generation. Corrected target smoke remains outstanding.

### Runtime/pipeline architecture update

RustingStrata remains the preferred Qwen runtime, not a universal KoboldCpp replacement. Current RustingStrata docs list smaller Qwen architectures and some other families; the exact GGUF architecture must be checked. Gemma4's RustingStrata code path is greedy-only/CPU-attention, so sampler tuning may need another runtime. KoboldCpp remains the general-purpose engine for current supported models.

RustingStrata documents POST /api/load and /api/unload plus per-model prompt-cache files. A single long-lived server may eventually support unload/load of different models at pipeline stage boundaries, avoiding repeated process startup. This has not been implemented or tested locally. Keep the current per-model lifecycle until the Qwen3.6 smoke and API benchmark are stable. The orchestrator may change only future unstarted stages using completed stage evidence; it must never mutate a running generation.

### Qwen benchmark order

The first matched Qwen3.6/Qwen4 suite is four existing scenes: BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001, BM-SEMANTIC-001. Each model receives its thinking baseline plus three compound multi-parameter sampler presets, three fresh repetitions per scene/preset, 48 semantic generations per model. Qwen3.6 first; Qwen4 after its separate read-only PLE-disk/runtime/API qualification. Context4096 and scene output caps remain fixed during the first sampler comparison. Older single models retain their own existing evidence-based scene assignments.

After the Qwen batteries, split new all-model work into three data sets: standalone model capability/presets, multi-model pipelines, and controller/orchestrator. Runtime/offload qualification remains separate. Promote single-model launcher starter presets only after repeatable role-specific results and human review; preserve old IDs/settings/rollback.

The detailed Qwen capability supplement also records SenseNova-Decision-4B as a possible discrete decision/ranking/action-validation specialist, not a generative controller replacement; and records the Reddit Qwen4 preheat/cache/MTP/Flash Attention report as hypothesis material only.


---

## Qwen-family executor update — 2026-12-25 v0.2.7

Current handoff:
[QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.7.md](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.7.md)

Current context snapshot:
[EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0700_v0.2.md](EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0700_v0.2.md)

Current campaign authority:
[EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.4.md)

Append-only target runtime evidence:
[QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt](QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)

### Qwen3.6 1.8.9 target result: now passed

The corrected v0.2.9 API smoke has now passed on the target laptop: three exact visible `QWEN36_RUNTIME_OK` completions, each `finish_reason=stop`, RunId `20261225_064253_897_debbbe0a`. The API model ID matched. Option20 confirmed API unload (success=true, unloaded=true, waiting=0), revalidated ownership and stopped exact PID1224. A separate CLI technical benchmark completed with exit0, RunId `20261225_064539_363_be43aee3`: prefill44.4/71.0 tok/s at prompt512/2048 and decode38.6/45.6 tok/s. It was uncalibrated, two repetitions; temperature and dedicated VRAM were not measured. This qualifies the fixed Qwen3.6/RustingStrata1.8.9 API path for semantic pilot entry only. No semantic quality or role qualification has yet been earned.

### Critical change: pilot before long batch, per-scene context

The first 48-job proposal revealed that one poor context assumption can replicate failures across the entire matrix. For any new model without baseline evidence for the exact runtime/task envelope, first run a small baseline pilot over suitable model-specific scenes. For Qwen, this means one thinking-baseline generation on each of BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001 and BM-SEMANTIC-001. Review the outputs and require explicit approval before long-queue release.

Do not apply one context size globally across the four scenes. Tokenize each rendered request with its exact model tokenizer/chat template, include the unchanged output allowance and runtime reserve, and select a safe, feasible context per scene. Hold that scene's validated context/output cap constant across its sampler-only presets. If the scene cannot fit, stop it before the long queue; do not silently shorten its output allowance. A pilot generation may count as baseline repetition1 only if its complete model/runtime/prompt/template/context/output/settings/runner identity matches. Four reusable pilot outputs leave 44 further generations in the 48-job matrix.

**Same-patch delivery is mandatory:** pilot, context planner, explicit review gate, strict reuse, complete baseline plus compound-preset queue, context grouping/reload, failure circuit breaker, append-only evidence, checkpoint/recovery, BAT UI and relevant regression tests must be delivered together. Do not release pilot-only mini-patches and then spend days hotfixing the long queue.

### Browser chat observation

The RustingStrata browser chat page did not open automatically. The user opened it manually after a manual model unload, then manually again after a benchmark had automatically unloaded the model. A future LocalAI UX patch should add an explicit, owner-aware Open Chat Window action with server/model state checks. Do not open browser windows automatically during smoke or unattended runs.

The previous sections in this reconciliation file are historical snapshots. Use v0.2.7 handoff, context snapshot and campaign v0.4 for current status and next action.


---

## Integrated benchmark programme update — Qwen + legacy models + multi-scenario support pilots (v0.5)

Current programme authority:
[EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md)

Current executor handoff:
[QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md)

Current compact context:
[EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0715_v0.3.md](EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0715_v0.3.md)

### Fallback lanes are mandatory in the same patch

The long queue is no longer one indivisible block. It is partitioned into core baseline, independent compound-preset, per-scene/context and conditional lanes. If one preset is non-viable, unaffected approved lanes can still run. A scene/context failure holds only that cell. Shared runtime/model/API identity failure blocks dependent lanes. Unattended execution continues approved lanes while preserving failed/held lane state and checkpoints. A semantically weak single sample is held for review, not automatically rejected; deterministic failures can hold immediately. Repair produces a new versioned lane/queue, not an overwrite.

This fallback, the pilot, per-scene context planner, full queue, BAT UI and tests must ship together. It cannot be deferred to a later hotfix.

### Planned batch shape

- Qwen3.6: seven-request viability pilot, then 48 semantic generations if approved and lane probes pass. Qwen3.6 target technical smoke/unload/stop and CLI benchmark already passed; no semantic role score yet.
- Qwen4: separate exact model/PLE/RustingStrata1.8.9 lifecycle and semantic pilot/48-job matrix only after independent qualification.
- Existing models: 42 core requests (Gemma18, Phi15, Nemotron6, DeepSeek trace3), up to48 if Nemotron's six one-factor chronology follow-ups are earned by N4 beating baseline.
- Pipelines: first matched control/candidate pilot across three scenarios, one RPG/Kestrel, one causal evidence task, one semantic-claims task. First pass 16–17 model completions depending on safe reuse of a DeepSeek trace. Expand only routes that beat the direct control and pass all hard constraints.

### Orchestrator plan preserved

This is not a separate benchmark programme. It remains part of the same cumulative engineering evidence base. Keep the task graph's original prompt obligations, explicit source bindings, bounded role/objectives, typed provenance handoffs, deterministic gates, one plan plus one repair, serial model execution, stage-level and final scoring, and pipeline keep/control/archive lifecycle review. Current task-graph code remains a deterministic validator/declarative contract, not a live dynamic planner. The orchestrator may observe/checkpoint generation but must not mutate an active request or hot-swap its model/preset.

### Support-model and pipeline hypothesis

Phi remains the strongest current support-model candidate for bounded chronology, NPC knowledge/player agency and claim-audit tasks. Gemma remains the adjudication/control candidate. Nemotron is a chronology-only conditional challenger; do not assume NPC-knowledge ability or use the all-Nemotron v0.15.1 route unless its knowledge task is separately tested. DeepSeek remains a trace-only candidate and uses only the API reasoning_content field. Ornith remains excluded. Stheno's downstream writing/integration is not yet requalified; score stage outputs and do not count incomplete end-to-end routes as pipeline success.

### Launcher preset promotion

After standalone evidence review, inspect every active single-model generation profile.
### Launcher preset review evidence

The 80-run QualificationIndex was inspected directly. All 80 records are complete/non-truncated but remain UNQUALIFIED, TaskSuccess=NotScored, HumanSemanticReview=Pending and insufficient single-run confidence. This means the present decision is NO_EVIDENCE / KEEP_AS_IS, not a profile change. The exact model defaults and planned follow-up are recorded in [SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md](SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md).

 Existing preset IDs/settings remain immutable because pipeline definitions depend on them. Add new versioned role presets or promote a launcher default only after three independent role/task repetitions, human semantic review and repeatable quality improvement without a critical violation. Otherwise record NO_EVIDENCE and leave defaults unchanged. Qwen runtime smoke/throughput alone cannot justify sampler changes.


### Installed workbench source review

The current standalone runner and shared completion/runtime code have now been inspected directly. The concrete implementation gap review is:
[STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md](STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md)

Important constraints for the integrated patch:
- registry currently hard-codes 14 scenes and four assignments/model; BM-TRACE-001 is staged-only and must enter as a supplemental role assignment;
- the shared completion budget manager can lower applied max_tokens; benchmark campaigns require a strict no-reduction mode while ordinary chat retains current behaviour;
- queue jobs currently lack campaign/lane/cell/gate metadata;
- active queue execution is serial and checkpointed but not lane-aware;
- the shared Kobold tokenizer endpoint can count the exact constructed messages;
- per-scene context needs a safe temporary launch-profile override/reload at stage boundaries, never a permanent in-place change to model profiles;
- existing append-only run writer, active-model identity check, queue attempt history and recovery-safe processor-ceiling transaction should be reused.

This review is source inspection, not a target-side implementation/test result. The next patch must integrate these changes with the Qwen adapter, legacy campaign and pipeline pilots in one release as v0.5 requires.


---

## Implemented benchmark slice v0.6 — thermal pacing and matched pipeline screening

Implementation handoff:
[BENCHMARK_CAMPAIGN_IMPLEMENTATION_HANDOFF_v0.6_2026-12-25.md](BENCHMARK_CAMPAIGN_IMPLEMENTATION_HANDOFF_v0.6_2026-12-25.md)

Feature branch and staging PR:
- Branch: `benchmark-campaign-v0.6`
- PR: https://github.com/ianbencher-hash/localai/pull/3

### Active thermal policy

New standalone jobs now use a workload-aware transition interval (5s light, 12s moderate, 25s heavy, 38s very heavy), based on measured generation duration and weighted prompt/completion token work. Consecutive heavy jobs add bounded time (up to50s total); user-configured wait is an extra minimum. Saved legacy jobs keep their stored interval as an additional minimum. Benchmark pipeline stages use the same policy between completed model generations; ordinary interactive pipeline use is unaffected.

Target laptop CPU/GPU thermal telemetry remains unqualified, so no temperatures or fan RPM are fabricated. The policy is a workload proxy and bounded transition, not target-temperature control. It changes no fans, BIOS, OMEN Gaming Hub, drivers or global power settings.

### Matched pipeline pilot

The pilot pairs three controls/candidates across installed baseline, conservative and exploratory benchmark-only preset sets: Kestrel, causal evidence and semantic claims. It runs 18 pipelines and 51 serial model-stage generations in one full screening pass. Matched inputs and final contracts are exact; Kestrel also shares calculation/facts/final gates. Temporary presets do not alter installed profiles. The DeepSeek causal handoff must be the separate API `reasoning_content` field.

Campaign runner checkpoints each cell, continues after independent failure, holds remaining cells after shared runtime identity failure, links partial archives by campaign cell ID, and requires explicit RESUME after interruption. After review, REPEAT creates a fresh matched replication with a new replication index and preserves prior RunIds in history.

### Strict benchmark context guard

The shared completion engine now supports explicit RequireFullOutputBudget mode. Standalone benchmark jobs and benchmark pipeline stages refuse dispatch if the exact rendered prompt + requested max_tokens + safety margin do not fit. No silent prompt truncation or output-cap reduction occurs in benchmark mode. Ordinary chat retains existing flexible budget behaviour.

### Scope boundary

v0.6 does not claim the Qwen3.6 seven-request semantic pilot, Qwen4 PLE-disk semantic pilot, Qwen 48-job matrices, targeted legacy42–48 batch, or standalone pilot-approved lane/cell fallback are implemented. They remain open work in the authoritative campaign v0.5. Do not conflate the pipeline campaign's independent-cell fallback with the future standalone long-queue fallback.
