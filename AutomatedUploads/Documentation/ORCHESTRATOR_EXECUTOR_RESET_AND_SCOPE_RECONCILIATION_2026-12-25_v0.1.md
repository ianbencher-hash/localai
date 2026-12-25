# Orchestrator Review and Executor Scope Reset v0.1

**Date:** 2026-12-25  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Reviewed branch head before this document:** `97de5607b9fa532194f519f3bc3040a25ffabd5a`  
**Purpose:** Reconcile the executor's current implementation against the intended work, record verified outcomes, explain the observed scope drift, and provide the controlling next-work order.

This document supplements the v0.5 campaign design. It does not change the project's quality-first philosophy or authorize a long unattended semantic queue by itself. It is the current reconciliation point for the executor continuity handoff. Earlier context captures remain historical evidence; do not treat them as current state without checking later records.

---

## 1. Executive finding

The executor's recent work is real and includes useful code, tests and benchmark records. However, the delivered releases do not collectively implement the programme described by the v0.5 campaign specification:

- v0.5 defines the integrated work: targeted legacy standalone tests, three-scenario pipeline pilot, Qwen3.6/Qwen4 gated semantic pilots, long queues, lane/cell fallback, per-scene context planning, strict output-fit handling, preset review and evidence capture.
- Benchmark Campaign v0.6 implements the **18-cell matched pipeline screening campaign**, its thermal pacing integration and recovery/logging work. It does not install the Qwen semantic pilot or full standalone/Qwen long queues.
- Benchmark Menu v0.7 makes that 18-cell pipeline campaign easier to find in the main menu. Its README explicitly says Qwen3.6 seven-request and 48-generation tests are not included.
- The current executor context capture v0.3 predates the pipeline run records from 14:21–14:46 on 2026-12-25. It therefore is not a complete current handoff.

This is a scope reconciliation failure. It must not be described as full v0.5 implementation, and the missing Qwen and standalone work must not disappear behind the existence of a successful installer or a menu entry.

## 2. Current verified evidence

### 2.1 Qwen3.6 technical status

Exact model:
- `Qwen3.6-35B-A3B-UD-Q2_K_XL`
- Model SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

RustingStrata 1.8.8:
- Executable SHA-256: `7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a`
- CLI benchmark RunId: `20261225_004126_376_b89b261c`
- CLI completed with exit code 0, context 4096, prompt sizes 512/2048, generation 128, two repetitions, four CPU threads.
- Measured output: prompt512 prefill 44.3 tok/s, decode 42.3 tok/s (38.3–46.4); prompt2048 prefill 71.0 tok/s, decode 46.4 tok/s (44.3–48.4).
- The API smoke attempts `20261224_231400_131_0621f11b`, `20261225_003920_888_a61c4b91` and `20261225_014645_897_2cd7e39c` are **not successful smoke passes**. They used `max_tokens=48`; all three attempts in each run ended with `finish_reason=length` and empty visible assistant content, while partial reasoning content was present. These are invalid transport/completion smoke results, not semantic model failures.
- Required before semantic benchmarking: rerun the corrected visible-output API smoke using the same request contract that passed on 1.8.9, including the 96-token allowance, temperature 0, the same marker prompt and the same thinking-off transport-probe policy. Require 3/3 exact visible `QWEN36_RUNTIME_OK`, `finish_reason=stop`, correct `/v1/models` identity, and confirmed unload/owned-process stop.

RustingStrata 1.8.9:
- Executable SHA-256: `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`
- Initial smoke attempt failed in the LocalAI PowerShell wrapper because it accessed optional `reasoning_content` as a required property. This was a wrapper defect; the run did not establish a visible-generation pass.
- Qwen module v0.2.9 added safe optional-property handling for PSCustomObject and IDictionary response shapes. Its Windows CI parser/regression/packaging tests passed (workflow run 51728746455).
- Corrected API smoke RunId: `20261225_064253_897_debbbe0a`. Passed 3/3 exact visible `QWEN36_RUNTIME_OK`, each `finish_reason=stop`, expected API model identity.
- Unload succeeded (`success=true`, `unloaded=true`, `waiting=0`); exact owned PID1224 was revalidated and stopped.
- CLI benchmark RunId: `20261225_064539_363_be43aee3`, exit 0, context4096, prompt512/2048, generation128, two repetitions, four CPU threads. Prompt512 prefill44.4 / decode38.6 tok/s (31.5–45.8); prompt2048 prefill71.0 / decode45.6 (43.4–47.8).

Both CLI benchmarks are technical samples, not semantic qualification, sustained stability, memory/thermal qualification or a quality comparison. Their observed rates are close; the small differences do not establish a meaningful version winner. CPU temperature and dedicated VRAM were not measured. Do not optimize for throughput.

**Gate status:** 1.8.9 is cleared for semantic-pilot entry. 1.8.8 has a successful CLI technical run but still needs a valid visible-output API smoke and unload/stop confirmation before its semantic pilot. The two version tracks must remain independent.

### 2.2 Matched pipeline campaign v0.16.0

Campaign:
- Manifest: `Matched_MultiModel_Support_Pilot_v0160.json`
- State: `AutomatedUploads/Launcher/State/PipelineBenchmarkCampaign_v0160.json`
- Status: `CompletedWithFailures`
- 18 campaign cells, 51 serial model-stage generations in the planned first pass.
- Results: **12 cells Completed, 6 cells Failed**.

The 18 campaign cells are **pipeline jobs**, not 18 standalone single-model jobs, and the 51 figure is the number of model-stage completions. Use these terms consistently.

Completed causal-evidence cells (six):
- Three Gemma direct controls and three DeepSeek extracted-reasoning-trace → Gemma candidate runs, under P0/P1/P2 sampler sets.
- RunIds: controls `20261225_142709_160`, `20261225_143117_385`, `20261225_143441_174`; candidates `20261225_142834_739`, `20261225_143212_530`, `20261225_143536_469`.
- Both pipeline stages completed in the candidate runs. The DeepSeek stage captured the API `reasoning_content` field and Gemma's prompt contains the extracted trace. The ordinary DeepSeek assistant final content is not present as a separate downstream handoff.
- Completion is not a semantic pass. The records do not contain completed human semantic scores. Some candidate final output variation exists, including a less structured P2 candidate. Direct and trace-assisted outputs both need source-by-source review for causal overreach and evidence retention.

Completed semantic-claims cells (six):
- Three direct Gemma controls and three Phi evidence-map → Gemma candidates under P0/P1/P2.
- RunIds: controls `20261225_143754_059`, `20261225_144045_980`, `20261225_144336_818`; candidates `20261225_143848_600`, `20261225_144142_139`, `20261225_144429_404`.
- Both stages completed in the candidate runs. The records do not contain completed human semantic scores.
- Initial qualitative inspection: Phi maps the seeded claims, but does not consistently improve the final Gemma result. Gemma's final outputs in both arms catch several key overstatements. Some candidate corrections still risk overclaiming a human actor or remote use. Do not promote the Phi stage until a blinded item-by-item review demonstrates a repeatable gain.

Failed Kestrel cells (six):
- Gemma direct controls P0/P1/P2 (RunIds `20261225_142201_500`, `20261225_142300_420`, `20261225_142424_762`) were refused before generation by strict fit: prompt 2204 + requested output 2100 + reserve 256 exceeded context4096 (available output1636). No model inference was sent for these controls.
- Phi/Phi specialist candidates P0/P1/P2 (RunIds `20261225_142222_919`, `20261225_142315_445`, `20261225_142439_791`) did not produce a matched usable result: P0 failed the `phi_timeline_specialist` output contract; P1 and P2 were refused by strict fit (prompt2410/request1450 and prompt2746/request1500 respectively).
- This is not evidence that Gemma or Phi failed the Kestrel semantic task. The controls never generated, and the candidates did not meet the request/contract gate.
- Preserve these six failures. Repair only in a new versioned campaign. Use exact rendered prompts/tokenizer and stage-level context planning; choose a higher supported context only if hardware/memory checks permit. Never silently lower the word/output contract or token cap. If no feasible context fits, hold Kestrel rather than force it.

The three sampler sets P0/P1/P2 are three different screening conditions, **not three independent repetitions of one condition**. They cannot be used as a three-repeat qualification claim. Human semantic review must precede any route expansion. REPEAT should only be used after selecting a route/condition that showed actual benefit. RESUME is only for interrupted cells.

### 2.3 Existing standalone evidence and the ambiguous 18-job claim

The repository's `QualificationIndex.json` still contains the 80 December 24 single-model records:
- Gemma 20, Phi 20, Nemotron 20, Stheno 20.
- All 80 ended with `finish_reason=stop` and were not truncated.
- All 80 remain `HumanSemanticReview=Pending`, `TaskSuccess=NotScored`, `QualificationStatus=UNQUALIFIED`, and `Confidence=INSUFFICIENT_SINGLE_RUN`.
- Telemetry remains unavailable/timer fallback. The index does not justify default or preset promotion.

The standalone queue was explicitly cleared by the user. The archive `StandaloneBenchmarkQueue_20261225_132906_516_dfde665c.json` records `OriginalJobCount=80` and the prior queue snapshot. The current repository snapshot's `StandaloneBenchmarkQueue.json` has an empty `Jobs` collection.

The latest available v0.5 design contains a **42-request targeted legacy core batch**, plus up to six conditional Nemotron chronology isolation requests:
- Gemma18: BM-SYNTH temperature-only ladder and BM-SEMANTIC cross-validation.
- Phi15: BM-AUDIT temperature-only ladder and BM-SEMANTIC cross-validation.
- Nemotron6: BM-CHRON official reasoning baseline vs N4 compound candidate; optional6 one-factor only if N4 repeats and wins.
- DeepSeek3: BM-TRACE-001 extracted API `reasoning_content` only.
- Stheno and Ornith excluded from this next role-qualification batch based on current evidence.

The executor has described an 18-single-model initial set. The current GitHub snapshot does **not** contain a clearly identifiable, active 18-job single-model manifest matching that description. It does contain an 18-job matched pipeline campaign. This ambiguity must be reconciled against the actual installed workspace: capture the exact 18 queue entries, paths, hashes, model/scene/preset assignments and status. Do not conflate them with the 18 pipeline cells. Preserve the initial 18 as a distinct lane if they are present and approved; add the v0.5 targeted follow-up as a separate lane, reusing only genuinely identical evidence after full identity matching.

### 2.4 Release scope actually delivered

- Benchmark Campaign v0.6 package: implements the matched 18-cell pipeline screening campaign, adaptive transition pacing, strict token-fit behaviour for controlled pipeline calls, state/checkpoint handling and relevant diagnostics. It does not contain the Qwen3.6 semantic pilot or Qwen long queue.
- Benchmark Menu v0.7 package: adds a discoverable top-level Benchmark Campaign Center for that pipeline pilot. Its README explicitly states that Qwen3.6 seven-request pilot/48-run matrix and Qwen4 PLE qualification are not included.
- The v0.7 menu package also says the old Standalone Workbench is hidden from the main menu but its runner/module/queue/nightly state are preserved. Do not interpret “hidden” as deleted or as proof that the new legacy 18-job batch is implemented.
- Qwen inference module v0.2.9: fixes optional API response property handling and has CI regression coverage. It does not, by itself, provide the complete dual-RustingStrata-version semantic campaign or Qwen4 semantic battery.
- v0.5 remains a design document, not evidence that these absent workstreams are installed or runnable.

---

## 3. Root-cause hypotheses for the executor's scope drift

The executor must verify these against its own conversation history from the first message of chat (6). They are hypotheses from repository evidence, not claims about hidden reasoning:

1. **Versioned authority drift:** v0.2, v0.3, v0.4 and v0.5 documents, plus Qwen handoffs v0.2.3–v0.2.8 and context captures v0.1–v0.3, contain changing scopes and states. Some earlier Qwen notes say 1.8.9 smoke is still pending while later evidence proves it passed. An executor selecting a stale pointer can follow an obsolete task list.
2. **Programme versus release confusion:** the v0.5 specification requires an integrated deliverable, but v0.6 is only the pipeline pilot release and v0.7 is a menu/discoverability release. The presence of a tested installer and visible menu item can be mistaken for completion of the whole programme.
3. **Run-unit ambiguity:** “18 jobs,” “18 standalone benchmarks,” “18 pipeline cells” and “51 stage generations” are different units. Without a single obligation/run manifest, scope can shrink without an obvious red flag.
4. **Retrospective/handover lag:** context capture v0.3 predates the pipeline outputs and failures. If the handover is written before reading the newest run state, it becomes stale on arrival.
5. **Description substituted for completion:** repeated versions of a plan, installer or menu can be described as delivered without proving the target installed files, active queue, exact artifact link, regression output and final user-visible result.
6. **Shared strict-fit and contract gaps:** the Kestrel pipeline pilot hit predictable output-fit and schema/contract blockers. These are implementation design gaps that should have been identified in pilot preflight; they should not silently delete the rest of the programme.
7. **No formal obligation closure gate:** no single table apparently required every original user requirement to end in DONE with proof, BLOCKED with reason, or DEFERRED with explicit user approval.

The executor must crawl its own accessible chat (6) from its earliest available message, build a chronology of requirements, decisions, deferrals, implementation attempts, failures and claims of completion, then compare that chronology with repository files and logs. If the platform no longer exposes the full transcript, state the earliest message actually available; do not claim a full crawl if it was not possible. Do not ask the user to repeat information already present in that chat.

## 4. Controlling next-work order

### Phase 0 — executor retrospective and scope ledger

Before writing a new self-handover:
1. Read the full accessible chat (6) from the beginning.
2. Extract an immutable requirements ledger: original requests, follow-ups, questions, remarks, constraints, acceptance criteria and deliverables.
3. Mark for each requirement: implemented and verified, implemented but not target-verified, designed only, run and scored, run but unscored, failed/blocked, or omitted.
4. Reconcile all claims with the branch, local package manifests, target state, queue files and run logs.
5. Identify why the executor drifted to the 18-item subset and why the other requirements were not included in the release.
6. Only then prepare the updated self-handover. The handover must link to this reset document and identify the current branch head and exact current artifacts.

### Phase 1 — legacy standalone batch and follow-up

- Inspect the current installed workspace, active queue and the executor's claimed 18 standalone test entries.
- Produce a machine-readable manifest with exact model, GGUF identity, scene, role, preset, context, output allowance, request parameters, expected repetitions, status and dependency for each entry.
- Preserve the existing initial 18 as a separate first-wave lane if they exist; do not silently replace them with 42 or relabel the 18 pipeline jobs as standalone runs.
- Add the v0.5 role-targeted follow-up lane: Gemma18, Phi15, Nemotron6 plus conditional6, DeepSeek3 trace-only. Reconcile overlaps with the initial 18 using exact model/runtime/scene/prompt/template/context/output/sampler/role identity. Only exact matches can be reused. No duplicate work simply to preserve a headline count.
- Do not re-run the previous 80-job broad matrix. Reuse those records and manual findings. Keep their unqualified state until semantic review is actually performed.
- Build the lanes and queue manifests now, but do not silently begin a long queue. Keep the initial pilot run order and the long follow-up gated for user/orchestrator review.

### Phase 2 — matched pipeline results already produced

- Do not re-run the 18 v0.16.0 cells just to produce another archive.
- Score the 12 completed causal and semantic cells at stage level and final-output level, across all three P0/P1/P2 screening conditions.
- Compare control/candidate on exactly the same source and final contract; distinguish the role contribution from sampler-set effects.
- For the DeepSeek candidate, confirm the downstream handoff is solely the API `reasoning_content` field. Ordinary assistant `content` and regex-extracted `<think>` text remain excluded.
- Identify whether the DeepSeek trace or Phi map materially improves Gemma's final output. Use source fidelity, required-field coverage, overclaims, omission, schema, uncertainty, provenance and contract adherence. A completed run is not evidence of added value.
- Repair the six Kestrel cells in a new versioned definition/campaign only. Keep the original source, output contract and requested token budget. Use exact stage token-fit planning and safe context overrides. Do not lower required word counts or max output tokens. If no hardware-feasible context fits, hold Kestrel with an explicit reason.
- Once the control/candidate and P0/P1/P2 evidence is reviewed, select at most the most promising route/condition per scenario. Only those routes proceed to three independent fresh matched repetitions. Do not equate P0/P1/P2 with three repeats.

### Phase 3 — Qwen3.6 dual-version semantic pilot

The Qwen3.6 model file remains exactly the same for both runtime versions. The independent variable is RustingStrata version:
- Qwen3.6 + RustingStrata1.8.8 Vulkan, exact executable hash listed above.
- Qwen3.6 + RustingStrata1.8.9 Vulkan, exact executable hash listed above.

Before semantic testing, both must pass the same API smoke contract:
- three exact visible `QWEN36_RUNTIME_OK` completions;
- `finish_reason=stop` for all three;
- correct `/v1/models` identity;
- successful model unload and owner-verified server stop.
Use the corrected 1.8.9 smoke request contract for both versions. The previous 1.8.8 48-token attempts are not passes. 1.8.9 already passed the 96-token smoke; do not unnecessarily rerun it unless the runtime/module/model hash has changed.

Then run **seven semantic pilot requests per runtime version** (14 total):
- one thinking-enabled Qwen3.6 baseline on each unchanged scene: BM-CHRON-001, BM-SYNTH-001, BM-WRITE-001, BM-SEMANTIC-001;
- one Qwen3.6 compound-A probe on BM-SYNTH-001;
- one compound-B probe on BM-WRITE-001;
- one compound-C probe on BM-SEMANTIC-001.

Qwen3.6 baseline:
- temperature1.0, top_p0.95, top_k20, min_p0.0, presence_penalty1.5, repetition_penalty1.0;
- thinking on/default for semantic runs.

Qwen3.6 compound hypotheses, all thinking-enabled:
- A reasoning: temperature0.70, top_p0.95, top_k40, min_p0.02, presence_penalty0.80, repetition_penalty1.05.
- B writing: temperature1.05, top_p0.97, top_k40, min_p0.03, presence_penalty0.20, repetition_penalty1.05.
- C focused precision: temperature0.45, top_p0.90, top_k30, min_p0.00, presence_penalty0.20, repetition_penalty1.02.

Use exact prompt/template token counting and choose a per-scene context that fits unchanged output allowance + reserve and is hardware-feasible. For fair 1.8.8 vs 1.8.9 comparison, use the same context and request values for the same scene across both versions wherever feasible. If one runtime cannot satisfy the same context/output contract, report that condition as not directly matched; do not disguise it as a normal version comparison. Verify each field in the serialized request and record unsupported/unapplied settings. Do not lower max tokens, disable semantic thinking, change prompts or silently shorten the source to force a pass.

Keep separate run IDs, queue lanes, output folders and qualification records by runtime version. A smoke test is not counted as one of the seven semantic requests. The first pilot is a viability screen, not a role qualification.

### Phase 4 — Qwen3.6 long queues, gated

Prepare but do not automatically launch **48 semantic generations per runtime version**:
- four scenes × four conditions (baseline + A/B/C) × three fresh repetitions = 48 for 1.8.8 and 48 for 1.8.9.
- Combined maximum: 96 generations.
- The seven pilot outputs may count as repetition1 only inside their own runtime-version queue and only when model/runtime executable hashes, API model identity, prompt/scene hash, chat template, context, output allowance, thinking state, all applied sampler values and runner version match the corresponding full-queue cell.
- If all seven pilot cells match exactly, 41 additional generations per runtime version complete its 48-cell matrix (82 further generations total). Otherwise queue the missing cells.
- The long queue must remain independently gated per runtime version, preset lane and scene/context cell. A failed 1.8.8 lane must not block a healthy 1.8.9 lane, or vice versa.
- Release only after the user/orchestrator reviews the seven outputs for each version. A quality failure should be HeldForReview, not converted into a technical failure. Deterministic fit, truncation, wrong model identity, missing required request fields or load/unload failure should hold only the affected lane/cell.

### Phase 5 — Qwen4 readiness

The executor must preserve the user's requested ability to install and run the corresponding benchmark process on Qwen4. Implement an independent Qwen4 path, not a KoboldCpp profile:
- Exact Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS GGUF shard identity and independent hash/size/path check.
- Explicit read-only PLE identity/hash and path: `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file`. Never copy, move, rename, modify or rewrite anything under E:\RAG.
- Exact RustingStrata executable/runtime identity, launch args, PLE disk option, process ownership, health, API identity, smoke, unload, stop and recovery.
- Memory/paging safeguards on the 16GB RAM / RX6600M 8GB target. Begin with the conservative supported runtime configuration; do not assume 8K context or a desktop RX6600 report proves feasibility.
- Once its independent technical/API gate passes, make the same four-scene/seven-request semantic pilot available using Qwen4's distinct baseline (temperature1.0, top_p0.95, top_k20, min_p0, presence_penalty0, repetition_penalty1, reasoning_effort high, thinking enabled) and its own compound presets.
- Qwen4 semantic long batch is gated on its own pilot. Do not combine it with the Qwen3.6 runtime-version comparison.

### Phase 6 — resource evidence and end-of-run UX

The user's Task Manager observations are useful leads, not measured benchmarks:
- Gemma appeared to use nearly as many resources as Qwen3.6.
- DeepSeek appeared to use about 30% RAM.
- Phi appeared to use very little.
- LocalAI returned to the main menu when the queue finished.

Implement or verify a modest, low-overhead, timestamped resource sampler for each stage/run:
- exact owned process identity (PID, executable, command line/start time);
- process working set and private bytes;
- system available physical memory and committed/commit limit;
- dedicated and shared GPU memory where a validated Windows API/counter exists;
- CPU/GPU utilization where a validated source exists;
- temperature only where the sensor source is positively mapped.
Capture baseline, periodic samples, peak and post-stage values. Record source and sampling interval. Missing metrics must remain explicitly unavailable; do not infer VRAM from expert-residency logs or infer per-process RAM from total Task Manager percentage.
- Use this to compare Gemma, DeepSeek, Phi and Qwen only under identified matched workload conditions. Do not launch concurrent inference.
- Preserve the adaptive workload-aware transition policy; do not replace it with arbitrary long idle times. Consider thermal cycling as well as peak temperature.

When a campaign finishes, persist a final JSON and human-readable summary before returning to the menu. The visible UI should show total jobs, stage generations, completed/failed/held/interrupted cells, last RunIds, campaign/output/log paths, and the next available action. A main-menu return is acceptable only if the summary remains accessible and the last useful result is not erased. Do not silently terminate the console or discard the review opportunity.

---

## 5. Implementation and completion proof

The executor must build a requirement-to-artifact closure table before declaring the update done. Each original request must end in one of:
- **DONE + VERIFIED:** exact installed/staged path, SHA-256, branch/commit, automated test output and target test evidence.
- **IMPLEMENTED, NOT TARGET-VERIFIED:** exact artifact and static/CI test proof, with the target gate clearly marked outstanding.
- **BLOCKED:** specific technical reason, retained diagnostic and next safe action.
- **DEFERRED:** only with explicit explanation and a user-visible approval boundary. Silent deferral is not acceptable.

Minimum deliverables:
1. Current self-handover with chat (6) retrospective, the earliest history actually reviewed, the requirement ledger and current state.
2. A unified versioned campaign manifest with distinct lanes for the initial legacy 18, targeted legacy follow-up, existing pipeline pilot/fixes, Qwen3.6 1.8.8 pilot, Qwen3.6 1.8.9 pilot, Qwen4 readiness/pilot and gated long queues.
3. Verified BAT installer/menu workflow with numbered choices, automatic paths, backups/rollback, pause-on-error, no raw PowerShell instructions for the user.
4. Required queue/pipeline/Qwen definitions, exact model/runtime/scene/prompt/preset hashes and per-scene context planning.
5. Regression suite for lane isolation, strict output fit, pilot reuse, wrong model identity, request-applied fields, trace-only handoff, Qwen API smoke, unload/stop, resume/recovery and final summary.
6. At least one actual optimization attempt and before/after evidence. Do not optimize for token speed by reducing quality controls.
7. Exact direct links to each produced installer ZIP, hash file, handover, manifest, tests and logs. Verify every link/path exists before claiming it.
8. A final report that distinguishes static inspection, CI, Windows PowerShell tests, installed-target tests, runtime smoke, semantic model runs and human semantic review.

No claim of “implemented” or “finished” is accepted without a corresponding file/artifact and a verifiable path/hash. A design paragraph is not a deliverable. A successful package build is not proof of target installation. A successful inference is not semantic qualification.

Do not modify `main` or merge the whole `AutomatedUploads/` tree. Work on `uploaderworkaround` unless the user explicitly changes that instruction. Preserve existing source archives and failed RunIds append-only. Do not alter KoboldCpp, OMEN Gaming Hub, drivers, global PATH, global Windows power plan, unrelated services, or E:\RAG.

## 6. Relevant authorities and evidence links

- [Orchestrator chat self-handover](ORCHESTRATOR_CHAT_SELF_HANDOVER_2026-12-25_v0.1.md)
- [Ranked benchmark results assessment](BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md)

- [Current v0.5 campaign specification](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md)
- [Current executor context capture v0.3](EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0715_v0.3.md)
- [Qwen executor handoff v0.2.8](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md)
- [Qwen capability and sampler evidence v0.2](QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md)
- [Qwen runtime records](QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Standalone workbench implementation gap review](STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md)
- [Single-model preset review](SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md)
- [Software engineering and UX standard](SOFTWARE_ENGINEERING_AND_UX_STANDARD.md)
- [Pipeline campaign state](../Launcher/State/PipelineBenchmarkCampaign_v0160.json)
- [Pipeline campaign run records](../Logs/Benchmarks/Matched_MultiModel_Support_Pilot_v0160/)
- [December 24 80-run qualification index](../Logs/Benchmarks/StandaloneModel/QualificationIndex.json)

This is a design and handoff document only. It does not alter the installed workspace, run any benchmark, install a runtime or activate a queue.
