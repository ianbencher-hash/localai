# Independent LocalAI Benchmark Review and Design Recommendations v0.1

**Review date:** 2026-12-25  
**Repository:** ianbencher-hash/localai  
**Review branch:** benchmark-review/2026-12-25  
**Review branch base:** uploaderworkaround at 15b88a99ee8c5cce900d355c764481e07b74d148  
**Primary evidence branch:** uploaderworkaround  
**Default/source branch:** main  
**Status:** Independent assessment and design amendment. This document does not qualify models, alter raw results, authorize launcher-default promotion, or replace the v0.5 campaign specification.

---

## 1. Executive decision

The available evidence supports a useful, narrow set of role hypotheses. It does not support a universal model leaderboard, general-purpose model promotion, or broad pipeline expansion.

The strongest current model-role candidate is **Gemma 4 26B A4B for evidence adjudication and synthesis**. Gemma is the best demonstrated final reviewer in the current sample, particularly when it independently checks the original source. Its performance is not flawless: it can omit temporal details, overstate what an absent record proves, or misinterpret nominal arithmetic as measured delivery. Preserve direct Gemma as the regression control for the relevant evidence tasks.

**Phi-4-mini remains worth qualifying for bounded direct claim audit**, provided original claim IDs, source IDs and exact quote alignment become hard acceptance criteria. The new Phi → Gemma semantic evidence-map route did not demonstrate end-to-end improvement. It increased generation and prompt costs, and the helper's item mapping was unreliable. This rejects that exact helper configuration, not Phi's possible value for tracking, extraction, classification or distillation.

**Nemotron 3 Nano 4B is a narrow chronology candidate.** The strongest December 24 output was the N4/Spec-B chronology sample, but the score distribution is wide and the apparent win is a single sample under a compound condition. Repeat the official baseline against N4 on the same chronology scene. Do not transfer that result to NPC knowledge, planning or auditing.

**DeepSeek-R1-Distill-Llama-8B is a candidate for an untrusted API reasoning-trace role**, not for general final-answer generation. Its trace-assisted Gemma route preserved more causal timeline coverage in two of three screening conditions, but it materially increased total generated tokens and downstream prompt size. It has not demonstrated workload savings. The December 25 raw trace-only handoff records also contain a historical provenance-field mismatch, even though the later PipelineRunner source has repaired the assignment.

**Stheno v3.2 is not qualified for strict contract-driven writing, integration or revision.** Its completion status and prose fluency have not translated into reliable word-count, knowledge-boundary and player-agency compliance. Keep it available for ad-hoc creative use, but do not make it a mandatory automatic pipeline stage.

**Ornith-1.5-9B remains quarantined** from the planned benchmark work because of looping, truncation and unsupported attribution. No present evidence justifies bringing it back as an independent reviewer.

**Qwen3.6/RustingStrata 1.8.9 is technically eligible for semantic-pilot entry only.** It has not earned any semantic role. RustingStrata 1.8.8 needs a corrected visible-output API smoke and lifecycle confirmation first. Qwen4 remains a separate, technically unqualified model + PLE + runtime track in the uploaded evidence.

The most important design decision is to add an explicit **component-economy evaluation** to the qualification system. A small model should be able to earn a role by reliably taking over one recurring, bounded responsibility and reducing the work the downstream model must generate. That value must be measured separately from the helper's own correctness and separately from final pipeline quality. A model need not qualify as a full pipeline stage to be useful as a small, trusted subcomponent.

### Recommended immediate programme

1. Implement the integrated v0.5 campaign as the controlling execution specification, including lane/cell isolation, strict output budgets, per-scene context planning, Qwen adapters, the targeted legacy batch, and the three matched support-model scenarios.
2. Preserve the 18-cell December 25 pilot as screening evidence only. Repeat only the causal trace route if the user still wants that hypothesis pursued after reviewing its substantial cost. Do not expand the Phi semantic map route.
3. Keep direct Gemma as the primary semantic and causal control. Add a genuinely direct single-Gemma Kestrel control if the next RPG experiment is intended to establish whether specialist decomposition beats one strong model.
4. Add a small, separately gated **component-economy pilot** using BM-TRACK-001 and BM-DISTILL-001. These are already staged and address the user's requested narrow tracking and distillation roles. Do not turn this into another broad model matrix.
5. Do not promote generation presets from the existing 80 outputs or the 18-cell screening matrix. Preserve current profile IDs and values.

---

## 2. Review scope, evidence hierarchy and limitations

### 2.1 Repository snapshot

The review branch was created from the exact uploaderworkaround head inspected at the start of this review: 15b88a99ee8c5cce900d355c764481e07b74d148.

The repository contains ten branches. uploaderworkaround is an upload-intake branch, not a maintained source branch. Its own UPLOAD_INTAKE_README.md says its contents are raw, unreviewed evidence and source snapshots, not proof of the current installed state. It explicitly says not to merge the whole upload branch into main.

The review therefore preserves these distinctions:

- main: default/source branch.
- uploaderworkaround: raw upload intake and staging evidence.
- benchmark-campaign-v0.6: the earlier matched pipeline screening implementation branch.
- execution-campaign-v0.5-integrated: the integrated design/implementation work branch.
- benchmark-review/2026-12-25: isolated reviewer documentation based on the exact uploaderworkaround snapshot.

No source files, model profiles, benchmark definitions, raw records or installed target state were changed as part of the review.

### 2.2 What was independently inspected

The review read the ranked assessment, the 80-run quick-score addendum, the v0.5 campaign specification, orchestration reconciliation, executor scope reset, workbench implementation-gap review, task-graph foundation, current workbench documentation, Qwen capability/runtime documents, and relevant pipeline configurations.

For the December 24 standalone set, the 80-run scoring addendum already contains a per-run register and states that all 80 outputs were reviewed against their source scenes. This review independently checked the score register and inspected representative raw outputs across Gemma, Phi, Nemotron and Stheno task families. It did **not** independently re-read every one of the 80 raw text outputs. Do not describe this document as a new full 80-output re-score.

For the December 25 matched pilot, the review inspected the campaign state and raw stage records for the causal and semantic matched cells, together with representative Kestrel and earlier pipeline records. The ranked assessment's cell-level review was used for the remaining Kestrel screening details. The 18-cell dataset has not been independently re-scored in full here.

Raw run records and immutable scene/configuration hashes remain the factual source of truth. The orchestrator assessments are interpretations. Deterministic validation and user semantic review remain higher authority than an LLM's self-reported PASS.

### 2.3 Confidence labels used here

- **Confirmed:** directly established by a raw record, exact configuration, or inspected source code.
- **Strong screening signal:** repeated or cross-checked qualitative evidence, but not yet a formal role qualification.
- **Candidate hypothesis:** one or a few attractive outputs that justify a narrow controlled repeat.
- **Not rankable:** no valid matched generation pair, no usable output, or an invalid experimental condition.
- **Implementation gap:** code/configuration inspection shows a missing requirement or a likely defect; it is not necessarily proof of a target-side failure.
- **Historical defect, source repair observed:** raw records show a problem, but later source contains a plausible correction. A regression test or target run may still be missing.

No composite numerical model score is assigned. The tasks, contracts, contexts and role conditions differ too much for a fair single-number ranking.

---

## 3. Findings from the December 24 standalone campaign

### 3.1 Campaign facts and experimental design

The QualificationIndex contains 80 records: 20 each for Gemma 4 26B A4B, Stheno v3.2, Nemotron 3 Nano 4B and Phi-4-mini. Each model was assigned its own four-scene task suite and five conditions:

- BASELINE
- CANDIDATE
- CONTROLLED-CTX3072
- SPECULATIVE-A
- SPECULATIVE-B

All 80 records have finish_reason=stop and WasTruncated=false. They remain HumanSemanticReview=Pending, TaskSuccess=NotScored, QualificationStatus=UNQUALIFIED and Confidence=INSUFFICIENT_SINGLE_RUN. Telemetry is timer fallback; no reliable CPU/GPU temperature, utilization, VRAM or system-RAM comparison is available from this campaign.

The queue contains 80 completed slots, not necessarily 80 fresh generations: one inference was recovered from an already-saved output. Operational completion is not a semantic pass.

### 3.2 December 24 preset confounds

The A/B conditions are not clean sampler-only experiments across the entire campaign:

- BASELINE used the native launch profile and inherited context.
- CANDIDATE used each model's prior candidate, or intentionally repeated baseline where no distinct candidate existed.
- CONTROLLED-CTX3072 used the baseline sampler at context 3072.
- SPECULATIVE-A paired its model-specific experimental sampler with context 6144.
- SPECULATIVE-B paired its model-specific experimental sampler with context 3072.

Therefore, A versus baseline changes both sampler and context. A versus B also changes both. The controlled-CTX3072 condition is the cleaner comparator for B, if the exact run payload confirms all other launch/request fields matched. Stheno's CANDIDATE is a baseline repeat, not another sampler setting.

Exact observed experimental settings:

| Model | Speculative A | Speculative B |
|---|---|---|
| Phi-4-mini | temp 1.2, top_p 0.98, top_k 40, rep 1.0, presence 1.0 | temp 0.2, top_p 0.9, top_k 20, rep 1.0, presence 0.5 |
| Nemotron 3 Nano | temp 1.15, top_p 1.0, top_k 40, rep 1.0, presence 0.5 | temp 0.3, top_p 0.9, top_k 40, rep 1.05, presence 0.5 |
| Gemma 4 26B | temp 1.2, top_p 0.98, top_k 80 | temp 0.5, top_p 0.9, top_k 40 |
| Stheno v3.2 | temp 1.35, top_k 60, min_p 0.05, rep 1.05 | temp 0.65, top_k 40, min_p 0.1, rep 1.15 |

These are observed test settings, not optimal settings. Do not describe an A/B difference as a temperature effect or a general sampler winner.

### 3.3 Role dispositions

| Model | Current best role hypothesis | Disposition |
|---|---|---|
| Gemma 4 26B A4B | Evidence adjudication, synthesis, independent final review | Primary candidate; retain as control |
| Phi-4-mini | Bounded direct claim audit; possibly narrow tracking/extraction after separate tests | Qualify audit only; reject current semantic-map helper route |
| Nemotron 3 Nano 4B | Closed-world chronology/event extraction | Repeat N4 against official baseline; no broader promotion |
| DeepSeek R1 Distill 8B | Untrusted API reasoning trace for a downstream adjudicator | Narrow trace-only candidate; no general final-answer qualification |
| Stheno v3.2 | Ad-hoc creative prose/style | Not qualified for strict automatic writing/integration/revision |
| Ornith 1.5 9B | None currently justified | Quarantined from next campaign |

#### Gemma 4 26B A4B

**Strong screening signal:** strongest demonstrated evidence adjudicator and synthesis model in the reviewed set.

Evidence:
- ADJ mean 9.32 and AUDIT mean 8.64 in the provisional 80-run score register.
- Later BM-SEMANTIC screening outputs identified the seven seeded problems and preserved acceptable items 8 and 9 under all three direct Gemma sampler conditions.
- Speculative-B synthesis better preserved the primary calibrated F1 versus lower-quality uncalibrated F2 hierarchy than Speculative-A.
- In the Phi-assisted semantic pipeline, Gemma's independent pass against the original source recovered many of the helper's mistakes. This demonstrates downstream resilience, not helper value.

Known defects:
- Earlier semantic outputs sometimes treated nominal 145.2 L arithmetic as measured delivery or destination evidence.
- Some outputs overstate the meaning of a quiet shed-door sensor, implying remote use rather than preserving it as one possible route.
- In causal screening, direct Gemma occasionally omitted a specific alarm/restart/clear timeline detail or made a weak evidence link.

Decision:
- Retain direct Gemma as the primary adjudication/synthesis control.
- Run the planned Gemma synthesis temperature ladder and BM-SEMANTIC cross-validation.
- Add regression assertions for nominal versus measured, source quality, no synchronization inference, no unsupported panel/actor attribution and no causation from temporal sequence.
- Do not promote a universal preset. Gemma's own role-specific baseline must remain the comparator.

#### Phi-4-mini-instruct

**Strong screening signal:** bounded direct claim audit is worth the planned 15-request qualification.

Evidence:
- AUDIT mean 7.10 and SEMANTIC mean 6.82 in the provisional 80-run scoring register.
- Some direct audit outputs identify useful claim errors and provide compact responses.
- In the December 25 semantic helper route, Phi consistently returned a compact intermediate map.

Critical defect:
- The helper did not reliably maintain exact one-to-one alignment with original claim IDs.
- In P0 it marked the remote-panel certainty error acceptable.
- Other maps shifted, duplicated or relocated issue categories.
- Gemma recovered many problems by returning to the source, but the final result did not improve against direct Gemma and the extra stage raised token/prompt costs.

Decision:
- Keep the planned direct Phi BM-AUDIT temperature ladder (0.0/0.2/0.4) and semantic cross-validation.
- Hard gate: exactly one record for every original item ID; no missing, duplicate, shifted or invented IDs; source quote and evidence ID must match the same source item.
- A correct explanation attached to the wrong ID is a failed audit.
- Do not route Phi's current BM-SEMANTIC evidence map into Gemma again unless Phi first passes standalone ID-integrity checks and proves incremental value.
- Do not generalize the failure to tracking or context distillation. BM-TRACK-001 is a separate, appropriately narrow test.

#### Nemotron 3 Nano 4B

**Candidate hypothesis:** chronology-only.

Evidence:
- CHRON mean 7.22 conceals a wide spread.
- N4 / Speculative-B was the strongest single chronology result (provisional score 9.0), with all seven required events, source attribution and clock offsets kept as uncertainty limits.
- Other outputs show omissions, source drift, backward clock correction and schema failures.
- Other task means were weaker: AUDIT 6.90, KNOW 5.40, PLAN 4.70.
- Knowledge outputs crossed character evidence boundaries. Planning outputs introduced unsupported filesystem/path assumptions and tool-contract issues.

Decision:
- Repeat official reasoning baseline N1 (1.0/1.0) against N4 on BM-CHRON-001, three matched fresh pairs.
- Do not treat N0 observational runs as the official baseline.
- Only run the six one-factor follow-ups if N4 repeats and beats N1. Otherwise hold them.
- N4 chronology evidence does not qualify Nemotron for knowledge, audit, planning, general research or an all-purpose preset.

#### DeepSeek R1 Distill Llama 8B

**Candidate hypothesis:** separate API reasoning_content field as an untrusted analysis substrate for Gemma.

Evidence:
- Prior direct Kestrel analysis output ceilings were often exhausted by final-answer requests.
- The December 25 causal trace P0 and P1 assisted Gemma with more complete timeline coverage and explicit missing evidence.
- P2 had weaker structure and array/schema degradation.

Decision:
- Only qualify the API message.reasoning_content field.
- Ordinary assistant content is diagnostic-only; do not hand it to the next stage or score it as the trace.
- The next model must receive the unchanged original source and independently adjudicate every trace claim.
- Keep BM-TRACE-001's three repetitions.
- Do not change DeepSeek sampler defaults based on a trace-only task.

#### Stheno v3.2

Evidence:
- Both BM-WRITE conditions missed the 450-word minimum (406 and 346 words).
- Both BM-REVISION conditions exceeded the 100-word maximum.
- Integration leaked information not established as known by the characters.
- Only one dialogue condition met the 250-word floor.

Decision:
- Do not schedule another broad strict writing/integration/revision sampler matrix.
- Do not make Stheno mandatory in a pipeline's final integration stage.
- Keep it available for ad-hoc creative style use, subject to human review. If a specific creative role later becomes valuable, test that role with its own contract.

#### Ornith-1.5-9B

Prior attempts looped, truncated and introduced unsupported attribution. Do not use it in the next campaign without a new, bounded hypothesis and independent qualification.

---

## 4. December 25 matched pipeline pilot

Campaign: Matched_MultiModel_Support_Pilot_v0160  
Manifest hash: e7ed628167651996d810ce4b65bb85913b3476a75c72e36e8122312fef3b2284  
18 cells; 51 planned serial stage generations.  
Result: 12 completed, 6 failed. Completed records have finish_reason=stop, but OutputValidationStatus=NotConfigured. Human review exists in the ranked assessment; there are no official machine-accepted semantic scores in the raw records.

P0, P1 and P2 are three distinct sampler sets, not three repeated samples. The serialized requests show consistent per-profile overlays between paired direct/candidate routes:

| Profile | P0 installed | P1 conservative | P2 exploratory |
|---|---|---|---|
| Gemma 4 26B | 1.0 / 0.95 / 64 | 0.7 / 0.95 / 64 | 1.2 / 0.98 / 80 |
| Phi-4-mini | 0.0 | 0.2 / 0.95 / 20 | 0.4 / 0.95 / 20 |
| DeepSeek 8B | 0.6 / 0.95 | 0.4 / 0.95 | 0.8 / 0.95 |

These are temperature / top_p / top_k where present. Values were present in serialized requests. The response did not echo field-by-field applied sampler settings, so actual runtime application is not independently confirmed in these records. P1/P2 vary multiple fields and remain compound comparisons.

### 4.1 Kestrel RPG continuity

All six cells failed at preflight or contract gates:
- The three Gemma control attempts did not dispatch because prompt + output allowance + reserve exceeded the 4096 context.
- Phi candidate P0 failed a strict output contract; P1/P2 were held by context fit.
- There were zero valid paired final outputs.

Disposition: **Not rankable.** Neither Gemma nor Phi lost a quality comparison. The next campaign must not convert these pre-dispatch refusals into model failures.

Important architecture point:
- The existing “Gemma control” is itself a five-stage pipeline: DeepSeek trace → Gemma adjudication → Stheno draft → Phi audit → Stheno integration.
- The specialist candidate has a different specialist topology and assignments.
- This is a full-route comparison, not Phi versus Gemma in isolation.
- Earlier Kestrel runs show the Stheno final contract is a major independent failure point. Score each stage and the final result separately.

Design recommendation:
- Preserve the current v0.5 matched route comparison.
- Add a genuinely direct single-Gemma Kestrel control if the intended claim is that a specialist pipeline beats a single strongest model.
- Keep Stheno out of short support-model micro-pipelines until separately qualified for strict output.

### 4.2 Causal evidence: DeepSeek trace → Gemma

This is the one new pipeline candidate worth keeping as a narrow controlled repeat, but it has not demonstrated efficiency.

Measured from raw stage records:

| Condition | Direct Gemma completion tokens | DeepSeek + Gemma completion tokens | Gemma prompt tokens, direct → assisted |
|---|---:|---:|---:|
| P0 | 817 | 2,489 | 741 → 1,429 |
| P1 | 805 | 2,056 | 741 → 1,245 |
| P2 | 807 | 1,718 | 741 → 1,352 |

P0 assisted completion = DeepSeek 1,802 + Gemma 687. P1 = 1,406 + 650. P2 = 1,176 + 542.

Interpretation:
- P0/P1 trace-assisted finals show useful improvements in event coverage and missing-evidence handling.
- P2 loses structure and has weaker final reasoning.
- The helper costs far more completion tokens than it saves on Gemma. Gemma's own answer is shorter, but total generated completion and downstream prompt cost are substantially higher.
- This may still be worth its quality improvement, but it is not a token-efficiency win.
- It has not earned default use. It merits three fresh matched P0 pairs only if the user accepts the quality/cost trade-off after reviewing the actual outputs.

Trace provenance:
- In the December 25 raw records, the second-stage request appears to use the separate API reasoning_content field and excludes DeepSeek ordinary assistant content.
- However, the recorded EffectiveHandoffOutput field incorrectly equalled ordinary assistant Output, not the trace used in the downstream request. This makes the historic saved field misleading.
- Later PipelineRunner source (commit 3cd0d3adf8edfad2690c76c11cc130ccaab4b713, 2026-12-25 15:16 UTC) records reasoning-only handoff output from ReasoningText and a SHA-256. This is a plausible source-level repair.
- Existing diagnostics check that a pipeline definition requires the API reasoning_content source; they do not yet prove with deliberately different test strings that the exact trace bytes, source label and hash match what the next stage receives.

Required regression:
- Fake API response has intentionally different assistant content and reasoning_content.
- Assert EffectiveHandoffOutput equals the exact reasoning_content bytes.
- Assert source is the API reasoning_content field and stored hash matches those bytes.
- Assert assistant content is excluded from all downstream prompt/template variables.
- Assert missing reasoning_content fails closed; no fallback to content or regex-extracted think block for this campaign role.

### 4.3 Seeded semantic claims: Phi map → Gemma

This route did not demonstrate end-to-end benefit.

Measured from raw stage records:

| Condition | Direct Gemma completion tokens | Phi + Gemma completion tokens | Gemma prompt tokens, direct → assisted |
|---|---:|---:|---:|
| P0 | 771 | 1,232 | 905 → 1,491 |
| P1 | 807 | 1,172 | 905 → 1,490 |
| P2 | 732 | 1,140 | 905 → 1,354 |

Interpretation:
- Phi adds 377–467 completion tokens.
- Gemma completion is not consistently reduced: P0 771→765, P1 807→706, P2 732→763.
- Gemma prompt grows by 449–586 tokens because the helper output is added to the original task.
- Final P0/P1 does not beat direct Gemma; P2 is weaker and makes new unsupported actor/lock claims.
- The helper's identifier alignment defect is a hard reason to reject this specific map handoff.

Disposition:
- Hold Phi→Gemma semantic map. Do not expand it or run more repeats.
- Keep Phi direct claim audit as a standalone candidate, with exact ID integrity gates.
- A future Phi tracking/distillation task is a separate hypothesis and remains open.

---

## 5. Earlier pipeline history: stage quality and failure attribution

The December 18–20 Kestrel experiments explain why “pipeline completed” must never be treated as “pipeline succeeded”.

Examples:
- Dec 18 reasoning→literary route RunId 20261218_054720_372 reported Completed even though Ornith's independent review ended with finish_reason=length and Stheno produced a short output. The older runner passed incomplete output downstream. This is a historical execution/acceptance failure.
- Dec 19 Gemma adjudicator/literary integration RunId 20261219_073427_572 reported Completed with only 262 words in the final output, while the later validated Kestrel definition has a 450–700 word final contract. It predates that deterministic gate and is not evidence of final contract success.
- Dec 19–20 specialist routes often completed chronology and NPC-knowledge stages, then failed at the Phi scene audit because its small output allowance was exhausted, or failed at Stheno's draft/final contract. These are not automatic failures of Nemotron's chronology or Phi's knowledge extraction component.
- RunId 20261219_152810_507: Nemotron specialist stages and Gemma adjudication completed; Stheno draft was 391 words; Phi audit identified the shortfall; Stheno final output was 404 words and deterministic validation correctly rejected it. This is an end-to-end route failure, but it also isolates Stheno's output contract.
- RunId 20261220_080312_634: DeepSeek and Gemma completed, Stheno draft was present, then Phi auditor was truncated by context budgeting. No final pipeline output was produced. Do not score the earlier stages as failed because the last stage ran out of context.

General disposition rule:
- Every run gets an execution state, a per-stage technical/contract state, a component semantic score, a handoff integrity score and a final pipeline state.
- If stage 5 fails, stages 1–4 retain their independent scores.
- A final pipeline failure rejects the exact topology/configuration, not every model in it.

---

## 6. Component economy: mandatory new qualification dimension

A support component can earn a role without being qualified as a standalone general-purpose assistant or full pipeline stage.

The new primary question is:

**Does the component reliably reduce the downstream model's generation workload while preserving the correctness and provenance needed for the final result?**

Measure these independently:

1. **Component correctness:** exact bounded task result, including complete obligation coverage.
2. **Source/ID integrity:** every fact has correct source ID; no shifted mappings, invented citations, dropped qualifiers or source contamination.
3. **Uncertainty preservation:** unknown remains unknown; plans, assignment, inference and observation remain distinct.
4. **Handoff integrity:** exact field values and source references survive serialization and downstream consumption.
5. **Compression value:** tokens in versus useful information out; source material omitted only when irrelevant to the downstream task.
6. **Downstream work displaced:** reduction in downstream prompt tokens and completion tokens, fewer decisions/reasoning obligations, fewer checks/repairs, and no redundant re-derivation.
7. **End-to-end quality:** same final user task, same contract, direct strongest qualified model versus helper-assisted route.
8. **Failure recovery:** downstream can reject, bypass or flag an invalid packet rather than treating it as evidence.
9. **Resource/switch cost:** memory, runtime switching, latency and temperature are recorded, but they do not override quality.

A helper that generates 150 tokens and saves 300 downstream tokens may be useful only if it keeps the same correctness. A helper that adds 400 tokens while the main model still has to redo the work has negative component value. A helper that adds some tokens but materially improves an otherwise unsafe final result may still be worth using; that is a quality trade-off, not token efficiency.

### 6.1 Staged scene BM-TRACK-001

This is a particularly suitable test for the user's small recurring tracking example.

It asks the model to follow only AX-17 / AX17-440 through operational records, distinguish movement instructions from movement evidence, reject AX-71 decoys, preserve the last verified seal state and keep the current location unknown after the last confirmed Dock 3 observation at 08:34.

Its deterministic acceptance conditions and exact source IDs are unusually clear. This makes it a good candidate for a bounded Phi tracking role and a possible Nemotron challenger. It is not a general intelligence test. It tests a small state-tracking contract.

Required conditions:
- Exact target identity throughout.
- Last confirmed record exactly E06.
- Seal S-72 intact at 08:34 only; do not imply it remains intact afterward.
- No movement based on pick-list, unsigned assignment, unreadable camera or manifest without loading scan.
- AX-71 records never attributed to AX-17.
- No invented driver action, route or departure.
- Current location after 08:34 remains unknown.

Recommended sequence:
- One pilot each for Phi and Nemotron under their recorded role-appropriate baseline conditions.
- If both pass deterministic ID/source gates, choose the stronger and run three fresh same-condition repetitions.
- Compare with a deterministic exact-ID state extractor if one can be built economically. Do not use a language model for a task a small deterministic parser handles just as well.
- Only then test whether that structured record can replace a larger-model tracking pass in a downstream task.

### 6.2 Staged scene BM-DISTILL-001

This scene tests compression of Ticket 417 into a carry-forward packet limited to 160 words while retaining:
- all seven hard constraints C01–C07;
- F05 and F06 together (one success followed by two timeouts);
- device-local clock offset unknown;
- no confirmed root cause or resolution;
- no reboot, reset or ER-5 switchover;
- source IDs for retained facts.

This is a direct, measurable test of provenance-preserving distillation. It is much closer to the user's desired helper role than asking a small model for a broad summary.

However, BM-DISTILL-001 currently scores only the distilled packet. It does **not** yet prove downstream token savings. Add a paired downstream continuation task with the same final deliverable in both arms:

- Direct arm: Gemma receives the entire source packet and final task.
- Assisted arm: the small distiller receives the same packet, and Gemma receives only the compact handoff plus the identical final task.
- Both final answers are scored against the same obligations and source truth.
- Record source tokens, helper prompt/completion, Gemma prompt/completion, repairs, omitted facts and total end-to-end token cost.

Do not count the distilled packet as a success simply because it fits the word limit. The downstream result must remain fully correct.

### 6.3 BM-ROUTE-001

This scene is explicitly a synthetic controller fixture. Its fake capability registry includes fictional qualified specialist roles with 3/3 prior records. It tests the routing policy and context-fit arithmetic, not actual LocalAI model capability.

Use it for deterministic routing/controller regression tests, not for ranking real models. The controller must not infer a role qualification from model size or context window.

### 6.4 How to compare components fairly

For any small helper, compare at least:
- strongest qualified direct route;
- helper-assisted route;
- deterministic extraction/rules if applicable.

Keep original source, final task, final output allowance and acceptance rubric fixed. The helper's output is an untrusted intermediate until its exact role is qualified. A later model should not silently promote helper assertions into facts.

---

## 7. Pipeline and controller architecture recommendations

### 7.1 One evidence base, separate role and pipeline records

The task-graph foundation correctly says all testing belongs to one cumulative engineering benchmark. The controller should maintain two linked but distinct qualification catalogues:

**Model/component role catalogue**
- model + exact file hash + runtime + runtime hash;
- role/purpose and task envelope;
- scene/source/rubric versions;
- context and output budgets;
- exact prompt/preset/payload identity;
- repeated results, semantic scores and hard-gate failures;
- source/ID and handoff integrity;
- component token economy;
- hardware/thermal evidence and measurement source;
- qualified scope, exclusions, confidence and expiry/retest triggers.

**Pipeline/topology catalogue**
- ordered stages and exact model-role assignments;
- source and typed handoff contracts;
- stage dependencies and failure/bypass rules;
- matched direct control;
- per-stage quality and handoff loss;
- final output quality and obligation coverage;
- total tokens, prompt growth, model-switch costs, resource data;
- reliability across independent repetitions;
- failure mode classification and recovery result.

Do not allow a pipeline-level failure to overwrite a component's independent qualification. Likewise, a component's good isolated score does not promote every pipeline containing it.

### 7.2 Qualification states

Use explicit status separate from numeric score:
- TechnicalNotRun / TechnicalBlocked / TechnicalPassed
- SemanticNotScored / SemanticReviewPending / SemanticFailed / SemanticCandidate
- RoleQualified (with an exact task envelope)
- PipelineCandidate / PipelineQualified / HeldForRepair / RejectedForThisConfiguration
- Archived / Retired only with preserved evidence and reason.

A single weak but technically valid sample normally becomes HeldForReview. A deterministic identity, schema, fit, truncation or provenance failure can hold the affected lane immediately.

### 7.3 Final answer quality dominates efficiency

Apply a quality-first decision sequence:
1. Reject hard source/agency/contract failures.
2. Compare task completeness, factuality, uncertainty and provenance.
3. Compare final quality against the direct control.
4. Only among acceptable solutions compare component workload saved, prompt/completion tokens, latency, switching and resource use.

Do not award a model for being brief if it omitted a key uncertainty or source ID. Do not reject a slower helper if it materially improves a critical final result. If quality is equivalent, prefer the simpler, cheaper, more reliable route.

### 7.4 Minimal pipeline rule

Add a component only when it performs a bounded job the downstream model would otherwise have to perform and the end-to-end route improves.

Avoid:
- multiple generic “analyst” stages doing overlapping work;
- auditors that return unstructured PASS while skipping explicit fields;
- repeated full-source paraphrasing;
- writer/finalizer stages added merely to make a topology look complete;
- a second model that regenerates the same claims without reducing work;
- a helper whose output must be fully reconstructed or rechecked at greater cost.

A sensible future topology may be: deterministic extraction where possible → qualified state/claim specialist → qualified synthesis/adjudicator → deterministic final validator. It is a hypothesis, not a mandated architecture; the model should earn each slot.

---

## 8. Preset research and promotion

### December 24
A/B conditions are compound and context-confounded as described in Section 3.2. They should generate hypotheses, not determine defaults. The P0/Candidate condition can sometimes be a repeated baseline and must be identified as such.

### December 25
P0/P1/P2 are matched sampler sets. The serialized requests show the expected role values applied consistently across the direct/candidate definitions:
- P0: installed profile.
- P1: conservative role-specific compound values.
- P2: exploratory compound values.

These settings are temporary benchmark overlays. They do not mutate installed profiles. Request bodies show the requested parameter values; the response lacks a field-by-field applied-settings echo, so the records prove the serialized requests, not independent runtime confirmation of every parameter.

The comparison conditions are not repetitions. No single-parameter causal claims should be made.

### Promotion rule

The v0.5 policy is sound:
- preserve existing named preset IDs and values byte-for-byte;
- add a versioned role preset, not an in-place mutation;
- require three fresh same-condition repetitions and manual semantic review;
- require a repeatable advantage over the current control without a critical violation;
- promote only for the exact tested role/task/runtime envelope.
- do not promote based on speed, valid JSON, completion status or one attractive output.

No current launcher-default promotion is supported. The correct present disposition is NO_EVIDENCE / KEEP_AS_IS until the planned targeted repeats are complete.

---

## 9. Implementation review for the executioner

These items should be treated as acceptance requirements, not optional polish.

### Required in the integrated v0.5 patch

1. Preserve the 18-cell results and all older standalone/pipeline runs append-only.
2. Implement independent lanes and cells for the Qwen and legacy queues, including approval/hold/fallback/continue-approved-lanes behaviour.
3. Keep strict benchmark max-token budgets; refuse before dispatch instead of shrinking or truncating.
4. Implement per-scene context planning and temporary owner-aware runtime override/reload/restore.
5. Complete the Qwen3.6 adapter/pilot, with 1.8.8 and 1.8.9 separate technical identities.
6. Complete the separate Qwen4 exact GGUF-shard + read-only PLE + memory/runtime gate and seven-request pilot. A Qwen4 failure must not block Qwen3.6.
7. Implement the targeted Gemma/Phi/Nemotron/DeepSeek legacy batch, preserving the existing scenes and role scope.
8. Implement the three matched support scenarios with stage-level and end-to-end review records.
9. Preserve current preset IDs and add only evidence-supported versioned role presets.
10. Include deterministic tests for exact trace handoff bytes/hash, source-ID integrity, lane isolation, fit/overflow boundary, context restoration, pilot reuse identity and interrupted recovery.
11. Keep model generation serial on this laptop; use the recovery-safe temporary 80% Windows processor maximum-performance ceiling for sustained batches and restore exact prior AC/DC values.
12. Do not modify OMEN Gaming Hub, drivers, global power plans, unrelated services or the user's RAG data.

### Specific defects/gaps confirmed in the reviewed snapshot

- The Qwen3.6 semantic pilot calculates fit per scene but returns before all semantic work if any one scene is blocked. This violates the v0.5 cell/lane isolation rule.
- The Qwen4 semantic pilot has the same all-scenes preflight abort pattern.
- Existing pipeline trace source diagnostics check the required JSON field in the definition, but do not yet prove the exact bytes passed to the next stage match reasoning_content when ordinary assistant content differs.
- December 25 raw DeepSeek trace records contain a stale/misleading EffectiveHandoffOutput field. A later source commit appears to fix it and adds a hash, but the regression should explicitly test it.
- The v0.5 specification correctly requires per-scene hold and fallback; the scripts must not silently keep a whole pilot as one all-or-nothing unit.
- The user-visible campaign state and implementation handoff must say whether a file is staged, in a branch, in an installer, or actually installed on the target. Do not conflate these states.

### Required addition after the current v0.5 role gates

Add a small **Component Economy Pilot** using BM-TRACK-001 and BM-DISTILL-001. Keep it independent and separately gated. Recommended order:

1. BM-TRACK-001: one Phi pilot and one Nemotron pilot, hard source/ID gates. Only the better passing candidate proceeds to three same-condition repetitions.
2. BM-DISTILL-001: one small-model distillation pilot, followed by the paired downstream continuation comparison against direct Gemma. Repeat only if the handoff preserves every hard constraint and the downstream output remains fully correct.
3. Add a deterministic state extraction baseline for BM-TRACK-001 if economically practical. A deterministic parser that is just as reliable and cheaper is preferable to a model.
4. Do not run a 48-job matrix for these tasks. This is a narrow component qualification, not another all-model sweep.

The exact small-model candidate for distillation should be chosen after the BM-TRACK result and the v0.5 Phi/Nemotron role tests; do not automatically assume the same model wins both roles.

This pilot should use the same lane/cell/fallback infrastructure built for v0.5, rather than create a separate workbench. It may be staged as a new versioned amendment if including it would destabilize the current integrated implementation, but its acceptance design should be preserved now.

---

## 10. Reviewer conclusions and unresolved decisions

### Decisions that are already clear

- Gemma remains the primary direct adjudication/synthesis control.
- Phi's exact current evidence-map → Gemma semantic helper configuration is rejected for lack of incremental value and ID integrity.
- Phi direct bounded audit remains a qualification candidate.
- Nemotron is a chronology-only conditional candidate.
- DeepSeek is trace-only and remains untrusted.
- Stheno is not qualified for strict automated writing/integration.
- Ornith remains quarantined.
- No general model winner or launcher-default change is justified.
- Qwen3.6 1.8.9 is eligible for semantic pilot only; Qwen3.6 1.8.8 needs corrected visible API smoke/lifecycle; Qwen4 remains separately gated.
- No current pipeline role should be promoted merely because its stages finish or its JSON parses.

### Decisions still requiring user semantic judgement

1. Whether the quality improvement from DeepSeek trace → Gemma P0 is worth its substantial generation-token and prompt cost. I recommend three fresh P0 matched pairs only if that trade-off is acceptable.
2. Whether the direct-Gemma Kestrel comparison should be added alongside the existing multi-stage control and specialist candidate. I recommend it if the intended conclusion is “support pipeline beats a single model”.
3. Which user-facing workloads should anchor the first real downstream distillation task beyond BM-DISTILL-001's source-packet contract. The proposed Ticket 417 continuation is an adequate synthetic starting point, but a real workload should eventually validate transfer.

### What this review does not claim

- It does not claim any model is globally best.
- It does not claim any of the 80 standalone outputs is formally qualified.
- It does not claim the 18 matched pipeline outputs passed an automated semantic contract.
- It does not claim target thermal or VRAM efficiency.
- It does not claim all v0.5 features are implemented or installed.
- It does not claim the task-graph system is already a live dynamic planner.
- It does not declare any helper useful merely because its output is short.

The project should optimize for a dependable assistant that produces better answers than the strongest qualified direct model. Component cost and execution time are secondary to that requirement, but component value must be demonstrated rather than assumed.

## 11. Primary source map

- Ranked assessment: AutomatedUploads/Documentation/BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md
- 80-run score addendum: AutomatedUploads/Documentation/BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md
- Scope reset: AutomatedUploads/Documentation/ORCHESTRATOR_EXECUTOR_RESET_AND_SCOPE_RECONCILIATION_2026-12-25_v0.1.md
- v0.5 execution spec: AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md
- Orchestrator reconciliation: AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md
- Workbench gap review: AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md
- Task-graph contract: AutomatedUploads/Documentation/TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt
- Qwen capability/preset evidence: AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md
- Qwen technical runtime evidence: AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt
- Qwen executor handoff: AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md
- December 25 pipeline state: AutomatedUploads/Launcher/State/PipelineBenchmarkCampaign_v0160.json
- December 25 pipeline raw logs: AutomatedUploads/Logs/Pipelines/
- December 24 standalone raw logs and QualificationIndex: AutomatedUploads/Logs/Benchmarks/StandaloneModel/
- Staged component scenes: AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json, BM-DISTILL-001.json, BM-ROUTE-001.json, BM-TRACE-001.json

**End of independent review v0.1.**