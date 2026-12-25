# LocalAI Benchmark Campaign Implementation Handoff v0.6

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Feature branch: benchmark-campaign-v0.6  
Staging PR: https://github.com/ianbencher-hash/localai/pull/3  
Campaign identifier: Matched_MultiModel_Support_Pilot_v0160

## What this release implements

This release delivers workload-aware thermal pacing, the first matched multi-model pipeline screening campaign and a verified bridge from the model-configuration picker to single-request preset defaults.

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

On the v0.6 baseline Standalone Workbench, new queue jobs created through either the single-job or bulk queue builder use adaptive pacing. Existing queued jobs are migrated as LegacyFixedMinimum; their recorded idle duration remains an additional minimum and is not silently rewritten. Failed/aborted standalone attempts use elapsed attempt time only when generation token metrics are unavailable, clearly labeled as a proxy.

A separately supplied user-local Standalone Workbench v0.17.0 variant has its own NightlyQualification, StandaloneBatchDisposition and ThermalCooldownGate subsystems. The installer recognizes only the exact matching runner/module SHA-256 pair, checks that its registry, scenes, nightly plan and required engines exist, and preserves both files unchanged. It deliberately does not layer the v0.6 WorkloadAwareThermalPacing helper over that runner's separate cooldown gate. Pipeline benchmark stages continue to use the v0.6 pacing engine. Ordinary interactive pipeline runs do not get extra waits from this release. The temporary Windows processor maximum-performance ceiling and exact prior AC/DC restoration remain separate from the thermal wait.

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

### 4. Selected-model configuration preset bridge

The runner now consumes `Launcher/State/SelectedModelConfiguration.json` through a separate engine helper. A selected preset becomes the default in the single-request preset selector only when all checks pass:

- Active model path, file length and last-write timestamp match.
- The selected launch-profile SHA-256 matches the active runtime state.
- The selected generation-profile path and SHA-256 match the profile resolved for the active model.
- A manual preset sidecar matches its recorded SHA-256, model identity, parent-profile hash and preset ID.

The helper clones the resolved profile in memory, replaces/adds the chosen preset in that clone, and validates it with the engine's existing sampler validator. It does not write to the installed generation-profile JSON. Invalid or stale selections are ignored and the runner falls back to the original profile default.

The scope is deliberately narrow. This gives the model-configuration picker a useful handoff into single-request testing, but pipeline stages that explicitly declare `GenerationPreset` retain their stage-specific choices. The selected preset is not a hidden global override. The old `TaskRole` field is not consumed because no tested task-role execution contract exists.

A separate Windows PowerShell diagnostic exercises valid profile and sidecar selections, stale model/launch/profile identities, missing or changed sidecars, unconfigured presets, invalid sampler values and non-mutation of the installed profile. The installer includes the helper and diagnostic. The exact prior user-provided Pipeline Runner SHA-256 is accepted as an upgrade source because the replacement carries both the bridge and newer v0.6 functionality; arbitrary modified runner files remain rejected.

The installer also recognizes the exact user-local Standalone Workbench v0.17.0 pair, but its policy is preservation rather than replacement. The pair is identified by runner SHA-256 `2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d` and module SHA-256 `c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad`. Only when both match does the installer skip those two payload entries. It first requires the nightly plan, scene registry, NightlyQualification, StandaloneBatchDisposition, ThermalCooldownGate and processor-ceiling dependencies. A partial/mixed pair or missing dependency aborts before any files are changed.

### 5. Queue and recovery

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
- Selected-model preset integration tests for profile and sidecar selections, stale identity rejection, sampler validation and profile non-mutation.
- Installer payload/package build and hash manifest checks.
- Installer preflight-only validation against the supported staged LocalAI workspace.

Installer package source:
AutomatedUploads/Tools/BenchmarkCampaignKit_v0.6/

The package installer:
- defaults to C:\LocalAI;
- accepts known baseline hashes plus two narrowly identified user variants: one upgradeable Pipeline Runner variant and one paired Standalone Workbench v0.17.0 variant that is preserved rather than replaced;
- validates the 18-file payload manifest and PowerShell/JSON files;
- creates dated backups under Backups/LocalAI_BenchmarkCampaign_v0.6/<timestamp>/;
- installs through temporary files;
- runs the four diagnostics after installation;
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
- LocalAI/Launcher/Engine/SelectedModelConfiguration.ps1
- LocalAI/Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1
- LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1
- LocalAI/Launcher/Modules/StandaloneBenchmarks/module.json
- LocalAI/Launcher/Modules/PipelineRunner/run.ps1
- Four diagnostic scripts under LocalAI/Launcher/Engine/Diagnostics/, including selected-model preset integration coverage
- Six benchmark-only pipeline definitions under LocalAI/Config/Pipelines/
- LocalAI/Config/Benchmarks/Pipelines/Matched_MultiModel_Support_Pilot_v0160.json

Existing KoboldCpp/Runtime Manager files, generation profiles, model files, OMEN Gaming Hub, drivers, global power plan and E:\RAG are not changed.
