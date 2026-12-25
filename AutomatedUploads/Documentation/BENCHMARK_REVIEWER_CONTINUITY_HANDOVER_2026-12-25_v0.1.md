# Benchmark Reviewer Continuity Handover v0.1

**Date:** 2026-12-25  
**Repository:** ianbencher-hash/localai  
**Review branch:** benchmark-review/2026-12-25  
**Review branch base:** uploaderworkaround at 15b88a99ee8c5cce900d355c764481e07b74d148

This file exists because this role is expected to outlive a single chat context. Read it before continuing work. The full review is INDEPENDENT_BENCHMARK_REVIEW_2026-12-25_v0.1.md in the same Documentation directory.

## 1. Role and priorities

This chat owns independent benchmark evidence review, model/component/pipeline qualification, experimental design, and implementation-ready handoff to the executioner.

Do not take over implementation. Do not modify the user's active installation. Do not silently merge the upload branch into main.

The user's overriding objective is a dependable assistant that can outperform its strongest qualified single-model alternative through bounded specialization, delegation, distillation, evidence management and verification. Qualitative quality and reliability dominate speed. The user accepts slow execution when the result is dependable.

Every candidate component must be assessed for whether it can reliably reduce downstream model generation by handling a small recurring responsibility. Measure helper tokens, downstream prompt/completion tokens saved, verification/repair overhead and final output quality. A helper need not be a complete pipeline stage to be valuable.

## 2. Source and branch facts

- Repository: ianbencher-hash/localai
- main is default/source branch.
- uploaderworkaround is upload-intake staging. Treat its files as raw evidence or snapshots, not approved source or proof of installed state.
- benchmark-review/2026-12-25 was created from uploaderworkaround SHA 15b88a99ee8c5cce900d355c764481e07b74d148.
- Do not merge uploaderworkaround wholesale into main.
- PR #3 for benchmark-campaign-v0.6 is open and unmerged. It contains the 18-cell pipeline campaign and menu overlay, not the full v0.5 implementation.
- execution-campaign-v0.5-integrated contains executor context capture v0.4 and the integrated programme handoff; the authoritative design remains v0.5 on uploaderworkaround.

## 3. Most important evidence conclusions

- Gemma 4 26B A4B: strongest current candidate for evidence adjudication/synthesis; keep as direct control. Known source hierarchy and nominal-vs-measured regressions remain.
- Phi-4-mini: direct bounded claim-audit qualification candidate. Exact item-ID/source-ID/quote mapping must be a hard gate. Current Phi evidence-map → Gemma semantic route did not add value and should not be repeated.
- Nemotron 3 Nano 4B: chronology-only conditional candidate. Repeat official baseline N1 versus N4, three matched pairs. No general knowledge/planning/audit promotion.
- DeepSeek R1 Distill 8B: API reasoning_content trace-only candidate. Never use ordinary final content or regex-extracted think block as the scored handoff. Assisted causal P0/P1 showed quality signals but high total-token and prompt costs; the helper has not demonstrated token savings.
- Stheno v3.2: not qualified for strict writer/integrator/revision contracts. Do not make it a mandatory automated final stage.
- Ornith 1.5: quarantined due loops/truncation/unsupported attribution.
- Qwen3.6 RustingStrata 1.8.9: technical smoke/unload/stop and short CLI test passed. Semantic pilot entry only, no semantic rank.
- Qwen3.6 RustingStrata 1.8.8: needs corrected visible-output 96-token API smoke and lifecycle pass.
- Qwen4: distinct model + two-shard GGUF + read-only external PLE + RustingStrata path; target qualification not demonstrated in the uploaded runtime entry record.

No universal model ranking or launcher-default promotion is supported.

## 4. Key raw evidence and numeric facts

### December 24 standalone campaign
QualificationIndex has 80 records, 20 each for Gemma, Phi, Nemotron and Stheno. All finish stop/non-truncated, but all remain UNQUALIFIED, TaskSuccess NotScored, HumanSemanticReview Pending and confidence insufficient single run.

Existing 80-run score addendum is a provisional per-run review, not an official score update. Own-suite task means:
- Gemma: ADJ 9.32, AUDIT 8.64, SEMANTIC 8.08, SYNTH 7.92.
- Phi: AUDIT 7.10, SEMANTIC 6.82, KNOW 6.28, CHRON 4.56.
- Nemotron: CHRON 7.22, AUDIT 6.90, KNOW 5.40, PLAN 4.70.
- Stheno: DIALOGUE 6.68, REVISION 4.04, INTEGRATE 3.58, WRITE 3.04.

A/B conditions are context-confounded: Spec A uses context 6144 and its model-specific exploratory sampler; Spec B context 3072 and its conservative sampler. Do not attribute differences to one sampler field. Stheno's candidate condition repeats baseline.

### December 25 matched pilot
Campaign Matched_MultiModel_Support_Pilot_v0160: 18 cells, 51 planned model-stage generations, 12 completed, 6 failed. Completed run records have OutputValidationStatus=NotConfigured. P0/P1/P2 are three sampler conditions, not three repetitions.

Kestrel: all six cells failed at context-fit or contract gates; Gemma controls did not dispatch. Zero valid paired outputs. Not rankable.

Causal:
- Direct Gemma completion P0/P1/P2: 817 / 805 / 807.
- DeepSeek + Gemma total completion: 2489 / 2056 / 1718.
- Direct Gemma prompt tokens: 741.
- Assisted Gemma prompt tokens: 1429 / 1245 / 1352.
P0/P1 trace route may improve evidence coverage, but it costs materially more total generation and prompt tokens. No component token savings demonstrated.

Semantic:
- Direct Gemma completion P0/P1/P2: 771 / 807 / 732.
- Phi + Gemma total completion: 1232 / 1172 / 1140.
- Direct Gemma prompt tokens: 905.
- Assisted Gemma prompt tokens: 1491 / 1490 / 1354.
Phi did not produce an end-to-end quality improvement; ID mapping unreliable. Do not expand this exact route.

### Historical pipeline warning
Older runs sometimes reported Completed despite a truncated stage or a final answer violating a later stricter contract. The older Kestrel run 20261219_073427_572 ended at 262 words, while the later validated definition required 450–700 words. Treat it as operational completion, not contract success. Score each stage and end-to-end route separately.

## 5. Implementation/source observations

- v0.5 is still the controlling integrated campaign design; not all its features are implemented or installed.
- The existing task-graph code is a declarative contract and deterministic validator, not a live prompt planner.
- The runner has a strict full-output budget opt-in and stops truncated stages before downstream handoff.
- Later PipelineRunner source commit 3cd0d3adf8edfad2690c76c11cc130ccaab4b713 records reasoning-only handoff output from ReasoningText with a SHA. This plausibly fixes the old raw EffectiveHandoffOutput mismatch, but diagnostics need a synthetic divergent reasoning/content test proving exact bytes, source and hash.
- Qwen3.6 semantic pilot script holds the entire pilot when any scene fails preflight. Qwen4 semantic pilot script does the same. This conflicts with v0.5 independent scene/context cells and fallback.
- v0.5 requires independent lanes/cells, continue approved lanes, versioned repairs, per-scene context planner, strict output fit, human pilot approval, Qwen technical/runtime adapters and the legacy targeted role batch.
- Current active profiles remain NO_EVIDENCE / KEEP_AS_IS for launcher-default promotion.

## 6. Component-economy work to pursue

**Corrected primary efficiency objective:** for long-running RPG/state work, reducing the downstream primary model's exact rendered prompt/context burden is more important than minimizing total tokens generated across the whole route. Separate analysis augmentation (original source + helper output) from context compaction/replacement (compact packet replaces repeated history). The DeepSeek→Gemma and Phi→Gemma pilots are augmentation routes and increased Gemma prompt size; neither demonstrated context relief. BM-DISTILL-001 must be tested as a replacement packet with a fixed downstream continuation task. Compare exact direct versus assisted downstream prompt tokens, remaining context headroom, obligation/source retention, downstream re-derivation and final quality. Total route tokens are diagnostic, not the primary efficiency objective.

**Standing campaign rule:** every tunable campaign has a baseline/control, at least one refinement of a previously promising setting under matched conditions, and speculative compound preset exploration. Include at least two distinct exploratory bundles campaign-wide where runtime controls allow, with at least one genuinely high-exploration bundle; use one-sample viability lanes, preserve exact requests, repeat promising settings, then use one-factor/fractional follow-up. The v0.5 legacy matrix is missing a clearly reserved speculative lane. See the protocol amendment for specific Gemma/Phi/Nemotron/DeepSeek/Qwen targets.

Two staged scenes are ready:
- BM-TRACK-001: track AX-17 / AX17-440; reject AX-71 decoys, unsigned assignment, manifest without loading scan, unreadable camera; last confirmed is Dock 3 at 08:34 with seal intact at that time only; later location unknown. Candidate Phi and Nemotron; exact source/ID integrity hard gates.
- BM-DISTILL-001: compress Ticket 417 into <=160 words while preserving C01-C07, sources, F05+F06, unresolved clock offset and no-resolution/no-reboot/no-switchover. Add a downstream paired continuation task to measure actual workload saved; scene alone measures packet quality, not downstream value.
- BM-ROUTE-001 is synthetic controller fixture only, not evidence about real LocalAI models.
- BM-TRACE-001 is API reasoning_content trace-only, DeepSeek Q4_K_M, 3 repeats.

Use the v0.5 lane/cell infrastructure; do not create a separate benchmark workbench or another broad all-model matrix. For tracking, compare a small model against deterministic exact-ID extraction if feasible. For distillation, compare direct Gemma(full source) against helper→Gemma(compact packet), same final task and same final output contract. Count helper generation, helper prompt, downstream prompt, downstream completion, repairs and verification costs.

## 7. Next review actions

1. Read BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md and BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md first. They are the existing human interpretation layer. Do not independently rediscover the same results before reading them.
2. Read BENCHMARK_CAMPAIGN_PROTOCOL_AMENDMENT_2026-12-25_v0.1.md for the corrected context-relief objective and mandatory speculative/refinement rule.
3. Read EXECUTIONER_BENCHMARK_DELTA_HANDOFF_2026-12-25_v0.2.md for current implementation acceptance requirements.
4. Use EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json for exact paths and Git blob SHAs. It pre-indexes all 80 standalone JSON/TXT outputs and all 18 matched-pipeline JSON records. Fetch exact files only when coding/tests require them; do not scan the repository tree or manually re-review all runs as a prerequisite.
5. The review branch and documents were fetched back and verified. The review, continuity and executioner documents must retain exact GitHub links in the final PM handoff.
6. Continue only if needed with a focused review of source outputs not already assessed; do not claim the independent reviewer re-read all 80 raw outputs.
7. If the user changes campaign scope, record a new versioned amendment; do not silently edit v0.5.

## 8. Rules for the next reviewer

- Keep facts, interpretations, hypotheses and recommendations separately labelled.
- Never infer installed state from GitHub file presence.
- Never count pre-dispatch fit refusal as model failure.
- Never count finish_reason=stop, JSON validity or a completed pipeline as semantic success.
- Never infer global model weakness from one role/task/handoff failure.
- Never promote settings from P0/P1/P2 as if they were repeated samples or one-factor tests.
- Preserve existing preset IDs and raw result records.
- For every support model, separately score component correctness, handoff integrity, final quality, downstream work displaced and total system cost.
- Keep execution serial and respect thermal/resource constraints.
- The user prioritizes quality and reliability over speed.

**End of reviewer continuity handover v0.1.**