LocalAI Integrated Execution Campaign v0.5
=============================================

INSTALLATION
------------
1. Close Start_LocalAI.bat and exit the LocalAI module menu.
2. Extract the complete ZIP to a temporary folder. Do not extract it into C:\LocalAI.
3. Run Install_LocalAI_ExecutionCampaign_v0.5.bat.
4. The installer defaults to C:\LocalAI and checks all payload hashes, lengths,
   PowerShell 5.1 syntax, JSON, supported existing file hashes and dependencies.
5. It backs up only files that differ from the verified package under:
   Backups\LocalAI_ExecutionCampaign_v0.5\<timestamp>\
   Files already at the package SHA-256 are skipped without copying or backup.
6. It runs the v0.6 campaign, matched-pipeline, selected-preset and thermal
   diagnostics plus the integrated execution-campaign diagnostics.
7. Restart Start_LocalAI.bat.

COMPATIBILITY
-------------
- The exact recognized user-local Standalone Workbench v0.17.0 run.ps1/module.json
  pair is preserved byte-for-byte when both expected SHA-256 hashes match.
- Its existing ThermalCooldownGate/NightlyQualification path is not replaced.
  The v0.6 adaptive thermal pacing helper is not layered over that separate
  cooldown policy.
- The Pipeline Runner, selected-model configuration bridge and the new integrated
  Execution Campaign module are installed separately.
- Exact canonical Git blob baselines are checked after normalizing Windows CRLF
  checkout line endings; missing new-payload destinations are treated as additions.
- Any existing unknown or partially modified file is rejected before installation.
- On a post-install regression failure, the installer attempts to restore only
  files that it changed and verifies the current hash before rollback.

WHAT IS INSTALLED
-----------------
- The v0.6 matched three-scenario pipeline pilot (18 cells / 51 serial model-stage
  generations) and its checkpoint/repeat support.
- The integrated execution-campaign controller and versioned campaign manifest.
- Temporary per-scene KoboldCpp context switching. The installed generation profile
  is not edited; the Runtime Manager reloads and verifies the selected context.
- The Qwen3.6 RustingStrata lifecycle and visible API response evidence path.
- The independent Swift Qwen4 RustingStrata 1.8.9 PLE-disk lifecycle, with exact
  process ownership, explicit unload acknowledgement and exact PID stop checks.
- The existing Qwen35 runtime management and build/download utility scripts.
- Run evidence in Logs\Benchmarks\ExecutionCampaign, an append-only JSONL index,
  checkpointed queue state, versioned human review records and review packets.

CAMPAIGN SIZE AND RELEASE GATES
-------------------------------
Qwen pilots:
- Qwen3.6: 7 semantic pilot requests.
- Qwen4: exact model/runtime/PLE fingerprint plus 3 visible technical smoke
  requests, explicit unload and exact PID stop first; then 7 semantic pilot
  requests. Qwen4 remains held until its on-machine technical gate passes.

Full Qwen matrices:
- 4 scenes x (1 baseline + 3 compound presets) x 3 independent repetitions
  = 48 matrix cells per model.
- A completed pilot baseline can be reused as repetition 1 only when exact
  model/runtime/scene/prompt/context/output/preset/runner identity checks pass.
- Every one of the seven pilot outputs must be individually marked APPROVE before
  releasing that model's 48-cell matrix.
- The controller does not silently lower scene output limits to fit context.

Legacy and pipeline work:
- 42 legacy core requests: Gemma 18, Phi 15, Nemotron 6, DeepSeek trace 3.
- The six Nemotron one-factor follow-ups stay held until all six core outputs are
  reviewed, a repeatable N4 advantage is recorded, and the operator confirms release.
- Gemma/Phi semantic winner cross-validation stays held until the primary ladder
  is complete and each result is individually approved.
- Existing matched multi-model pipeline pilot: 18 cells, with 51 serial model
  stage generations for a full screening pass.

EXECUTION SAFEGUARDS
--------------------
- One generation at a time. Qwen/RustingStrata and KoboldCpp are mutually exclusive.
- Jobs checkpoint individually. A controller restart marks a running job
  Interrupted; it requires explicit RESUME. Prior attempts and evidence are retained.
- Each model/scene lane has a failure circuit breaker; unrelated lanes can continue.
- Run JSON and review JSON are append-only. Queue/checkpoint state is separate.
- Model, runtime, scene, prompt, profile, request and output identity is recorded.
- DeepSeek's trace-only lane accepts only the API message reasoning_content field.
- A temporary Windows processor maximum-performance ceiling of 80% is applied
  during sustained benchmark batches. This is not a watt/TDP cap. Exact prior AC/DC
  values are restored afterward; the global power plan is not permanently changed.
- Workload-aware transition pacing is recorded with sensor telemetry explicitly
  marked Unavailable_TimerFallback until a sensor source is separately qualified.
- No GPU temperatures, fan RPM or thermal telemetry are invented.
- The Qwen4 external PLE file is opened for read-only fingerprinting/use. It is not
  copied, moved, renamed, rewritten or deleted by this installer or lifecycle.
- GGUF files and model profiles are not replaced or rewritten by this installer.
- The controller does not promote model capability or presets automatically.

FIRST RUN
---------
After restarting LocalAI:
1. Open "Integrated Benchmark and Execution Campaign".
2. Choose option 1 to initialize/show the campaign status.
3. Run the Qwen3.6 seven-request pilot (option 2).
4. Review each of the seven outputs and record APPROVE/HOLD/REJECT.
5. Run the Qwen4 technical qualification (option 3) only when the exact two-shard
   Swift Qwen4 model, external PLE, and RustingStrata 1.8.9 runtime are in place.
6. Qwen4 option 4 remains blocked until technical qualification passed and explicit
   unload/stop succeeded. Review all pilot outputs before releasing full matrices.
7. The legacy core and matched pipeline pilot are separate menu operations.

EVIDENCE / ORCHESTRATOR HANDOFF
-------------------------------
The campaign writes:
- Queue/checkpoint: Launcher\State\ExecutionCampaign_v0.5.json
- Immutable run evidence: Logs\Benchmarks\ExecutionCampaign\<RunId>.json
- Append-only index: Logs\Benchmarks\ExecutionCampaign\RunIndex.jsonl
- Human review records: Logs\Benchmarks\ExecutionCampaign\Reviews\
- Exported review packets: Logs\Benchmarks\ExecutionCampaign\Reviews\CampaignReview_*.json

Use "Export campaign review packet" after a reviewable batch is complete. The
resulting JSON contains model/runtime identity, requests, visible output, reasoning
trace when exposed by the API, warnings and human review decisions for the
orchestrator to consume.

AUTOMATED INSTALLER LIFECYCLE TESTS
-----------------------------------
The Windows PowerShell 5.1 CI workflow installs the actual extracted package into
a disposable workspace checked out from the exact canonical main commit. It checks
first install, a second no-op install (including unchanged payload timestamps and
no extra backup directory), and an injected interruption followed by restoration
of the original payload file state.

The exact Standalone Workbench v0.17.0 decision and filtering functions are also
tested: both exact hashes are required, a partial pair fails closed, and preserve
mode removes only the runner and module manifest from the install set. The exact
user-local v0.17.0 bytes are not included in the repository; the repository's
version-labelled mirror is not treated as the exact target pair. Full preserve-only
end-to-end installation remains blocked until those exact two files are supplied.

IMPORTANT VALIDATION LIMIT
--------------------------
The GitHub Windows CI checks PowerShell syntax, package integrity, manifests,
diagnostic contracts and install preflight. It does not run Qwen models on your
OMEN. Qwen4 must pass its target-machine technical qualification before semantic
jobs are released. Neither model is labelled semantically qualified merely because
the installer passed.
