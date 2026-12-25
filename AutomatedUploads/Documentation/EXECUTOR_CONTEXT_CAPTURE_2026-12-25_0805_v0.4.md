# LocalAI Executor Context Capture v0.4

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Feature branch: benchmark-campaign-v0.6  
Staging PR: https://github.com/ianbencher-hash/localai/pull/3

## Start here

1. Campaign programme authority: `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md`
2. Current implementation/scope handoff: `AutomatedUploads/Documentation/BENCHMARK_CAMPAIGN_IMPLEMENTATION_HANDOFF_v0.6_2026-12-25.md`
3. Source-level workbench gap review: `AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md`
4. Current single-model preset decision: `AutomatedUploads/Documentation/SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md`
5. Cross-chat architecture reconciliation: `AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md`
6. Qwen3.6 technical runtime history: `AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`
7. Previous executor handoff: `AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md`

Do not use the v0.6 implementation as a replacement for the broader campaign plan. The full Qwen semantic and long-batch queues, the legacy 42–48 request batch, and standalone long-queue lane fallback remain open work.

## What v0.6 implements

### Workload-aware thermal pacing

File: `LocalAI/Launcher/Engine/Compute/ThermalPacing.ps1`

- Light: 5 seconds
- Moderate: 12 seconds
- Heavy: 25 seconds
- Very heavy: 38 seconds
- Consecutive heavy/very-heavy runs add bounded transition time, max50 seconds.
- Work estimate uses generation duration and weighted token work (prompt×0.25 + completion).
- A user-set interval is an additional minimum.
- Newly created standalone queue jobs (single and bulk) use AdaptiveWorkload.
- Existing jobs retain their saved idle interval as a minimum through LegacyFixedMinimum migration.
- Standalone benchmark jobs also use elapsed attempt duration as a clearly labeled proxy for failed/aborted requests when completion token metrics are unavailable.
- Pipeline benchmark stages use adaptive pacing after each completed generation; ordinary interactive pipeline runs are unaffected.
- TelemetryStatus remains Unavailable_TimerFallback until a qualified target sensor source is integrated. No temperature or fan data is invented. No fan, BIOS, OMEN Gaming Hub, driver or global power-plan controls are issued.

This is bounded transition pacing, not a target-temperature cooldown. These are initial workload heuristics, not demonstrated thermal optimum settings.

### Strict full-output benchmark budget

File: `LocalAI/Launcher/Engine/PipelineEngine.ps1`

Invoke-LocalAIChatCompletion now supports RequireFullOutputBudget. Standalone benchmark runs and non-interactive benchmark pipeline stages use it. Exact rendered chat messages are token-counted on the active model/context. If requested max_tokens plus safety reserve do not fit, the engine throws before dispatch and records GenerationDispatched=false. It does not trim the prompt or silently lower max_tokens. Ordinary chat remains backward compatible and keeps the existing flexible budget logic.

### Matched multi-scenario pipeline screening

Manifest: `LocalAI/Config/Benchmarks/Pipelines/Matched_MultiModel_Support_Pilot_v0160.json`

Pipeline definitions (all BenchmarkOnly and hidden from the normal menu):
- Pilot_Kestrel_GemmaControl_v0160
- Pilot_Kestrel_PhiSpecialists_v0160
- Pilot_Causal_GemmaDirect_v0160
- Pilot_Causal_DeepSeekTraceGemma_v0160
- Pilot_Semantic_GemmaDirect_v0160
- Pilot_Semantic_PhiGemma_v0160

Three sampler sets:
- P0-InstalledBaseline: exact installed profile values.
- P1-Conservative: temporary role-specific comparison settings.
- P2-Exploratory: temporary higher-variation role settings.

First pass: 3 scenarios × 2 routes × 3 sampler sets = 18 pipeline runs and 51 serial model-stage generations.

Controls/candidates:
- Kestrel: validated Gemma control vs bounded Phi/Phi specialist handoffs before Gemma adjudication. Same source input, calculation plan, authoritative facts, same Stheno/Phi downstream stages and same final output gates.
- Causal evidence: direct Gemma vs DeepSeek reasoning_content trace → Gemma independent verification. The trace source must equal the API's separate message reasoning_content field. Ordinary assistant content or an extracted think block cannot pass.
- Semantic claims: direct Gemma vs Phi evidence map → Gemma independent audit. Final OutputContract text is identical.

P1/P2 overrides are temporary request-level values only; no installed generation profile or existing preset ID is modified.

Pipeline Runner menu:
- Option12 runs/resumes the matched multi-scenario support-model pilot.
- On completion, invoking option12 again offers REPEAT to create a new matched replication (ReplicationIndex increments; previous RunIds/output paths stay in AttemptHistory).
- RESUME is a separate explicit option for interrupted cells and matches partial logs by BenchmarkCampaignJobId.
- Independent failed cells continue; a shared runtime owner/model-identity failure holds the remaining cells.
- No automatic retry or model hot-swap occurs inside an active generation.

Campaign state:
`Launcher/State/PipelineBenchmarkCampaign_v0160.json`

### Installer package

Kit source:
`AutomatedUploads/Tools/BenchmarkCampaignKit_v0.6/`

The workflow builds a ZIP containing 16 hash-manifested payload files, installer BAT/PowerShell and README, then runs the installer's PreflightOnly mode against the supported staging workspace. The installer accepts named baseline hashes or already-installed matching files, creates dated backups, copies through temporary paths and runs regression scripts after install. A post-install failure attempts to restore only files changed by this installer.

The latest Windows workflow and artifact identity should be added to this context file after its current head completes. Do not claim the package installed into the user's machine; only the user runs the BAT.

## Current v0.6 scope boundary

Not yet implemented in the v0.6 installer:
- Qwen3.6 seven-request semantic pilot and 48-job queue.
- Qwen4 exact PLE-disk semantic pilot and 48-job queue.
- Targeted legacy standalone 42–48 request campaign.
- Standalone pilot-approved independent lane/cell fallback queue.
- Qwen and legacy lane status/approval/recovery menus.

The pipeline pilot's per-cell recovery does not satisfy the standalone long-queue fallback requirement.

## Existing hardware / LocalAI constraints still apply

- HP OMEN16-n0033dx; Ryzen7 5800H; 16GB RAM; RX6600M 8GB VRAM, gfx1032.
- Windows11 / PowerShell5.1. Use BAT entry points for the user.
- One model generation/runtime at a time.
- Keep KoboldCpp and Runtime Manager unchanged except through additive runner integrations.
- E:\RAG and Qwen4 PLE strictly read-only.
- No OMEN Gaming Hub, driver, PATH, global power plan, BIOS or unrelated-service modifications.
- Sustained benchmark execution retains temporary recovery-safe 80% Windows processor maximum-performance ceiling, exact restoration of previous AC/DC values, four CPU threads and BelowNormal priority, where the runner already applies it.
