LocalAI Integrated Execution Campaign v0.5
=============================================

VALIDATION PACKAGE STATUS
-------------------------
This is an explicitly authorized validation package, not the final consolidated
LocalAI delivery. It combines the PM-accepted Phase 2.1, Phase 2.2, Phase 2.3
and Phase 3 source/CI changes with the Workbench v0.17.0 preservation safeguards
and the accepted Qwen3.6/Qwen4 source routes. Phase 4 menu decluttering and the
next benchmark batch remain deferred. A later consolidated package may supersede
this one.

The package has not been installed on the user's workstation. Package build,
preflight and lifecycle checks run only in GitHub CI disposable workspaces. They
do not start KoboldCpp, RustingStrata, models, inference, telemetry or queues.

The current user-controlled target-validation scope is separate. Do not start
unapproved Qwen semantic pilots, Qwen4 technical/semantic qualification, full
matrices, the 100-row nightly plan, or the next benchmark batch merely because
their accepted source routes are present. Target smoke checks, telemetry review
and any approved TaskScale/Sequential Drift queue execution remain under the
user's control and existing release gates.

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

PACKAGE REVISION
----------------
Validation package metadata: 0.5.0-validation.8.

COMPATIBILITY
-------------
- The exact recognized user-local Standalone Workbench v0.17.0 run.ps1/module.json
  pair is preserved byte-for-byte when both expected SHA-256 hashes match.
- Its existing ThermalCooldownGate/NightlyQualification path is not replaced.
  The v0.6 adaptive thermal pacing helper is not layered over that separate
  cooldown policy.
- The Pipeline Runner, selected-model configuration bridge and the new integrated
  Execution Campaign module are installed separately.
- The exact inventoried Qwen35Inference runner is recognized as an exact upgrade
  source. Its raw Git blob is b7a5b16d3eb20e2a233f761461332715329ffc95; raw SHA-256 is
  bed63d37a91b642ee320bfb7d26b1d4aaaff2a332cfc644f7b29efa280dc82b2; length is 48,614 bytes. The installer's existing CRLF-normalizing
  helper resolves that file to compatibility hash 0c222d3ae5af5adda98f5c108aeb03e0aac072c9, which is the single
  historical baseline accepted for this path. The package replaces it with the
  newer runner containing guarded Qwen3.6 cleanup and the separate Qwen4 route.
- Exact canonical Git blob baselines are checked after normalizing Windows CRLF
  checkout line endings; missing new-payload destinations are treated as additions.
- The exact accepted Phase 2.3 TaskScale ExecutionPolicy predecessor is recognized
  by normalized Git blob 9ab3af8a47211069efcd517b789bd996c28814e0. Its immutable
  fixture is pinned to commit 33e64c7f977efaa61a9c301a954614da1c122264, raw
  SHA-256 0d0360420840ed0e2d53b630104f5e867ee926bfe8a4ed69a405d007ffd14d86,
  and 675 bytes. The actual positive-upgrade and one-byte-tamper transactions
  use the exact Windows CRLF form (686 bytes) and verify the normalized Git blob.
  One-byte-modified variants remain unsupported and fail closed.
- Any existing unknown or partially modified file is rejected before installation.
- On a post-install regression failure, the installer attempts to restore only
  files that it changed and verifies the current hash before rollback.

HISTORICAL PREDECESSOR ACCEPTANCE
---------------------------------
The package recognizes only the three exact TaskScale scene predecessors from
accepted Phase 2.3 commit 33e64c7f977efaa61a9c301a954614da1c122264. Their
path-specific Git-blob baselines are backed by immutable CI fixtures. The two
existing thermal-pacing SHA-256 baselines are retained unchanged and their exact
source provenance is pinned to immutable commit
145f7d706d20f2610c8daa61c9680f8f32737eea. The workflow verifies raw Git blob,
SHA-256 and byte length for all five predecessor files. The actual-installer
lifecycle suite tests one combined positive upgrade and five separate one-byte-
tamper rejections. Each rejection must leave the complete disposable-workspace
path inventory and SHA-256 state unchanged. Other TaskScale scene variants and
unknown existing file versions remain unsupported and fail closed.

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

VALIDATION HANDOFF
-----------------
This package is supplied for a controlled validation cycle only. It does not
authorize installation or runtime activity by itself. The user decides whether
and when to install it after reviewing the package hash and this handoff.

When installation is separately approved:
1. Confirm the intended LocalAI workspace root (normally C:\\LocalAI).
2. Close the LocalAI launcher and stop any active inference/runtime through the
   existing owner-aware controls.
3. Extract the complete ZIP to a temporary folder outside C:\\LocalAI.
4. Run Install_LocalAI_ExecutionCampaign_v0.5.bat. It performs preflight before
   modifying files. A failed preflight is a stop; do not bypass it.
5. Review the payload count, hashes, preserved Workbench pair and backup
   location. If installation or post-copy diagnostics fail, the installer
   attempts to roll back only the files it changed.
6. Restart the launcher only after reviewing the installation report.

The package recognizes the three exact inventoried prior TaskScale v0.1.3 files,
the exact accepted Phase 2.3 TaskScale ExecutionPolicy predecessor, and the one
exact inventoried Qwen35Inference runner as upgrade sources. The policy predecessor
is pinned by raw Git blob/SHA-256/length and its installer's normalized compatibility
identity. One-byte-tampered policy and runner variants are rejected before apply.
It does not accept unknown variants. The Qwen35Inference legacy runner's single local
safety change (reusing an accepted Qwen3.6 technical smoke) is retained in the
newer package runner, alongside guarded startup cleanup and Qwen4 routing. The
exact Standalone Workbench v0.17.0 pair is preserved only when
both expected hashes match; a partial pair is rejected before apply.
Clean-install, upgrade, idempotence, preservation and rollback are exercised
against disposable CI workspaces, not the user's installation.

TARGET-SIDE BOUNDARY
--------------------
No target installation, menu operation, runtime startup, API request, model load,
smoke test, telemetry acquisition, queue dispatch or benchmark is included in
this package build. The current target validation work remains the separate
user-controlled scope. Do not infer that Qwen routes, campaign queues, full
matrices, Phase 4 or the next benchmark batch are released because their source
code is included.

The package includes:
- Task Scale and Sequential Drift v0.1.3 using the accepted RuntimeManager
  orchestration and shared workload-aware thermal pacing path.
- The accepted Qwen3.6 RustingStrata cleanup path and Qwen4 route.
- The integrated Execution Campaign v0.5 sources and existing safeguards.
- The exact Workbench v0.17.0 preserve-only installer handling.

See VALIDATION_PACKAGE_HANDOFF.txt for source ancestry, CI evidence and scope.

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


VALIDATION.8 HISTORICAL PREDECESSOR REGRESSION
---------------------------------------------
This revision adds one exact path-scoped SHA-256 compatibility identity for
Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1:
- Immutable provenance commit: 0e2882bc8e95bf1ad192ef18b41c02557b2d0b0f.
- Git blob: d3a92ebb667892de0437c2d51597a56192d48ea0.
- Exact Windows predecessor SHA-256:
  9f1dcecc67eab0d21faa76a39b3938ce1c08a35ec3e12c92f03ba22a3b7e73a9.
- Exact Windows predecessor length: 30,938 bytes.

The other six exact predecessor identities were already present in their
path-specific installer compatibility entries and are not duplicated. CI pins
the five PR #7 source files and the two ee71e65 Execution Campaign files,
preserves their immutable Git blobs, and deterministically derives and verifies
the exact Windows CRLF byte fixtures. The actual-installer lifecycle suite tests
one combined seven-file upgrade with byte-exact backups, plus seven independent
one-byte-tamper rejections that each verify the complete disposable workspace
path/SHA-256 inventory remains unchanged.

The production installer allowlist, global CRLF normalization, 56-entry payload
manifest and all unrelated compatibility baselines remain unchanged.
