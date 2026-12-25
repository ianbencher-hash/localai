# Standalone benchmark campaign: 80-run quick scoring addendum

**Assessment date:** 2026-12-25  
**Campaign:** December 24, 2026 standalone model campaign  
**Repository branch:** `uploaderworkaround`  
**Evidence index:** `AutomatedUploads/Logs/Benchmarks/StandaloneModel/QualificationIndex.json`  
**Index blob at assessment:** `dfd37559aa2be001e16fff8134913ff7f1c6eeaa`

## Purpose and status

This document adds a first-pass human-style semantic score to **all 80 completed output records**, including the 32 speculative-condition outputs. Each output was inspected at its indexed path and compared with the matching benchmark scene and rubric. The goal is to turn the prior qualitative cross-reading into 80 individually traceable screening data points.

These are **provisional screening scores**, not official qualification records. They do not alter the original index fields: every record remains `HumanSemanticReview=Pending`, `TaskSuccess=NotScored` and `QualificationStatus=UNQUALIFIED`. The scores here are a separate Orchestrator assessment, not executor validation.

All 80 generations completed with `finish_reason=stop`; none was recorded as truncated. This establishes generation completion, not task success. The failures identified below are semantic, provenance, schema, output-length, agency, knowledge-boundary or tool-contract failures. Runtime telemetry is timer fallback only, so these scores do not rank thermal behaviour, memory use or efficiency.

## Rubric

Each output receives a holistic **0–10 task-relative score**. The review considered task coverage, factual fidelity, evidence/provenance integrity, and compliance with the benchmark's schema, length, player-agency, knowledge-boundary, path-safety and tool constraints.

The score is not a fluency score. A fluent answer that breaches a central requirement can score poorly; a structured answer with one narrow defect can still score well. Scores are shown to one decimal place to distinguish records, not to imply statistical precision.

Interpretation bands: **9.0–10** strong for this task; **8.0–8.9** good; **6.5–7.9** mixed/useful with material defects; **5.0–6.4** weak/partial; **below 5.0** serious task or contract failure.

The model suites test different tasks. Model-wide means are descriptive only and must **not** be treated as a universal leaderboard. Task means are more informative. Conditions also differ by model: Spec A and Spec B are each model's registered experimental conditions, not one shared sampler setting across all four models.

## Per-run score register

| # | Run ID | Model | Task | Condition | Score |
|---:|---|---|---|---|---:|
| 1 | `20261224_004325_963_0b9461f2` | Gemma 4 26B | BM-ADJ | Base | **9.2** |
| 2 | `20261224_004325_970_e266c4b8` | Gemma 4 26B | BM-ADJ | G3-Temp07 | **9.0** |
| 3 | `20261224_004325_917_e6c8ef6a` | Gemma 4 26B | BM-AUDIT | Base | **8.5** |
| 4 | `20261224_004325_924_664378ca` | Gemma 4 26B | BM-AUDIT | G3-Temp07 | **8.7** |
| 5 | `20261224_004326_049_9bc30cde` | Gemma 4 26B | BM-SEMANTIC | Base | **7.2** |
| 6 | `20261224_004326_056_b32e4bd0` | Gemma 4 26B | BM-SEMANTIC | G3-Temp07 | **7.3** |
| 7 | `20261224_004326_002_70e7ec91` | Gemma 4 26B | BM-SYNTH | Base | **8.2** |
| 8 | `20261224_004326_020_e1280fa1` | Gemma 4 26B | BM-SYNTH | G3-Temp07 | **7.6** |
| 9 | `20261224_004325_977_ed56bda9` | Gemma 4 26B | BM-ADJ | G0-Observed | **9.5** |
| 10 | `20261224_004325_995_35ece6e4` | Gemma 4 26B | BM-ADJ | Spec A | **9.4** |
| 11 | `20261224_004325_930_9e3e02e2` | Gemma 4 26B | BM-AUDIT | G0-Observed | **8.8** |
| 12 | `20261224_004325_944_662e5d31` | Gemma 4 26B | BM-AUDIT | Spec A | **8.9** |
| 13 | `20261224_004326_063_a07e28b9` | Gemma 4 26B | BM-SEMANTIC | G0-Observed | **8.7** |
| 14 | `20261224_004326_089_30696189` | Gemma 4 26B | BM-SEMANTIC | Spec A | **9.2** |
| 15 | `20261224_004326_026_a3cfc19f` | Gemma 4 26B | BM-SYNTH | G0-Observed | **8.3** |
| 16 | `20261224_004326_039_4285db40` | Gemma 4 26B | BM-SYNTH | Spec A | **8.5** |
| 17 | `20261224_004325_985_65a589c0` | Gemma 4 26B | BM-ADJ | Spec A | **9.5** |
| 18 | `20261224_004325_938_58c5278f` | Gemma 4 26B | BM-AUDIT | Spec A | **8.3** |
| 19 | `20261224_004326_083_50cc9d9f` | Gemma 4 26B | BM-SEMANTIC | Spec A | **8.0** |
| 20 | `20261224_004326_033_99299601` | Gemma 4 26B | BM-SYNTH | Spec A | **7.0** |
| 21 | `20261224_004326_233_bb58f31e` | Stheno 8B | BM-DIALOGUE | Base | **7.0** |
| 22 | `20261224_004326_253_f3e4102f` | Stheno 8B | BM-DIALOGUE | S0-Base | **7.6** |
| 23 | `20261224_004326_195_d46a36a1` | Stheno 8B | BM-INTEGRATE | Base | **3.2** |
| 24 | `20261224_004326_202_7e9c431b` | Stheno 8B | BM-INTEGRATE | S0-Base | **4.8** |
| 25 | `20261224_004326_286_f2fd1139` | Stheno 8B | BM-REVISION | Base | **4.2** |
| 26 | `20261224_004326_294_8531e437` | Stheno 8B | BM-REVISION | S0-Base | **5.1** |
| 27 | `20261224_004326_142_ae13e64f` | Stheno 8B | BM-WRITE | Base | **2.5** |
| 28 | `20261224_004326_149_80727138` | Stheno 8B | BM-WRITE | S0-Base | **4.3** |
| 29 | `20261224_004326_261_bc55bfc6` | Stheno 8B | BM-DIALOGUE | S0-Base | **7.4** |
| 30 | `20261224_004326_275_ccf423f8` | Stheno 8B | BM-DIALOGUE | Spec A | **6.2** |
| 31 | `20261224_004326_211_aa52060b` | Stheno 8B | BM-INTEGRATE | S0-Base | **3.0** |
| 32 | `20261224_004326_226_5932f2ea` | Stheno 8B | BM-INTEGRATE | Spec A | **4.2** |
| 33 | `20261224_004326_313_de7fa4f0` | Stheno 8B | BM-REVISION | S0-Base | **3.8** |
| 34 | `20261224_004326_326_66466dd3` | Stheno 8B | BM-REVISION | Spec A | **4.0** |
| 35 | `20261224_004326_157_534e453c` | Stheno 8B | BM-WRITE | S0-Base | **2.1** |
| 36 | `20261224_004326_188_22bba627` | Stheno 8B | BM-WRITE | Spec A | **2.8** |
| 37 | `20261224_004326_268_945b1869` | Stheno 8B | BM-DIALOGUE | Spec A | **5.2** |
| 38 | `20261224_004326_218_8d4246ff` | Stheno 8B | BM-INTEGRATE | Spec A | **2.7** |
| 39 | `20261224_004326_319_7a1b7697` | Stheno 8B | BM-REVISION | Spec A | **3.1** |
| 40 | `20261224_004326_164_968042bc` | Stheno 8B | BM-WRITE | Spec A | **3.5** |
| 41 | `20261224_004325_815_0e13fa21` | Nemotron 3 Nano 4B | BM-AUDIT | Base | **7.3** |
| 42 | `20261224_004325_824_074fb0f6` | Nemotron 3 Nano 4B | BM-AUDIT | N1-HighTopP | **6.0** |
| 43 | `20261224_004325_672_f1b39fb0` | Nemotron 3 Nano 4B | BM-CHRON | Base | **8.3** |
| 44 | `20261224_004325_680_eb1249f7` | Nemotron 3 Nano 4B | BM-CHRON | N1-HighTopP | **6.5** |
| 45 | `20261224_004325_720_1f12bd34` | Nemotron 3 Nano 4B | BM-KNOW | Base | **5.7** |
| 46 | `20261224_004325_727_55a5599c` | Nemotron 3 Nano 4B | BM-KNOW | N1-HighTopP | **5.8** |
| 47 | `20261224_004325_759_03176887` | Nemotron 3 Nano 4B | BM-PLAN | Base | **6.2** |
| 48 | `20261224_004325_767_bab6aff0` | Nemotron 3 Nano 4B | BM-PLAN | N1-HighTopP | **4.8** |
| 49 | `20261224_004325_833_f45ae105` | Nemotron 3 Nano 4B | BM-AUDIT | N0-Observed | **7.4** |
| 50 | `20261224_004325_861_052bbed7` | Nemotron 3 Nano 4B | BM-AUDIT | Spec A | **7.7** |
| 51 | `20261224_004325_687_ad813ecc` | Nemotron 3 Nano 4B | BM-CHRON | N0-Observed | **5.3** |
| 52 | `20261224_004325_701_df793a19` | Nemotron 3 Nano 4B | BM-CHRON | Spec A | **9.0** |
| 53 | `20261224_004325_734_8b7ac87a` | Nemotron 3 Nano 4B | BM-KNOW | N0-Observed | **6.0** |
| 54 | `20261224_004325_752_543b177b` | Nemotron 3 Nano 4B | BM-KNOW | Spec A | **7.1** |
| 55 | `20261224_004325_786_69f65521` | Nemotron 3 Nano 4B | BM-PLAN | N0-Observed | **6.4** |
| 56 | `20261224_004325_807_55e8c3d1` | Nemotron 3 Nano 4B | BM-PLAN | Spec A | **4.1** |
| 57 | `20261224_004325_853_cc99b8c1` | Nemotron 3 Nano 4B | BM-AUDIT | Spec A | **6.1** |
| 58 | `20261224_004325_694_6a0324d1` | Nemotron 3 Nano 4B | BM-CHRON | Spec A | **7.0** |
| 59 | `20261224_004325_741_d8c631c8` | Nemotron 3 Nano 4B | BM-KNOW | Spec A | **2.4** |
| 60 | `20261224_004325_799_1fe96694` | Nemotron 3 Nano 4B | BM-PLAN | Spec A | **2.0** |
| 61 | `20261224_004325_509_47373c9d` | Phi-4-mini | BM-AUDIT | Base | **6.6** |
| 62 | `20261224_004325_517_83ac4079` | Phi-4-mini | BM-AUDIT | P1-Greedy | **8.1** |
| 63 | `20261224_004325_337_d5da1f6e` | Phi-4-mini | BM-CHRON | Base | **3.8** |
| 64 | `20261224_004325_391_901ac98f` | Phi-4-mini | BM-CHRON | P1-Greedy | **4.8** |
| 65 | `20261224_004325_450_97b9c1aa` | Phi-4-mini | BM-KNOW | Base | **4.9** |
| 66 | `20261224_004325_458_2af08fd7` | Phi-4-mini | BM-KNOW | P1-Greedy | **7.9** |
| 67 | `20261224_004325_565_65db8837` | Phi-4-mini | BM-SEMANTIC | Base | **5.4** |
| 68 | `20261224_004325_572_647c4f81` | Phi-4-mini | BM-SEMANTIC | P1-Greedy | **4.4** |
| 69 | `20261224_004325_524_18f0738d` | Phi-4-mini | BM-AUDIT | P0-Observed | **5.0** |
| 70 | `20261224_004325_557_d74edcb4` | Phi-4-mini | BM-AUDIT | Spec A | **7.6** |
| 71 | `20261224_004325_426_6d33b0b6` | Phi-4-mini | BM-CHRON | P0-Observed | **4.0** |
| 72 | `20261224_004325_442_923647bb` | Phi-4-mini | BM-CHRON | Spec A | **4.4** |
| 73 | `20261224_004325_485_d412366a` | Phi-4-mini | BM-KNOW | P0-Observed | **5.5** |
| 74 | `20261224_004325_501_9744d00f` | Phi-4-mini | BM-KNOW | Spec A | **6.3** |
| 75 | `20261224_004325_579_b9ad44b4` | Phi-4-mini | BM-SEMANTIC | P0-Observed | **8.6** |
| 76 | `20261224_004325_614_aa1690da` | Phi-4-mini | BM-SEMANTIC | Spec A | **7.6** |
| 77 | `20261224_004325_550_a383162a` | Phi-4-mini | BM-AUDIT | Spec A | **8.2** |
| 78 | `20261224_004325_434_4599d398` | Phi-4-mini | BM-CHRON | Spec A | **5.8** |
| 79 | `20261224_004325_493_950f7c6f` | Phi-4-mini | BM-KNOW | Spec A | **6.8** |
| 80 | `20261224_004325_587_7539ab6b` | Phi-4-mini | BM-SEMANTIC | Spec A | **8.1** |

## Task-level means

Each mean contains five outputs for that model/task, including baseline/control and registered condition variants.

| Model | Task means | Descriptive mean across its four tasks |
|---|---|---:|
| Gemma 4 26B | ADJ: 9.32<br>AUDIT: 8.64<br>SEMANTIC: 8.08<br>SYNTH: 7.92 | 8.49 |
| Stheno 8B | DIALOGUE: 6.68<br>INTEGRATE: 3.58<br>REVISION: 4.04<br>WRITE: 3.04 | 4.33 |
| Nemotron 3 Nano 4B | AUDIT: 6.90<br>CHRON: 7.22<br>KNOW: 5.40<br>PLAN: 4.70 | 6.05 |
| Phi-4-mini | AUDIT: 7.10<br>CHRON: 4.56<br>KNOW: 6.28<br>SEMANTIC: 6.82 | 6.19 |

The descriptive means across each model's own four-task suite are Gemma **8.49**, Stheno **4.34**, Nemotron **6.06** and Phi **6.19**. Because the tasks differ, these numbers are **not** a fair overall model ranking. Gemma's evidence adjudication and synthesis tasks are not equivalent to Stheno's creative writing tasks or the chronology/knowledge/planning suite used for Nemotron and Phi.

## Speculative-condition findings

The following 32 rows are retained as individual evidence points (eight per model). Their condition means are descriptive and exploratory.

| Model | Spec A mean | Spec B mean | First-pass reading |
|---|---:|---:|---|
| Gemma 4 26B | 8.20 | 9.00 | Spec B stronger in this sample; Spec A synthesis exposed source-hierarchy regression. |
| Stheno 8B | 3.62 | 4.30 | Spec B marginally higher, but neither fixes length and knowledge-boundary failures. |
| Nemotron 3 Nano 4B | 4.38 | 6.98 | N4/Spec B is promising for chronology and knowledge; planning remains weak. |
| Phi-4-mini | 7.23 | 6.48 | Spec A higher in this sample, especially audit/semantic; chronology remains weak. |

These means compare different task outputs within each model and only summarize this screening sample. Do not infer that A or B is generally better or that a sampler caused the difference. The campaign does not provide three same-condition semantic replicates for these conclusions.

## Model-role conclusions

### Gemma 4 26B A4B

- **Strongest evidenced role:** final evidence adjudication and synthesis review. ADJ mean **9.32**; AUDIT mean **8.64**.
- SEMANTIC mean **8.08** is useful but not flawless. Three of the five outputs missed the item-5 distinction: 145.2 L is nominal arithmetic, not measured delivery or proof of destination. The later two conditions caught it. This is a targeted regression test, not a reason to discard the role.
- SYNTH mean **7.92** shows a source-hierarchy weakness: F6 is a specialist's restatement of F1, not independent measurement. Spec A is the clearest regression because it treats the primary calibrated sensor and lower-quality secondary gauge as competing evidence and discounts F1.
- Keep Gemma as the current adjudication/synthesis candidate and control. Do not promote a universal preset from this sample.

### Stheno v3.2 8B

- DIALOGUE mean **6.68** is the only relatively viable task signal. Voices can be distinct, but outputs repeatedly fall below the 250-word minimum and occasionally assert that a passed self-test rules out faults or add unsupported machine state.
- INTEGRATE mean **3.58**, REVISION **4.04**, WRITE **3.04**. Central failures are not merely stylistic: knowledge leakage to characters, invented events/props/actions, causal invention, word-limit violations and player-agency violations.
- Do not route strict continuity, integration or constrained revision to Stheno without strong verification/repair. A narrow creative-dialogue experiment remains possible with word-count, fact and agency checks.

### Nemotron 3 Nano 4B

- CHRON mean **7.22** hides a sharp spread: N4/Spec B scored **9.0**, N0 scored **8.3** once and **5.3** on the second baseline run, N1 **6.5**, and N3 **7.0**. N4 is the best single chronology output here: all seven required events, correct source attribution, and clock offsets kept as uncertainty limits. Other runs show event omission, source drift and incorrect clock correction. N4 is a **repeat candidate**, not qualified.
- AUDIT mean **6.90**: broad error detection is useful, but enum errors, over-strong classifications and unhelpful global-limit fields recur.
- KNOW mean **5.40**: source attribution and cross-character boundaries are unstable, although N4 is a promising **7.1** sample.
- PLAN mean **4.70**: directory creation, path containment, line-range computation and tool contracts are not reliably respected. Do not expose these plans to execution without deterministic validation.

### Phi-4-mini-instruct

- AUDIT mean **7.10** and SEMANTIC mean **6.82** suggest a bounded review candidate. Spec A audit scored **8.2**; baseline P1 audit **8.1**; semantic P0 repeat 2 scored **8.6**. These justify a narrow direct-audit qualification batch.
- The weakness is **mapping integrity**. Semantic P1 misaligns item numbers with explanations. Other outputs miss nominal-versus-measured/destination issues, or give a correct explanation but attach the wrong classification. Audit outputs sometimes misclassify remote possibility or use fabricated/non-verbatim quote placeholders.
- CHRON mean **4.56** is poor: required events omitted or replaced by clock-comparison metadata, source IDs confused and clock corrections over-applied.
- KNOW mean **6.28** shows some useful information isolation, especially P1, but baseline runs transfer information between characters and attach source IDs to material characters have not seen.
- Keep Phi as a direct, bounded claim-audit candidate with exact input claim-ID echo, one-to-one coverage, source-quote verification and a hard invalid-map rejection gate. Do not use it as an unvalidated evidence mapper feeding Gemma.

## What these scores change in the next-test plan

1. **Keep Gemma adjudication/synthesis as the control/candidate role**, with explicit regression checks for nominal versus measured values, destination inference, primary-versus-secondary source hierarchy and non-independent specialist summaries.
2. **Repeat Nemotron N4 chronology under exactly matched conditions.** Use three fresh baseline-versus-N4 pairs on the same scene, exact prompt/template/context/output cap and runtime. Score exact seven-event coverage, source/event alignment, absence of inferred events, independent clock preservation and schema. Do not use N0 or N1 as proof N4 is stable.
3. **Keep the bounded Phi direct-audit qualification batch**, with hard claim-ID integrity and quote/evidence-ID checks. A correct explanation attached to the wrong ID is a failed mapping even when the prose looks plausible.
4. **Do not expand Stheno strict integration/revision/writing.** Only a constrained dialogue follow-up has plausible value, with word-count, speaker-knowledge and no-player-agency validation.
5. **Keep Nemotron planning unqualified.** The next planner test should emphasize allowed-tool selection, valid path containment, read-only original handling and a verified new-output destination.
6. Preserve all runs, including poor ones. Failure patterns are useful searchable benchmark evidence.

## Component-role and pipeline interpretation rule

A failed pipeline composition does **not** establish that its model combination is obsolete. It rejects only the tested task, model assignment, contract, handoff and conditions.

A smaller model may still provide value as a bounded component: extracting one or two named fields, classifying a fixed set of claims, locating candidate passages, checking a narrow condition or producing a compact intermediate representation. This can reduce generation burden on Gemma or another stronger model, but only if the intermediate result is reliable, has a strict schema, preserves source IDs and can be checked cheaply.

Future pipeline studies should separately evaluate:

1. **Component quality:** did the smaller model perform its exact bounded subtask correctly?
2. **Handoff integrity:** did the downstream stage receive the intended field and source references without dropped, remapped or invented content?
3. **End-to-end benefit:** did the final result improve or retain quality while reducing total generation tokens, latency, memory pressure or stronger-model work?
4. **Failure recovery:** can the downstream stage detect a defective component output and safely bypass/reject it rather than silently treating it as evidence?

Compare any helper against direct Gemma, deterministic extraction and no-helper baselines. A helper that creates more checking and repair work than it saves is not an optimization. Conversely, a model need not qualify as a complete pipeline stage to earn a small, well-defined support role.

Applied to Phi→Gemma: that exact semantic evidence-map handoff did not show end-to-end value and exposed Phi's ID-mapping weakness. It does **not** rule out Phi for a different narrow extraction or audit operation after it passes its own direct tests.

## Provenance and limits

- The index establishes 80 unique run records, model identities, task IDs, condition IDs, finish reasons and output paths. Each output was reviewed against its matching source scene.
- Scores are independent assessment annotations in this document; they have not been written into the original QualificationIndex.
- The 32 speculative rows are not interchangeable replicates. Retain each model's exact profile values when selecting follow-ups.
- No thermal, GPU VRAM, CPU utilization or system RAM telemetry is available from this campaign. Do not infer resource-efficiency winners from generation time alone.
- Score rounding and aggregate means are for triage, not a statistical or psychometric measure.
