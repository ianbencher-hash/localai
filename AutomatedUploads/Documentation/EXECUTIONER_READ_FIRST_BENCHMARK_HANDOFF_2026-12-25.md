# READ FIRST: LocalAI Benchmark Review Handoff
**Date:** 2026-12-25  
**Repository:** ianbencher-hash/localai  
**Reviewer branch:** benchmark-review/2026-12-25  
**Reviewer branch source snapshot:** uploaderworkaround at 15b88a99ee8c5cce900d355c764481e07b74d148  
**Purpose:** A low-redundancy handoff for the Project Manager and Executioner. Read this before scanning benchmark data.

## Decision

The benchmark review is complete enough to hand to implementation. Do not spend implementation time independently reconstructing the model rankings, reading all 80 standalone outputs again, or enumerating the whole repository to rediscover files.

The implementation target remains the integrated v0.5 programme. This review does not claim that v0.5 is implemented or installed.

## Read in this order

1. [Ranked Evidence Assessment v0.1](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md) — primary existing human interpretation of the 80-run standalone suite and 18-cell matched pilot.
2. [80-run Quick Score Addendum v0.1](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/Documentation/BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md) — per-run provisional scores, role findings and exclusions.
3. [Execution Campaign Specification v0.5](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md) — controlling integrated programme design.
4. [Benchmark Campaign Protocol Amendment v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/BENCHMARK_CAMPAIGN_PROTOCOL_AMENDMENT_2026-12-25_v0.1.md) — corrected context-relief objective and mandatory speculative/refinement lanes.
5. [Executioner Delta Handoff v0.2](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_DELTA_HANDOFF_2026-12-25_v0.2.md) — code/test acceptance list and implementation amendments.
6. [Evidence Index JSON](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json) — exact raw evidence paths and Git blob SHAs.
7. [Reviewer Continuity Handover v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/BENCHMARK_REVIEWER_CONTINUITY_HANDOVER_2026-12-25_v0.1.md) — longer-running reviewer role/context.

## What is already indexed

The JSON evidence index contains:
- all 80 December 24 standalone run JSON records and matching TXT outputs, with exact Git blob SHAs and run metadata;
- all 18 December 25 matched-pipeline raw JSON records, with exact Git blob SHAs;
- the ranked assessment, quick-score addendum, old parameter hypotheses, reconciliation note, v0.5 spec, qualification index, pipeline state, staged scenes and relevant pipeline definitions.

Use the indexed paths and SHAs to fetch only the exact raw record needed for a test or source-level diagnosis. The index itself is machine-readable; an executor script can use it without re-parsing the repository tree.

Important scope honesty:
- The existing Quick Score document says the previous Orchestrator inspected all 80 outputs individually and stored provisional scores.
- The independent reviewer in this review session cross-checked the scoring/index and inspected representative raw outputs plus principal pipeline records; it did not independently reread all 80 raw files.
- The matched pilot outputs are screening evidence, not official semantic qualification records.
- All raw evidence remains unchanged and on uploaderworkaround.

## Main implementation requirements

The executioner should focus on:
1. Integrated v0.5 lane/cell runner, per-scene exact context planning, strict output-budget fit, recovery and fallback.
2. Qwen3.6 and separate Qwen4 technical/runtime/semantic entry paths.
3. Targeted legacy role batch plus mandatory speculative/refinement lanes.
4. Matched pipeline support pilots with stage-level and end-to-end scoring.
5. DeepSeek reasoning_content byte/source/hash regression.
6. Qwen3.6/Qwen4 per-scene hold isolation and Qwen4 API identity refresh after context restart.
7. Component-economy measurements that prioritize downstream prompt/context relief and verified work displaced over total generated tokens.
8. Direct single-Gemma Kestrel comparator as a separate third route, held rather than failed when no safe context fits.
9. BAT-first execution, serial generation, processor-ceiling recovery, append-only run data, package/install/rollback tests.

## Rules against wasted work

- Do not rerun the December 24 80-run suite to recreate already archived results.
- Do not re-read every raw record unless a specific contradiction or code path requires it.
- Do not run the entire 18-cell matched pilot again. Kestrel was not rankable; causal and semantic route dispositions are already documented.
- Do not implement speculative sweeps for Stheno/Ornith merely to satisfy the campaign rule. Speculation applies to suitable selected roles, not every loaded model.
- Do not promote launcher defaults from screening scores or speculative samples.
- Do not infer installed state from GitHub source files or branch contents.
- Do not merge uploaderworkaround wholesale into main.

## Branch and status

- uploaderworkaround: raw upload intake/evidence snapshot; not a maintained source branch.
- main: default/source branch.
- benchmark-review/2026-12-25: reviewer documentation and data index only; no LocalAI implementation files changed.
- execution-campaign-v0.5-integrated and the executor's active implementation branch remain separate implementation work.

The reviewer branch contains documentation only. It does not contain an installer and does not claim anything has been installed or target-tested.

**End of read-first handoff.**