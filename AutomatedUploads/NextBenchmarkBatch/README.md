# Next Benchmark Batch — Staging Folder

**Status:** Design/preparation only. Nothing in this folder is installed or active in the LocalAI registry.

## Start here

1. [Authoritative execution campaign specification v0.2](EXECUTION_CAMPAIGN_SPEC_2026-12-24_v0.2.md)
2. [Delta handoff for the previously successful executor](EXECUTOR_DELTA_HANDOFF_2026-12-24.md)
3. [Model-specific parameter follow-up and Speculative A/B review](PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md)
4. [Supporting campaign framework](CAMPAIGN_DESIGN_2026-12-24.md)
5. [December 24 orchestrator reconciliation notes](../Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md)
6. [Archived December 24 standalone run records](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel)

## Staged scenes

| Scene | Role | Status |
|---|---|---|
| [BM-TRACE-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACE-001.json) | DeepSeek extracted API reasoning trace only | Draft; not run; not active |
| [BM-TRACK-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json) | Exact entity/state tracking with decoy records | Draft; not run; not active |
| [BM-DISTILL-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json) | Compact handoff preserving sources/constraints/uncertainty | Draft; not run; not active |
| [BM-ROUTE-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json) | Capability-aware route and context-fit decision | Draft; synthetic profiles only; not run |

## Purpose and implementation boundary

The v0.2 specification fixes the next wave's model-role matrix, exclusions, parameter values, repetitions, Qwen runtime gates, Qwen semantic entry battery and one small DeepSeek-trace-to-Gemma pipeline comparison. The implementation is still for the executor to build and validate. This README does not activate a queue or modify the installed workspace.

The staging assets extend existing benchmark scenes. They do not replace or duplicate the active registry, queue, model profiles, generation profiles or runtime installation.

## Handling rules

1. Keep all candidate scenes and presets outside the active LocalAI registry until source review, acceptance criteria, installer scope, rollback and static tests are complete.
2. Follow the exact ordered waves and hard gates in v0.2. Do not combine the new engines in a single KoboldCpp queue.
3. Reuse the older December 20 and December 24 run records and existing scene definitions before scheduling duplicate generations.
4. Treat the full Kestrel scene-continuation prompt and the shorter 5,682-character council input as different benchmark inputs.
5. Treat Qwen3.6 and Swift Qwen4 as separate model/runtime identities. Do not route them through KoboldCpp without explicit runtime support.
6. Keep synthetic routing fixtures in BM-ROUTE-001 synthetic. They are not actual LocalAI capability records.
7. Record unknown telemetry, unverified thinking/template state and missing source provenance as unknown. Do not fill gaps by inference.
8. For DeepSeek, the API `reasoning_content` field is the only scored work product. Ordinary assistant `content` is diagnostic-only and must not be handed downstream.

No live queue, active registry change, model load, inference, runtime installation or profile modification was performed while preparing these design documents.
