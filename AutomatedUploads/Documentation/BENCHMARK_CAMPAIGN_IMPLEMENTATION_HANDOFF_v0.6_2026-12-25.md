# LocalAI Benchmark Campaign Implementation Handoff v0.6

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Feature branch: benchmark-campaign-v0.6  
Staging PR: https://github.com/ianbencher-hash/localai/pull/3  
Campaign identifier: Matched_MultiModel_Support_Pilot_v0160

## What this release implements

This release delivers the requested thermal-pacing change and the first matched multi-model pipeline screening campaign.

### 1. Workload-aware thermal transition pacing

The previous standalone workbench used fixed post-run idle values. The new policy chooses a bounded transition interval from measured generation duration and token work:

| Workload class | Decision rule | Base interval |
|---|---|---:|
| Light | generation <15s and weighted token work <700 | 5s |
| Moderate | generation <60s and weighted token work <3,000 | 12s |
| Heavy | generation <150s and weighted token work <8,000 | 25s |
| VeryHeavy | any larger workload | 38s |

Weighted token work = prompt tokens ×0.25 + completion tokens. Consecutive heavy/very-heavy generations add up to 12s, bounded by a 50s maximum. A user-specified transition interval is an additional minimum, not a replacement for the adaptive decision.

**Interpretation and limits:** these thresholds are an initial workload proxy policy, not a measured temperature controller. The target OMEN sensor source has not yet been qualified; run records explicitly report Unavailable_TimerFallback and contain no invented CPU/GPU temperatures or fan RPM. The wait is a bounded transition interval rather than a deep cooldown or target-temperature dwell. It shortens idle after low work and lengthens it after larger requests, in an attempt to reduce abrupt load transitions without forcing a long return to idle temperature after every small run.

Standalone new queue jobs created through either the single-job or bulk queue builder use adaptive pacing. Existing queued jobs are migrated as LegacyFixedMinimum; their recorded idle duration remains an additional minimum and is not silently rewritten. Failed/aborted standalone attempts use elapsed attempt time only when generation token metrics are unavailable, clearly labeled as a proxy.

Pipeline benchmark stages use the same pacing between completed generations. Ordinary interactive pipeline runs do not get extra waits from this release. The temporary Windows processor maximum-performance ceiling and exact prior AC/DC restoration remain separate from the thermal wait.

### 2. Three matched pipeline scenarios, three sampler sets

The campaign executes 18 matched pipeline runs: three scenarios × control/candidate × three preset sets. It represents 51 serial model-stage generations per full screening pass.

Preset sets:
- P0-InstalledBaseline: uses the exact installed model-profile preset.
- P1-Conservative: benchmark-only conservative comparison values.
- P2-Exploratory: benchmark-only higher-variation comparison values.

These are exploratory conditions, not preset recommendations. They are applied as temporary request-level overrides and do not change the installed GenerationProfiles or historical preset IDs.

Scenarios:

| Scenario | Direct control | Assisted candidate |
|---|---|---|
| Kestrel RPG continuity | Existing validated Gemma adjudication chain | Phi chronology + Phi NPC-knowledge/player-agency specialists, then same Gemma adjudication/writer/auditor topology |
| Causal evidence analysis | Direct Gemma on BM-CAUSAL-001 | DeepSeek reasoning trace → Gemma independent verification |
| Seeded semantic claims | Direct Gemma on BM-SEMANTIC-001 | Phi evidence map → Gemma independent adjudication |

Matching details:
- Kestrel uses the same exact DefaultInputFile, calculation plan, authoritative facts file, final output word-count/required-term/start gates and downstream topology.
- Causal and semantic control/candidate final OutputContract strings are identical.
- Each matched pair receives the same input text, source version and preset set.
- DeepSeek's handoff is permitted only when the runtime reports the separate API message reasoning_content field. Ordinary assistant content and extracted think text are rejected as handoff sources.

The first 18-run pass is screening, not qualification. After review, the runner can repeat the entire completed/failed matched matrix by typing REPEAT; each cell's ReplicationIndex increments, and previous RunIds/paths remain in AttemptHistory. For interrupted cells, RESUME is a separate action; it creates fresh attempts and preserves any partial archive.

### 3. Strict benchmark output fit

The shared completion engine now supports an explicit RequireFullOutputBudget mode. Standalone benchmark requests and non-interactive benchmark pipeline stages enable it. After building the exact rendered chat messages, the engine queries the active KoboldCpp tokenizer/context and refuses dispatch if the unchanged requested max_tokens does not fit with the configured safety margin (or the minimum output allowance cannot fit).

The failure record includes prompt count, requested/available/applied output counts, context size, safety margin and GenerationDispatched=false. It does not shorten the prompt or silently reduce the benchmark output allowance. Normal interactive chat retains its previous automatic context budget behaviour.

### 4. Queue and recovery

- Standalone queue jobs record adaptive or legacy-minimum pacing policy.
- Pipeline campaign checkpoint: Launcher/State/PipelineBenchmarkCampaign_v0160.json.
- Each cell records scenario, condition, preset set, pipeline definition hash, source hash, resolved input hash, RunId, run archive path, attempt and replication index.
- Independent pipeline cell failures are preserved; later independent cells continue.
- Shared runtime owner/model-identity failure holds remaining cells.
- Cells left Running after process exit are recovered as Interrupted; a partial archive is matched by CampaignJobId. Requeue requires explicit RESUME.
- Completed/failed cells can be run again using explicit REPEAT; old run references remain in attempt history.
- No hot-swap occurs within an active generation. Model changes are handled by the existing runtime manager and safe stage boundaries.

## Windows validation and installer

Windows PowerShell 5.1 CI passed:
- Parser checks for changed runner/engine/diagnostic scripts.
- Campaign integration checks.
- Three-scenario matched-pipeline manifest checks, including source parity, final contract parity, exact DeepSeek trace source and 18/51 counts.
- Thermal policy behaviour checks, including interval bands, repeated-heavy increment, user minimum and no fabricated telemetry.
- Installer payload/package build and hash manifest checks.
- Installer preflight-only validation against the supported staged LocalAI workspace.

Installer package source:
AutomatedUploads/Tools/BenchmarkCampaignKit_v0.6/

The package installer:
- defaults to C:\LocalAI;
- accepts only known baseline file hashes or already-installed matching payload hashes;
- validates the 16-file payload manifest and PowerShell/JSON files;
- creates dated backups under Backups/LocalAI_BenchmarkCampaign_v0.6/<timestamp>/;
- installs through temporary files;
- runs the three diagnostics after installation;
- attempts to restore only the files it changed if a post-install diagnostic fails.

No project installation is performed by this PR. The user must extract the package to a temporary folder, run the BAT installer, and restart Start_LocalAI.bat.

## Scope not included in this installer

This release does **not** yet implement:
- the Qwen3.6 seven-request semantic pilot and 48-generation long comparison;
- the Qwen4 exact PLE-disk lifecycle, pilot or 48-generation comparison;
- the targeted 42–48 request legacy standalone campaign;
- the standalone campaign's pilot-approved independent lane/cell fallback runner.

Those remain in the campaign plan and must not be treated as implemented simply because the pipeline pilot has fallback for its own 18 cells. The three-scenario pipeline pilot can be run now after installation. The Qwen/legacy batches and their long-queue fallback still require their own integrated implementation before they are released as ready-to-run work.

## Source files added/updated

- LocalAI/Launcher/Engine/Compute/ThermalPacing.ps1
- LocalAI/Launcher/Engine/PipelineEngine.ps1
- LocalAI/Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1
- LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1
- LocalAI/Launcher/Modules/StandaloneBenchmarks/module.json
- LocalAI/Launcher/Modules/PipelineRunner/run.ps1
- Three diagnostic scripts under LocalAI/Launcher/Engine/Diagnostics/
- Six benchmark-only pipeline definitions under LocalAI/Config/Pipelines/
- LocalAI/Config/Benchmarks/Pipelines/Matched_MultiModel_Support_Pilot_v0160.json

Existing KoboldCpp/Runtime Manager files, generation profiles, model files, OMEN Gaming Hub, drivers, global power plan and E:\RAG are not changed.
