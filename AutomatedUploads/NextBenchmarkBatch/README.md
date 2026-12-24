# Next Benchmark Batch — Staging Folder

**Status:** Design/preparation only. Nothing in this folder is installed or active in the LocalAI registry.

Start with:
- [Campaign design](CAMPAIGN_DESIGN_2026-12-24.md)
- [Model-specific parameter follow-up and Speculative A/B review](PARAMETER_FOLLOWUP_HYPOTHESES_2026-12-24.md)
- [Delta handoff for the previously successful executor](EXECUTOR_DELTA_HANDOFF_2026-12-24.md)
- [Archived December 24 standalone run records](https://github.com/ianbencher-hash/localai/tree/uploaderworkaround/AutomatedUploads/Logs/Benchmarks/StandaloneModel)
- [BM-TRACK-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json)
- [BM-DISTILL-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json)
- [BM-ROUTE-001](LocalAI/Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json)

## Purpose

This staging folder prepares the next campaign around role qualification, context/output limits, distillation, controller routing, matched Kestrel tests and Qwen runtime/semantic qualification.

It extends the existing LocalAI benchmark scenes. It does not replace or duplicate the current registry, queue, model profiles, generation profiles or runtime installation.

## Important handling rules

1. Keep these candidate scenes outside the active LocalAI registry until source review, acceptance criteria and a deliberate installer/update package are complete.
2. Do not create a benchmark queue from this folder yet. The campaign design deliberately leaves exact matrix size and execution order for a separate planning decision.
3. Reuse the older December 20 JSON run records and existing scene definitions before scheduling duplicate model generations.
4. Treat the full Kestrel scene-continuation prompt and the shorter 5,682-character council input as different benchmark inputs.
5. Treat Qwen3.6 and Swift Qwen4 as separate model/runtime identities. Do not route them through KoboldCpp without explicit runtime support.
6. Keep synthetic routing fixtures in BM-ROUTE-001 synthetic. They are not actual LocalAI capability records.
7. Record unknown telemetry, unverified thinking/template state and missing source provenance as unknown. Do not fill gaps by inference.

## Candidate scene status

| Scene | Role | Status |
|---|---|---|
| BM-TRACK-001 | Exact entity/state tracking with decoy records | Draft; not run |
| BM-DISTILL-001 | Compact handoff preserving sources/constraints/uncertainty | Draft; not run |
| BM-ROUTE-001 | Capability-aware route and context-fit decision | Draft; synthetic profiles only; not run |

No live queue, active registry change, model load, inference, runtime installation or profile modification was performed while preparing this folder.
