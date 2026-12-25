# LocalAI Benchmark Results: Ranked Evidence Assessment v0.1

**Date:** 2026-12-25  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Assessment type:** Orchestrator-side independent qualitative review of available raw model outputs and recorded run metadata.  
**Authority:** This is an interpretation layer. It does not modify raw run records, qualify a model by itself, or supersede deterministic validators or the user's semantic review.

## 1. Executive decision

The available data is now sufficient to make the next benchmark campaign more efficient. It is **not** sufficient to declare global model winners or promote launcher defaults.

The current evidence supports these task-specific conclusions:

1. **Gemma 4 26B A4B is the strongest demonstrated final evidence-adjudication and synthesis model in the reviewed set.** Its direct seeded semantic audit outputs were consistently strong across all three recent screening conditions. Earlier synthesis A/B inspection also favoured the conservative Speculative-B output on evidence hierarchy and nominal-versus-measured arithmetic.
2. **DeepSeek-R1 Distill Llama 8B has a promising narrow supporting role as an untrusted API reasoning trace for Gemma in causal analysis.** Two of three trace-assisted outputs improved important evidence coverage over direct Gemma, particularly the explicit alarm-clear sequence and treatment of missing power evidence. The route is slower and more token-expensive, and the third condition weakened its structure. It needs matched repetitions before promotion.
3. **Phi-4-mini's intermediate evidence-map role is not presently justified.** Its stage-1 mapping repeatedly misaligns the original claim IDs, accepts or relocates claims incorrectly, and provides weak downstream value because Gemma direct already solves the final audit. Gemma's independent final stage recovers most errors, but that does not qualify Phi as a useful helper.
4. **The new Kestrel pilot is unscored, not a model defeat.** All six Kestrel cells failed at strict-fit or output-contract gates; the Gemma controls were not generated. There is no valid Kestrel control/candidate quality comparison.
5. **Nemotron-3-Nano 4B remains a narrow chronology candidate, not a generalist.** The N4 chronology output from the prior standalone batch is promising enough for controlled repeats; its other observed knowledge/planning/audit conditions do not support broader qualification.
6. **Stheno v3.2 has not demonstrated reliable compliance with strict writing/integration/revision contracts.** Do not spend another broad sampler matrix on it without a new, specific task question.
7. **Ornith 1.5 9B remains quarantined** from pipeline/standalone work due looping, truncation and unsupported attribution in prior tests.
8. **Neither Qwen3.6 nor Qwen4 has a semantic quality rank yet.** Qwen3.6/RustingStrata 1.8.9 has passed its target API smoke and lifecycle gates and is ready for a semantic pilot. RustingStrata 1.8.8 still requires a valid visible-output smoke before its semantic pilot.

The best next use of benchmark time is not another large all-model matrix. It is a short set of targeted confirmations: Gemma synthesis ladder, Phi direct bounded-audit qualification, Nemotron chronology repeats, DeepSeek trace repeats, the two Qwen3.6 seven-request pilots, and a repaired single Kestrel matched pilot.

---

## 2. Evidence reviewed and limitations

### 2.1 December 24 standalone 80-run campaign

The committed `QualificationIndex.json` contains 80 records:

| Model | Records | Result state |
|---|---:|---|
| Gemma 4 26B A4B | 20 | Completed; unqualified |
| Phi-4-mini-instruct | 20 | Completed; unqualified |
| Nemotron 3 Nano 4B | 20 | Completed; unqualified |
| Stheno v3.2 | 20 | Completed; unqualified |
| **Total** | **80** | **80 UNQUALIFIED** |

All 80 show `finish_reason=stop` and `WasTruncated=false`. All remain `HumanSemanticReview=Pending`, `TaskSuccess=NotScored`, `QualificationStatus=UNQUALIFIED`, and `Confidence=INSUFFICIENT_SINGLE_RUN`. Resource telemetry is unavailable/timer fallback. Completion is not a semantic pass.

The cross-read performed in the previous assessment covered:
- all 20 Stheno outputs across its four scenes;
- 16 baseline examples across models/scenes;
- warning clusters across all 80 conditions;
- direct qualitative comparisons of all 32 Speculative-A/B outputs (four models × four scenes × two conditions).

This was not a formal numerical human score of all 80 outputs. Keep that distinction.

Warning cluster counts in the campaign were 11 PossibleRepeatedLoop, 8 SchemaFailed and 7 RawFormatNoncompliant. Do not treat these warnings as model-role outcomes without reading the exact run.

### 2.2 December 25 matched pipeline pilot v0.16.0

Campaign state:
- CampaignId: `Matched_MultiModel_Support_Pilot_v0160`
- Manifest SHA-256: `e7ed628167651996d810ce4b65bb85913b3476a75c72e36e8122312fef3b2284`
- 18 campaign cells.
- 51 planned serial model-stage generations.
- Final state: `CompletedWithFailures`.
- 12 cells completed; 6 failed.

All 12 completed cells ended with `finish_reason=stop`. However, all 12 have `OutputValidationStatus=NotConfigured`; the JSON outputs were manually inspected here, not accepted by an automated schema/semantic validator. No official human semantic scores are written into the run records. The scores below are explicitly preliminary Orchestrator review.

P0/P1/P2 are three distinct sampler sets, not three repetitions at one configuration. They change sampler values for participating model roles. Their differences cannot establish a single-parameter causal effect.

### 2.3 Rating method

The qualitative ranking considers:
- correct fact/claim coverage;
- provenance and evidence attribution;
- preservation of uncertainty and unknowns;
- unsupported additions or causal leaps;
- role/output contract fit;
- incremental value against the matched direct control;
- additional model-stage cost.

A valid `finish_reason=stop`, valid JSON or a pipeline status of Completed is a technical prerequisite, not a correctness score. No numerical composite is assigned because the dataset is small and the rubric is not yet fully operationalized.

---

## 3. Ranking: December 25 matched pipeline results

### 3.1 Seeded semantic audit: Gemma direct versus Phi → Gemma

The source scene is `BM-SEMANTIC-001`, hash `58f4f1a9cc04fa798e860c01261913311ee015d8`. Its nine expected outcomes are explicit:
- item 1: exactness and local-panel attribution overstated;
- item 2: remote-panel certainty unsupported;
- item 3: exact sighting time is wrong because the corrected time remains approximate;
- item 4: observed action/equipment is invented;
- item 5: 145.2 L is nominal, not measured delivery;
- item 6: conductivity rise does not confirm contamination;
- item 7: investigator-thought/suspicion/dialogue violates player agency;
- items 8 and 9: acceptable statements.

| Rank | Route/condition | RunId | Assessment |
|---:|---|---|---|
| 1 | Direct Gemma P0 installed baseline | `20261225_143754_059` | Strong. Correctly identifies all seven seeded problems, distinguishes acceptable items 8/9, and supplies grounded corrections. |
| 1 | Direct Gemma P2 exploratory | `20261225_144336_818` | Equally strong overall. Especially clear on no actor being established and no remote-use certainty. P2 is a compound condition, not a temperature-only result. |
| 2 | Direct Gemma P1 conservative | `20261225_144045_980` | Strong, but the item-3 correction offers an erroneous/ambiguous 02:14 alternative alongside roughly 02:22. |
| 2 | Phi → Gemma P0 | `20261225_143848_600` | Final Gemma answer is strong and catches all seeded issues. It is not demonstrably better than direct Gemma P0. |
| 2 | Phi → Gemma P1 | `20261225_144142_139` | Final answer is strong and mostly grounded. It is not demonstrably better than direct Gemma P1. |
| 3 | Phi → Gemma P2 | `20261225_144429_404` | Weaker. Final correction invents an unidentified human actor for the controller selection and repeats the unsupported “locked shed” interpretation. |

**Stage-level finding against Phi:** The Phi evidence-map outputs themselves are unreliable for item identity. For example, the first candidate run does not preserve one-to-one claim ID alignment: it places the local/remote panel issue under item 2, shifts the sighting and action claims, and treats item 9/no-door status inconsistently. The P1/P2 maps also relocate or duplicate issue categories. In P0, Phi marks the remote-panel statement acceptable instead of flagging the assertion that remote use “must” have occurred. The P2 map does improve some labels but still misaligns claims. This is a serious handoff defect for an evidence mapper.

Gemma's second stage independently checks the original facts and corrects most of the helper's errors. That is good fail-safe behaviour by Gemma, but it masks the weakness of Phi rather than proving Phi added value.

**Cost comparison:** Direct Gemma used about 40–44 seconds per output and 732–807 completion tokens. Phi→Gemma took about 53–56 seconds of summed stage wall time and 1,140–1,232 completion tokens across the two stages. The candidate also increases Gemma's prompt from about 905 tokens to approximately 1,350–1,500 tokens. This is a modest but real added cost without a repeatable improvement in the final result.

**Disposition:** Keep direct Gemma as the semantic-audit control. Do not promote Phi→Gemma or expand it to three repeats yet. Phi may still be tested as a *single-model bounded claim auditor* in the planned BM-AUDIT batch, but the prompt and output schema must force stable original claim IDs, claim text, and one-to-one mappings. A helper map must pass an ID-integrity gate before downstream use.

### 3.2 Causal evidence: Gemma direct versus DeepSeek reasoning trace → Gemma

The source scene is `BM-CAUSAL-001`, hash `957238f0587ac191db98f44b10d76ca49581498c`. The critical requirements are to preserve the alarm/restart/clear sequence, keep sensor/temperature/vibration as hypotheses or confounders rather than proven causes, and not convert the absence of a power-interruption record into proof of stability or outage.

| Rank | Route/condition | RunId | Assessment |
|---:|---|---|---|
| 1 | DeepSeek trace → Gemma P0 | `20261225_142834_739` | Best candidate result. Preserves the complete alarm, restart and clearing sequence; keeps four mechanisms plausible-but-untested; records missing calibration, power and vibration data; proposes discriminating tests; does not assert an established cause. |
| 1 | DeepSeek trace → Gemma P1 | `20261225_143212_530` | Also strong. Preserves the same timeline and uncertainty; tests are specific. The power hypothesis is not directly evidenced, but the output explicitly records that the evidence is missing. |
| 2 | Direct Gemma P0 | `20261225_142709_160` | Good, but omits “alarm cleared after pump restart” from the confirmed sequence and omits explicit evidence-for-each coverage for the power hypothesis. It does explicitly list unsupported conclusions. |
| 2 | Direct Gemma P1 | `20261225_143117_385` | Good overall, but says the alarm cleared “immediately” after restart, which is more precise than the source, and uses alarm clearing as evidence for sensor malfunction. |
| 3 | Direct Gemma P2 | `20261225_143441_174` | Contains a contradictory causal link: automatic restart is listed as evidence for a power interruption, while power interruption is also listed as an unsupported conclusion. |
| 3 | DeepSeek trace → Gemma P2 | `20261225_143536_469` | Avoids some false causal inference and explicitly says the restart may be programmed, but its internal structure degrades: hypotheses and evidence arrays become plain strings and no longer label each link as plausible/unsupported. |

**Trace handoff verification:** The first-stage record identifies `ReasoningSource=API message reasoning_content field`, `ReasoningHandoffOnly=true`, and `ReasoningTraceMissing=false`. The actual second-stage request contains the DeepSeek `Reasoning` string and does not contain the DeepSeek ordinary assistant `Output` string. Thus the observed run appears to have passed the intended trace-only field to Gemma.

**Logging defect:** In the same first-stage record, `EffectiveHandoffOutput` equals the ordinary assistant `Output` (5,406 characters), not the `Reasoning` field (2,780 characters) that the second stage actually received. The stage-2 request appears correct; the saved effective-handoff field is inconsistent with the request and with the `ReasoningHandoffOnly` flag. Preserve the run, but repair the provenance recorder so it stores the exact post-filter handoff bytes and their hash. Add a test that asserts `EffectiveHandoffOutput == Reasoning` for this trace-only policy and that ordinary assistant content is excluded.

**Cost comparison:** Direct Gemma used about 43 seconds and 805–817 completion tokens. DeepSeek→Gemma took about 69–94 seconds of summed stage wall time and 1,718–2,489 completion tokens across the two stages. The additional cost is material. It is acceptable only if the final answer is materially better and the gain repeats.

**Disposition:** This route is the only new pipeline candidate worth advancing to a controlled repeat at present. Use P0 as the first candidate condition for three fresh matched control/candidate pairs, because it provides the cleanest result and changes the fewest sampler values relative to the installed baseline. Do not treat P0/P1 as replicates; P1 and P2 remain exploratory conditions. The repeat must score event coverage, unsupported causal links, unknown preservation, discriminating tests, schema and handoff fidelity separately. A second-stage Gemma must always independently verify the trace against the original source.

### 3.3 Kestrel closed-world RPG continuity

All six Kestrel cells failed:
- Gemma controls P0/P1/P2: `20261225_142201_500`, `20261225_142300_420`, `20261225_142424_762`. All refused **before dispatch** because prompt 2204 + output allowance 2100 + reserve 256 exceeds context4096. No Gemma control generation occurred.
- Phi specialist candidates P0/P1/P2: `20261225_142222_919`, `20261225_142315_445`, `20261225_142439_791`. P0 failed the `phi_timeline_specialist` output contract; P1/P2 were refused by strict context fit.

**Ranking:** not rankable. There were zero valid paired final outputs. Do not say Gemma lost or Phi lost.

**Repair:** preserve the original 450–700 word scene contract, stage obligations and token ceilings. The Gemma control arithmetic requires at least 4,560 tokens including its stated reserve, so inspect the exact supported context tiers and memory feasibility; 6,144 is a candidate only if target-side preflight supports it. Phi P1 requires 4,116 total and P2 4,502 by recorded arithmetic. P0's schema/contract failure is separate from fit and needs an exact contract diagnosis. Hold this scenario until both routes pass a single matched P0 viability run; only then consider repeats.

---

## 4. Ranked model-role evidence across previous standalone work

This is deliberately a role ranking, not a universal model leaderboard.

### Tier A — strongest current role candidate

**1. Gemma 4 26B A4B — evidence adjudication, synthesis and final independent review.**

Evidence:
- December 24 Speculative-B performed better than Speculative-A on the synthesis examples, distinguishing calibrated primary data from lower-quality secondary material and preserving nominal-versus-measured arithmetic.
- Recent direct BM-SEMANTIC outputs identified all seeded false claims and preserved the two acceptable statements under all three screening settings.
- In causal analysis it is useful as the final source-checking authority, but the direct causal outputs show omissions and occasional weak evidence links.
- The Phi-assisted semantic route indicates that Gemma can reject a helper's wrong map when it independently revisits the source.

Limitations:
- It is not automatically a chronology or general planning winner.
- The model appears resource-intensive in user observation, but this remains uninstrumented.
- Existing tests are not three repeated outputs at one identical sampler/context condition.

**Decision:** retain as primary adjudicator/synthesizer and regression control. Continue the evidence-synthesis temperature ladder. Avoid promoting any default yet.

### Tier B — narrow specialist candidates worth testing

**2. DeepSeek-R1-Distill-Llama-8B-Uncensored — untrusted reasoning trace for causal hypothesis generation, not final answer.**

Evidence:
- Prior Kestrel runs exhausted their output allowance when asked to produce a final chronology or recovery diagnosis; this remains a poor fit for direct final output.
- The new causal trace P0/P1 routes supplied a useful analysis substrate; Gemma's independent adjudication could preserve more timeline detail and avoid a false causal link.
- P2 demonstrates the risk of schema degradation and less structured trace-derived output.

**Decision:** qualify only the extracted API `reasoning_content` trace role. Never use ordinary final content or a regex-extracted think block. The downstream model must receive original source and independently verify each claim. Fix trace-only handoff telemetry. A model-generated trace is an untrusted aid, not source evidence.

**3. Nemotron 3 Nano 4B — chronology/event extraction candidate only.**

Evidence:
- December 24 BM-CHRON N4 was one of two plausible chronology samples among five conditions; it corrected uncertain estimates and ordering limits and passed the schema where Speculative-A failed.
- Other conditions do not generalize: knowledge outputs crossed evidence boundaries; planning added unsupported filesystem/path assumptions; audit outputs retained classification problems.
- Earlier NPC-knowledge sample was promising but overclaimed clock synchronization and omitted an explicit Ilya limitation; N2 misattributed a time event and N3 had malformed JSON/extraction errors.

**Decision:** run the six-request chronology comparison (baseline versus N4, three fresh repetitions each). If N4 does not repeat and beat baseline, do not run the six one-factor follow-ups. No wider role assignment from this result.

**4. Phi-4-mini-instruct — bounded direct claim audit candidate; weak evidence-map helper.**

Evidence:
- Earlier A/B audit runs showed some citation/claim-label strengths, but both conditions retained classification defects; one omitted source ID/quote.
- Prior chronology and knowledge outputs were unreliable, with missing witness events, identity errors and cross-character evidence contamination.
- The new Phi evidence-map stage does not maintain stable 1–9 claim-ID alignment and marks a major remote-use certainty error acceptable. Gemma's final direct answer is already as strong or stronger.

**Decision:** keep the 15-request bounded BM-AUDIT qualification experiment, but make exact claim-ID fidelity a hard criterion. Do not put Phi between the source and a qualified final adjudicator again until it passes direct mapping validation. Do not assign chronology or NPC knowledge.

### Tier C — presently weak for strict roles

**5. Stheno v3.2 — creative prose candidate, not a reliable strict-contract writer/integrator.**

Across the four December 24 scenes:
- BM-WRITE outputs were 406 and 346 words, both below the 450-word minimum.
- BM-INTEGRATE Speculative-A met the 300-word floor but exposed information to characters who were not established to know it; Speculative-B was below the floor.
- BM-DIALOGUE Speculative-B met the 250-word floor; the paired output did not.
- BM-REVISION outputs both exceeded the 100-word maximum.

**Decision:** do not repeat a broad sampler sweep. Revisit only for a narrowly defined creative role if a new benchmark isolates a genuine value not already supplied by Gemma/Qwen.

**6. Ornith-1.5-9B — quarantined.**

Previous standalone/pipeline attempts showed looping, truncation and unsupported attribution. The current campaign appropriately excludes it.

**Decision:** no new test or active pipeline role without a new, compelling and bounded hypothesis.

---

## 5. Runtime ranking: Qwen3.6 RustingStrata 1.8.8 vs 1.8.9

Same Qwen3.6 model file/hash on RX6600M Vulkan.

| Prompt | 1.8.8 | 1.8.9 |
|---|---|---|
| 512 tokens | prefill 44.3; decode 42.3 tok/s (38.3–46.4) | prefill 44.4; decode 38.6 tok/s (31.5–45.8) |
| 2,048 tokens | prefill 71.0; decode 46.4 tok/s (44.3–48.4) | prefill 71.0; decode 45.6 tok/s (43.4–47.8) |

Records:
- 1.8.8: CLI `20261225_004126_376_b89b261c`, API smoke `20261225_014645_897_2cd7e39c`.
- 1.8.9: API smoke `20261225_064253_897_debbbe0a`, CLI `20261225_064539_363_be43aee3`.

Both CLI tests exit 0, context4096, two repetitions, 4 CPU threads. The ranges overlap and sample count is two. No reliable throughput winner is established. The 1.8.8 48-token API smoke attempts ended with `finish_reason=length` and empty visible content, and are not passes. 1.8.9 passed 3/3 exact visible smoke outputs and unload/owned-process stop.

**Current runtime decision:** 1.8.9 is the only version cleared for Qwen3.6 semantic-pilot entry. 1.8.8 requires a corrected 96-token smoke and lifecycle pass first. Do not rank semantic quality or thermal/resource behaviour from CLI speed.

Qwen4 remains a separate unqualified model + external PLE + runtime path. No semantic rank is assigned.

---

## 6. Recommended next benchmark order

### First priority: finish high-value legacy role questions

The v0.5 targeted plan remains efficient and is supported by this assessment:
- Gemma18: BM-SYNTH temperature ladder plus BM-SEMANTIC cross-validation.
- Phi15: BM-AUDIT temperature ladder plus BM-SEMANTIC cross-validation. Add strict original item-ID echo/mapping checks; do not replace the original task.
- Nemotron6: baseline versus N4 chronology, with up to six one-factor tests only if N4 replicates and beats.
- DeepSeek3: BM-TRACE-001 extracted API reasoning field only.

Do not re-run the December 24 80-job campaign. Do not add Stheno or Ornith.

### Second priority: narrow pipeline confirmation

- Causal: retain direct Gemma as control and advance only DeepSeek trace → Gemma P0 as the candidate for three fresh matched pairs. Keep the same source, final contract, context, output allowance and role settings. Capture true per-stage resource telemetry and handoff bytes/hash.
- Semantic claims: keep direct Gemma. Hold Phi→Gemma; do not expand it unless Phi independently passes claim-ID alignment and adds value in the standalone audit.
- Kestrel: repair strict budget and timeline-specialist contract in a new versioned definition, then run one matched P0 viability pair. If it passes, review before repetitions.

### Third priority: Qwen pilots

- Qwen3.6/RustingStrata1.8.8 and 1.8.9: separate seven-request pilots with the same four scenes and same Qwen3.6 sampler hypotheses, only after each runtime's technical gates.
- Do not start either 48-run matrix until the seven outputs per runtime have been reviewed.
- Qwen4 gets its own PLE and runtime lifecycle, then its separate pilot; do not blend it into the Qwen3.6 runtime comparison.

### Resource/telemetry

User-observed Task Manager differences (Gemma appeared memory-heavy; DeepSeek around 30% RAM; Phi very light) are hypotheses, not measurements. Add modest timestamped per-process sampling at baseline, per-stage peak and after unload. Record working set, private bytes, system available RAM/commit, and validated GPU memory/temperature counters. Do not estimate per-process VRAM or temperature from unrelated signals. Keep one model generation at a time. Quality remains the primary acceptance criterion.

---

## 7. Cross-chat role boundaries

The Orchestrator and Executioner should cross-review each other's work, but must keep responsibilities distinct.

**Orchestrator:**
- Owns benchmark design, hypothesis selection, role boundaries, requirements reconciliation, scoring rubric, interpretation, follow-up priorities and acceptance recommendations.
- Reads raw evidence independently and records a separate assessment.
- Does not claim that code or files were installed merely because the executor says they were created.

**Executioner:**
- Owns implementation, target installation, runtime/process lifecycle, tests, package integrity, logs, exact run records and implementation handover.
- Must not reinterpret a designed queue as completed implementation or silently shrink the task.
- Must challenge Orchestrator recommendations when fresh target evidence contradicts them and provide the exact evidence.

**Shared protocol:**
- Raw run records and immutable manifests are the factual source of truth.
- Each chat maintains its own versioned handover; the Orchestrator assessment supplements, but does not overwrite, execution state.
- Cross-read at material handoff points (design freeze, implementation complete, pilot review, long-queue release), not every minor code change.
- Keep hypotheses, test execution, scoring and promotion as separate decisions.
- No launcher default/preset promotion without three fresh same-condition repetitions and semantic review.

## 8. Sources

- [December 24 standalone qualification index](../Logs/Benchmarks/StandaloneModel/QualificationIndex.json)
- [December 24 manual model review](LOCALAI_BENCHMARK_REVIEW_2026-12-20.txt)
- [Pipeline campaign state v0.16.0](../Launcher/State/PipelineBenchmarkCampaign_v0160.json)
- [Matched causal and semantic run records](../Logs/Benchmarks/Matched_MultiModel_Support_Pilot_v0160/)
- [BM-CAUSAL-001 source scene](../../../LocalAI/Config/Benchmarks/Standalone/Scenes/BM-CAUSAL-001.json)
- [BM-SEMANTIC-001 source scene](../../../LocalAI/Config/Benchmarks/Standalone/Scenes/BM-SEMANTIC-001.json)
- [Qwen capability and speculative preset evidence](QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md)
- [Qwen runtime qualification records](QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt)
- [Integrated campaign design v0.5](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md)
- [Orchestrator executor reset and scope reconciliation](ORCHESTRATOR_EXECUTOR_RESET_AND_SCOPE_RECONCILIATION_2026-12-25_v0.1.md)

**Important:** these ranks are preliminary evidence-based judgments, not official qualification records. They should steer the next exact experiments, not replace them.


## 9. 80-run individual scoring addendum

A separate first-pass review has now scored all 80 December 24 standalone outputs individually, including all 32 speculative-condition outputs. The per-run register, rubric, task means and role dispositions are recorded in [BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md](BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md).

Task-level means:
- Gemma: ADJ 9.32; AUDIT 8.64; SEMANTIC 8.08; SYNTH 7.92.
- Stheno: DIALOGUE 6.68; INTEGRATE 3.58; REVISION 4.04; WRITE 3.04.
- Nemotron: CHRON 7.22; AUDIT 6.90; KNOW 5.40; PLAN 4.70.
- Phi: AUDIT 7.10; SEMANTIC 6.82; KNOW 6.28; CHRON 4.56.

These are provisional human-style screening scores and do not alter the original QualificationIndex fields. Cross-model overall means are not valid universal rankings because the models were assigned different task suites.

**Component-role rule:** A failing pipeline rejects that specific task/model/contract/handoff configuration, not the model combination globally. A model can still qualify for a narrow low-token extraction, classification or checking role if it demonstrates component correctness, source-ID integrity, reliable handoff and positive end-to-end benefit versus direct generation or deterministic alternatives. Score component value separately from pipeline value. Phi→Gemma failing as a semantic evidence-map helper does not rule out Phi for other bounded support tasks; Phi must first pass its direct claim-ID and evidence-integrity gates.
