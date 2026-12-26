LocalAI Benchmark Campaign v0.6
==================================

INSTALL
-------
1. Close Start_LocalAI.bat and exit the LocalAI module menu.
2. Extract the complete ZIP into a temporary folder, not into C:\LocalAI.
3. Run Install_LocalAI_BenchmarkCampaign_v0.6.bat.
4. The installer defaults to C:\LocalAI. It checks the supported baseline version,
   every payload length and SHA-256, PowerShell syntax, JSON files and backups.
5. It installs the update and runs the integration, matched-pipeline and thermal
   pacing diagnostics. If a post-install check fails, it attempts to roll back only
   the files it changed.
6. Restart Start_LocalAI.bat.

WHAT THIS RELEASE ADDS
----------------------
- Adaptive transition intervals after standalone model benchmark jobs:
  5 seconds after light work, 12 after moderate, 25 after heavy and 38 after very
  heavy generations. Repeated heavy runs add bounded transition time.
- New queues ask for an optional additional minimum interval. Blank or zero uses
  workload-adaptive timing. Existing saved queue jobs retain their stored idle
  interval as a minimum; their queue history is not rewritten.
- Failed/aborted attempts also receive a bounded transition interval based on
  elapsed attempt duration when generation token data is unavailable.
- Telemetry is explicitly marked Unavailable_TimerFallback until the laptop's
  sensor source has been separately mapped and qualified. No temperature values
  are fabricated and no fans, BIOS, OMEN Gaming Hub or power plan are controlled.
- Pipeline benchmark stages use the same adaptive transition policy. Ordinary
  interactive pipeline runs do not receive added waits.
- Three matched scenario pairs, each under installed-baseline, conservative and
  exploratory sampler sets: 18 pipeline jobs and 51 serial model-stage generations.
- Campaign-only definitions stay out of the ordinary pipeline selection menu.
  The Pipeline Runner module offers option 12 to run or resume the matched pilot.
- Each pipeline run stores a campaign ID, cell ID, preset set and condition role.
  The campaign state saves input/source/pipeline hashes, RunIds, run paths and
  attempts. Independent failed cells do not cancel the other cells; a shared
  runtime ownership/identity failure holds the remaining jobs.
- An interrupted cell is matched to its partial pipeline archive by CampaignJobId.
  It is not rerun automatically. Type RESUME in option 12 to requeue interrupted
  cells with a fresh attempt while preserving the previous partial record.
- DeepSeek's causal handoff accepts only the API message reasoning_content field.
  Ordinary assistant content and extracted think blocks do not qualify.
- Strict benchmark output fit uses the exact rendered chat messages and active KoboldCpp
  tokenizer/context. If prompt + unchanged requested max_tokens + safety margin do not fit,
  the generation request is refused before dispatch. Ordinary interactive chat retains its
  previous automatic output-budget behaviour.
- After a completed first pass, select Pipeline Runner option 12 again and type REPEAT
  to create another matched replication of completed/failed cells. The replication index
  advances and prior RunIds/output paths remain in each cell's AttemptHistory.
- Type RESUME only for cells interrupted by a process exit/crash. It creates fresh attempts
  and preserves the prior partial pipeline archive.
- Existing installed generation profile IDs and numeric values are unchanged.
- The exact user-local Standalone Workbench v0.17.0 runner/module pair is recognized
  as a separate compatible starting variant. When both exact SHA-256 values match,
  the installer verifies its NightlyQualification, StandaloneBatchDisposition,
  ThermalCooldownGate, registry, scenes and nightly-plan dependencies, then leaves
  both files unchanged. It does not downgrade that later runner to the v0.6 baseline.
- The preserved v0.17.0 runner keeps its existing ThermalCooldownGate policy. The
  v0.6 workload-aware pacing helper is not layered on top of that separate cooldown
  engine; pipeline benchmark stages use the v0.6 pacing engine as usual.
- The Pipeline Runner reads the model picker's SelectedModelConfiguration.json and,
  when every identity/hash check passes, makes its selected preset the default in
  the single-request preset selector. Manual sidecar presets are checked against
  their own SHA-256, active model file and parent generation-profile hash.
- The selected preset is applied to a temporary in-memory profile copy. Installed
  generation-profile files are never rewritten. Pipeline stages that explicitly
  name GenerationPreset keep their declared stage-specific preset; this bridge does
  not silently override pipeline roles. The legacy TaskRole field is intentionally
  not consumed because no task-role execution contract has been implemented.

FIRST RUN
---------
After restart, run the Pipeline Runner module and select option 12.
The runner shows 18 matched pipeline jobs. Type RUN to execute pending jobs.
The three sampler sets are applied as temporary request-level values. They do not
change the installed model profiles or historical pipeline preset definitions.

A full screening pass contains:
- Kestrel: 3 preset sets x direct Gemma control / Phi-Phi specialist candidate.
- Causal evidence: 3 preset sets x direct Gemma / DeepSeek reasoning_content -> Gemma.
- Semantic claims: 3 preset sets x direct Gemma / Phi evidence map -> Gemma.

Review the stage-level logs and final outputs before advancing any route to three
fresh matched repetitions. The first pass is screening, not qualification.

THERMAL POLICY LIMITS
---------------------
The intervals are bounded transitions, not a target-temperature cooldown. They
are based on generation duration and weighted token work; validated sensor data is
not available in this package. The intent is to avoid a long deep idle after a
small request and avoid immediately stacking heavy requests. Do not interpret the
interval as measured temperature recovery or as a watt/TDP limit.

SAFETY / COMPATIBILITY
----------------------
- Does not modify KoboldCpp, Runtime Manager, launcher model profiles, model files,
  E:\RAG, drivers, global PATH, global power plan, OMEN Gaming Hub or BIOS/fan settings.
- Uses one model generation at a time.
- Does not automatically retry a failed pipeline cell.
- Existing standalone queue jobs retain their configured idle as a minimum.
- The installer only accepts the named standalone/pipeline baseline hashes or an
  already-installed matching file. It refuses unknown modified files.
- One exact prior SingleModelLaunchQualification Pipeline Runner variant is accepted
  as an upgrade source. The replacement includes the v0.6 campaign and safeguards.
- One exact Standalone Workbench v0.17.0 runner/module pair is accepted only as a
  matched pair and is preserved, not replaced. Its required nightly/cooldown
  dependencies must already exist. These two exceptions do not authorize arbitrary
  modified runner or module files.


STRICT OUTPUT FIT
-----------------
The controlled benchmark requests use the exact rendered chat messages and active
KoboldCpp tokenizer/context. If the requested full max_tokens plus safety reserve
does not fit, the request is rejected before generation. The benchmark output
allowance is not silently reduced and the prompt is not truncated. Ordinary chat
continues to use the prior flexible context manager.

MATCHED PIPELINE REPLICATION
----------------------------
After the first 18-cell screen completes, reopen Pipeline Runner option 12.
Type REPEAT when asked to run another independent matched replication. This
requeues the completed/failed cells under the same input, pipeline definitions and
preset sets, increments ReplicationIndex, and preserves every earlier RunId and
archive path in AttemptHistory. Repeat again for a third independent result.

Use RESUME only when the previous campaign process was interrupted. RESUME recovers
the partial archive reference if present and starts a fresh attempt; it is not a
routine semantic replication. Shared runtime/identity holds block REPEAT until a
new versioned campaign is created after the ownership issue is resolved.
