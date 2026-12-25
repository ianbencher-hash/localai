# Benchmark Campaign Protocol Amendment v0.1
**Date:** 2026-12-25  
**Applies to:** future LocalAI benchmark batches; additive clarification to Execution Campaign Specification v0.5  
**Repository:** ianbencher-hash/localai  
**Source evidence:** uploaderworkaround, reviewed source snapshot 15b88a99ee8c5cce900d355c764481e07b74d148  
**Status:** Orchestrator-approved design amendment for Project Manager reconciliation. Not an execution record or profile promotion.

This amendment restores two established requirements that were underrepresented in the first independent review and clarifies the actual optimization objective for small-model support components.

---

## 1. Corrected optimization objective: downstream context and workload relief

The prior review overemphasized total generated-token cost when judging support-model routes. That is not the primary optimization objective for this project.

The user's principal concern, especially for long-running RPG sessions, is that the downstream primary model eventually runs out of usable context or must repeatedly re-process a large accumulated history. A smaller helper can be valuable even if it generates additional tokens, provided it reliably reduces the context and analytical work required from the downstream model.

### 1.1 Separate two kinds of support route

**A. Analysis augmentation**

A helper receives a task/source and produces an additional trace, evidence map, candidate explanation or set of hypotheses. The downstream model still receives the original source and task plus the helper output.

This can improve completeness or reduce re-derivation, but it often increases downstream prompt size. DeepSeek reasoning trace → Gemma is presently this kind of route. It must not be called a context-saving route unless its rendered downstream prompt is actually smaller than the direct control.

**B. Context compaction / working-state replacement**

A helper receives the accumulated source/history and produces a compact, provenance-bearing working-state packet. The downstream model receives that packet and the current task instead of the full repeated history. The original authoritative source remains archived and retrievable by source IDs or stable references.

This is the route that directly addresses the RPG context problem. It should be prioritized for tracking, distillation, state updates, chronology and NPC-knowledge ledgers.

Do not append the compact packet to the entire original history in the assisted arm. That would test additive augmentation, not context replacement. The direct arm receives the full source; the assisted arm receives the compact packet plus the same task and the same minimal source-reference mechanism.

### 1.2 Primary, secondary and diagnostic measures

Score every support route with the following hierarchy.

**Primary: downstream context relief and correctness**
- Exact rendered direct-control downstream prompt tokens.
- Exact rendered assisted downstream prompt tokens.
- Absolute and percentage change in downstream input tokens.
- Maximum required downstream context among all stages.
- Context headroom remaining after the unchanged requested output allowance and runtime reserve.
- Retention of every hard constraint, obligation, current-state fact and relevant uncertainty.
- Provenance/source-ID integrity.
- Final answer quality against the original source and exact same output contract.

Use the actual target model/runtime tokenizer and rendered chat template for both arms. Do not estimate from character counts or the raw length of the handoff.

**Secondary: downstream workload relief**
- Which required extraction, tracking, classification, chronology, knowledge-boundary or synthesis obligations were correctly completed by the helper.
- Which of those obligations the downstream model no longer needed to reconstruct.
- Whether the downstream model repeats, corrects, or contradicts the helper's work.
- Downstream completion tokens and generation duration as imperfect workload proxies, not as the definition of workload.
- Number and cost of deterministic verification checks, re-derivations and repairs.
- Whether the downstream task can be completed with a smaller, safer output budget without losing obligations. Do not change the output budget inside a matched comparison.

**Diagnostic: whole-route cost and hardware behaviour**
- Helper prompt/completion tokens.
- Downstream prompt/completion tokens.
- Total prompt/completion tokens across the route.
- Latency, process/model-switch overhead and resource observations.
- Peak process working set/private bytes, system commit/available RAM, validated GPU memory/temperature telemetry, and post-run recovery state.

Total generated tokens are useful diagnostics, but a helper is not to be rejected merely because it emits 500 tokens. For an RPG working-state compactor, removing 2,000 tokens from the next Gemma request while retaining all mandatory state can be a substantial win even if the helper adds generation work.

Conversely, a shorter packet is not useful if it omits a relationship change, player-controlled decision, unresolved clue, inventory item or source qualification that the next scene needs.

### 1.3 Required derived fields

Add these to the component/pipeline result schema, or provide an equivalent structured review record:

- DirectDownstreamPromptTokens
- AssistedDownstreamPromptTokens
- DownstreamPromptTokensSaved
- DownstreamPromptReductionPercent
- DirectDownstreamContextHeadroomTokens
- AssistedDownstreamContextHeadroomTokens
- MaximumStageContextRequiredTokens
- HardObligationCoverage
- SourceIdCoverage
- UncertaintyRetention
- HelperWorkCorrectness
- DownstreamReDerivationRequired
- DownstreamHelperWorkRepeated
- DownstreamCompletionTokensDirect
- DownstreamCompletionTokensAssisted
- RepairAndVerificationTokens
- WholeRoutePromptTokens
- WholeRouteCompletionTokens
- FinalQualityDisposition
- ContextReliefDisposition

A helper can receive a CONTEXT_RELIEF_WIN only if the assisted downstream prompt is materially smaller and the final result remains correct. A helper can receive a WORKLOAD_RELIEF_WIN without a context win if it reduces verified downstream analytical work. A helper can improve quality at extra cost without being an efficiency win. These are distinct findings.

### 1.4 RPG context-packet target

For future RPG memory/context work, test a compact, updateable active-state packet that includes as appropriate:
- current scene/time/location and present NPCs;
- player-character state and explicit player-agency boundary;
- event chronology, source IDs, time uncertainty and unresolved contradictions;
- per-NPC knowledge/access boundaries;
- inventory, equipment, money/credits, ownership and transactions;
- relationships and explicitly changed relationship states;
- current objectives, promises, open questions and hard constraints;
- canonical archive references for older facts not required in the immediate working set.

Do not ask a small model to rewrite the entire campaign history every turn. Test incremental updates against an existing state packet, and validate the delta. Keep a read-only canonical event/source archive and a separately versioned active working state. The context packet is a navigational working view, not a replacement for source truth.

BM-DISTILL-001 is a starting packet-quality scene, not a complete RPG memory qualification. Its downstream continuation comparison must test whether context is genuinely saved.

---

## 2. Mandatory speculative-preset and refinement rule

A standing LocalAI design rule was reaffirmed in ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md, under “2026-12-25 policy reaffirmation: compound speculative presets remain mandatory”.

That rule was not carried through clearly enough in the first independent review and is not fully represented by the v0.5 legacy-model batch. This amendment makes it an explicit campaign acceptance requirement.

Every new benchmark campaign that evaluates tunable generation/runtime parameters must include all three condition families:

1. **Stable anchor/control:** preserve the installed or evidence-backed baseline.
2. **Promising-setting refinement:** revisit at least one previously promising exact setting or compound bundle, under matched conditions, and then perform a targeted one-factor or small fractional follow-up where justified.
3. **Speculative exploration:** include a distinct exploratory lane containing deliberately speculative, evidence-informed compound presets. These may vary several related parameters together and may intentionally test settings well outside the default range.

A temperature-only ladder is useful but does not satisfy the speculative-preset requirement by itself. A prior speculative bundle that is simply repeated at its original confounded context does not satisfy refinement.

### 2.1 Speculative exploration must be real, but bounded

- Include at least two distinct exploratory bundles across the campaign where the selected runtimes expose meaningful parameter controls. At least one should be genuinely high-exploration/high-variance rather than a minor variation around baseline.
- Assign bundles to tasks where the hypothesis makes sense. Do not force every model into every task or invent a role for a model that has not earned one.
- Bundles may combine temperature, top-p, top-k, min-p, repetition/presence/frequency penalties, sampler order, smoothing or other supported decoding controls. Where justified by a separate hypothesis, exploration may also cover reasoning mode/budget, context strategy, KV/cache/offload or runtime settings.
- Sampler bundles and runtime/offload bundles are separate experimental families. Do not combine a runtime identity/context/offload change with sampler changes and then attribute the outcome to one of them.
- Record the hypothesis, exact serialized request, exact supported/applied settings, unsupported/ignored settings, model/GGUF hash, runtime/build hash, rendered prompt hash, scene hash, context, unchanged output allowance, thinking/reasoning mode and resource telemetry provenance.
- Use the exact same context and output allowance for same-scene sampler comparisons. A larger context must not be bundled silently with a sampler preset.
- Exploratory conditions are allowed to fail. Preserve failed settings and their outputs as searchable evidence. Do not promote them because they are interesting or because they complete cleanly.
- Each exploratory lane starts with a viability sample. A deterministic schema, format, provenance, identity or output-budget failure holds that lane. A semantically weak but otherwise valid single sample is usually HeldForReview; one targeted repeat may be used before rejecting a potentially valuable lane.
- Only credible bundles receive three fresh same-condition repetitions. If results conflict, increase repetitions or design a narrower follow-up.

### 2.2 Refinement of previous promising conditions

A previous promising result is a hypothesis to refine, not a default to install. The exact prior output and setting must be reused as evidence and its raw RunId preserved.

A proper refinement sequence is:
1. Recover the exact previously promising request and confirm its scene, prompt, context, output allowance, model/runtime identity and preset values.
2. Repeat the promising bundle under a matched context/output envelope against the baseline. Use fresh requests; never overwrite the old output.
3. If the improvement repeats, isolate the likely contributing fields with one-factor follow-up or a small fractional design.
4. If it does not repeat, retain the original sample as a one-off positive result and do not build a role/default on it.
5. If the bundle improves quality but increases context, decide whether that trade-off is acceptable for the intended workload; do not describe it as context relief.

### 2.3 Current refinement targets already justified by evidence

These are priorities, not automatic winners:

**Gemma 4 26B A4B**
- Preserve installed baseline G0 (1.0 / 0.95 / 64).
- The prior G5/Speculative-B bundle (0.5 / 0.9 / 40) is promising on synthesis/source hierarchy and nominal-versus-measured semantic claims. Repeat it against G0 at fixed context 3072 on BM-SYNTH-001 and BM-SEMANTIC-001, using the existing records as references, not as fresh repetitions.
- After repeatability, refine temperature separately (the prior hypothesis includes 0.5 versus 1.0; 1.2 is the high-temperature comparison) and only then isolate top-p/top-k.
- Retain a high-exploration lane. The old G4/Spec-A bundle (1.2 / 0.98 / 80) is a genuine exploratory comparator, but its earlier 6144-context runs are confounded against the 3072-context B runs. Any meaningful retest must use the same fixed scene context and unchanged output budget. Do not rerun it on synthesis merely to collect more data if the known source-hierarchy regression is not strategically useful; use a task where the exploratory hypothesis can answer a real question.

**Nemotron 3 Nano 4B**
- Retain the official reasoning baseline N1 (1.0 / 1.0, thinking ON) and the exact N4/Spec-B bundle (0.3 / 0.9 / top-k 40 / repetition 1.05 / presence 0.5).
- N4 must first repeat and beat N1 on BM-CHRON-001 under matched context 3072.
- If N4 repeats, isolate temperature and top-p separately. Do not use the old N0 observational configuration as the official baseline.
- Keep one high-exploration condition available for a genuinely new bounded task such as BM-TRACK-001, but do not rerun the already-failed N3 chronology output under the same conditions and pretend it is new evidence. Hard source/ID gates apply.

**Phi-4-mini-instruct**
- Preserve the direct audit baseline and temperature ladder 0.0 / 0.2 / 0.4 with all non-temperature settings fixed.
- The old P4/Spec-A bundle (temperature 1.2 / top-p 0.98 / top-k 40 / repetition 1.0 / presence 1.0) had the strongest first-pass audit completeness signal. Its original context 6144 is confounded with baseline 4096 and Spec-B 3072. If its audit value remains strategically interesting, give it one viability sample at the exact same context as the matched control, with exact claim-ID/source-quote gates.
- Do not expand P4 if claim IDs, quotes or classifications shift. Phi's failed map route must not be revived merely because the speculative condition is more verbose.

**DeepSeek R1 Distill 8B**
- P0/0.6/0.95 trace-only remains the baseline role candidate.
- After a valid trace baseline, an exploratory trace-only bundle may test a higher-diversity sampler combination on the unchanged BM-TRACE-001 prompt/context/output cap. The exact exploratory values must be recorded as a versioned hypothesis, not promoted from a label.
- The ordinary assistant final answer remains excluded. Missing reasoning_content is TRACE_UNAVAILABLE.

**Qwen3.6 and Qwen4**
- The existing A/B/C compound bundles remain required.
- Add a deliberately high-exploration D lane as a separately gated, versioned pilot after the initial seven-request viability outputs have been reviewed. Do not silently enlarge the approved 48-run matrix or run D for three repetitions automatically.
- Record the new exploratory bundle and its one-sample screening outcome. Only if it is both technically valid and semantically interesting should it receive three matched repetitions and later ablation.
- Keep Qwen3.6 and Qwen4 presets/runtime identities separate.

**Stheno and Ornith**
- Do not schedule speculative parameter work without a new viable, bounded role hypothesis. The universal campaign rule does not require wasting runs on models currently excluded from the selected role set.
- Stheno remains available for ad-hoc creative use, not strict automatic writing/integration qualification. Ornith remains quarantined unless new evidence justifies reconsideration.

### 2.4 Relation to v0.5 batch counts

The v0.5 42-core + up-to-6-conditional legacy plan remains the core, high-value qualification batch. This amendment adds separately gated exploratory/refinement lanes; it does not silently relabel P0/P1/P2 as repetitions or require every speculative lane to receive a full three-run matrix.

The Project Manager should decide whether to:
- include the initial exploratory viability probes inside the same integrated v0.5 package and approved lane manifest; or
- assign them a small versioned v0.5.1 post-pilot lane.

Either is acceptable. A separate long speculative queue is not required. The first implementation must nevertheless support these lanes in the same lane/cell engine. Do not defer the capability until after the workbench is released.

---

## 3. Corrected interpretation of the December 25 support pilots

The raw token tables in the independent review remain accurate, but their interpretation must be narrowed.

**DeepSeek trace → Gemma**
- DeepSeek helper completion tokens: 1,802 / 1,406 / 1,176 under P0/P1/P2.
- Gemma prompt tokens increased from 741 direct to 1,429 / 1,245 / 1,352 assisted.
- Gemma completion tokens fell from 817 / 805 / 807 direct to 687 / 650 / 542 assisted.
- This is an analysis-augmentation candidate with possible workload transfer, but it increases Gemma's context demand. It is not a context-relief win.
- Whether reduced downstream analysis is worth the larger prompt and helper run is a quality/workload trade-off. The three outputs do not prove the route displaces enough work to justify default use.

**Phi evidence map → Gemma**
- Phi outputs add roughly 377–467 completion tokens.
- Gemma prompt grows from 905 direct to 1,491 / 1,490 / 1,354 assisted.
- Gemma completion does not consistently shrink, and Phi's item mapping is unreliable.
- This route currently has neither a context-relief win nor a demonstrated downstream workload/quality win. Keep it held.

These findings do not rule out a context replacement/distillation architecture. The current matched routes appended analysis; they did not replace large repeated history with a compact active-state packet.

---

## 4. Amendment to component-economy acceptance

A small component qualifies when it reliably takes over one bounded responsibility and provides measurable value to the downstream route.

**For an RPG context/state component, the required success condition is:**
- assisted downstream input context is materially smaller than the direct full-history control;
- the packet retains all mandatory current-state facts, player decisions, NPC knowledge restrictions, inventory/credits/relationships, chronology, unresolved facts and source references required by the fixed next-scene task;
- the primary model's final answer passes the same scene contract and semantic review;
- the primary model does not need to reconstruct omitted history or reverse incorrect helper claims;
- updates to the packet do not silently erase old facts or overwrite the canonical archive.

The helper's input/context and resource requirement still matter, but it can run on a small model or separate bounded context. Report the helper stage's own context separately from the primary downstream context; do not collapse them into total generated tokens.

For all other roles, apply the same principle: assess whether a helper reduces the exact burden that matters for that downstream task (context, extraction, classification, evidence lookup, state maintenance or decision work). Do not insist that every helper reduce all cost dimensions simultaneously.

---

## 5. Source precedence and handoff

This amendment must be read with:
- EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md (integrated programme authority);
- BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md (Orchestrator assessment);
- BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md (all 80 individual provisional screening scores);
- PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md (older evidence-derived parameter refinement hypotheses);
- ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md (persistent compound-speculation policy reaffirmation);
- EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json (exact paths and blob SHAs for all 80 standalone outputs and all 18 matched pipeline runs).

When an older note and this amendment disagree, v0.5 remains the authority for the integrated queue/lane structure and this amendment controls the additional speculative/refinement and context-relief requirements. Existing raw records and preset IDs are immutable. All profile promotion remains evidence-gated.

**End of Benchmark Campaign Protocol Amendment v0.1.**