# Pipeline Runner SingleModelLaunchQualification Variant Review

**Date:** 2026-12-25  
**Disposition:** Reference-only candidate; not installed; not an approved replacement.  
**Source:** User-uploaded `run.ps1`  
**Declared header:** `LocalAI SingleModelLaunchQualification integration v0.1.0`  
**Original uploaded SHA-256:** `e6fadc70639ec515fd98edbada48e0bd16c2069610c77991dbf653dde3af2c25`  
**Original file size:** 98,895 bytes  
**Text dimensions:** 990 lines; 98,894 decoded characters  
**Line endings:** Mixed CRLF/LF; ASCII.

## Why this variant is worth retaining

The substantive addition is a bridge between the model-configuration selection state and Pipeline Runner.

At startup, `Get-ActiveContextAndProfile` reads `Launcher/State/SelectedModelConfiguration.json` and accepts it only when several identity checks agree:

- The selected model path matches the active model.
- The recorded model length and last-write timestamp match the actual model file.
- The selected launch-profile hash matches the active runtime state.
- The selected generation-profile path and SHA-256 match the resolved profile.
- For a manual preset sidecar, its own SHA-256, model identity, parent-profile hash, and preset ID are checked.

After those checks, the selected preset is reconstructed into a temporary in-memory copy of the generation profile and made its default. The implementation does not write the selected preset back into the generation-profile JSON. This is a useful provenance-preserving design: it connects the model picker to pipeline execution without silently mutating installed profile definitions.

The file also contains the existing pipeline-side RAG retrieval, deterministic calculation-plan/extraction, and output-contract/pass-gate paths. Those are not unique to this upload; the current v0.6 Pipeline Runner already contains these facilities.

There is an important scope boundary: the selected preset is injected as the active profile's in-memory default, but pipeline stages still resolve their explicit `GenerationPreset` values from their pipeline definitions. This is not a blanket override of every pipeline stage's preset. The selected task role likewise has no downstream effect.

## Incomplete part

The code reads `TaskRole` into `$selectedTaskRole` and returns it as `SelectedTaskRole`, but no later code consumes that returned property. There is no effective propagation of the chosen task role into stage selection, prompts, output contracts, or execution policy in this file. Treat task-role integration as incomplete.

## Compatibility and replacement warning

This file is not the current v0.6 Pipeline Runner.

The current staging runner at the v0.6 branch head is approximately 118 KB / 1,251 lines and includes the benchmark-campaign and thermal-pacing changes. The uploaded variant is approximately 99 KB / 990 lines and does not contain the following current capabilities:

- `Get-LocalAIThermalPacingDecision` integration.
- `Invoke-PipelineBenchmarkCampaign` and the matched support-model pilot.
- The benchmark-only strict output-budget preflight (`RequireFullOutputBudget`).
- The current campaign trace-source safeguards (`ReasoningSourceRequired`).

Replacing the current runner with the uploaded file would therefore discard newer functionality. The uploaded file's SHA-256 must not be added to the v0.6 installer's accepted-baseline list: that would incorrectly authorize overwriting a materially different, older runner.

## Recommended future integration

Port only the selected-configuration/preset bridge into the current Pipeline Runner as a separately reviewed change. Preserve its exact model, launch-profile, generation-profile, and sidecar provenance checks. Then complete task-role propagation explicitly, or remove the unused task-role field until that behavior is implemented.

Required validation before any integration:

1. Unit tests for valid selection, stale model identity, changed launch-profile hash, changed generation-profile hash, invalid/missing sidecar, and sidecar/profile mismatch.
2. Tests that confirm the selected preset is applied only in memory and that the on-disk profile remains byte-for-byte unchanged.
3. Tests that the selected preset is honored by the intended pipeline stages and does not leak into unrelated models or runs.
4. A defined task-role contract and tests, if task-role propagation is retained.
5. Windows PowerShell 5.1 parser and integration tests against the complete current runner, including all v0.6 campaign, strict-budget, and thermal-pacing diagnostics.

## Validation status

This review was a static inspection of the uploaded file and a content/capability comparison with the current v0.6 staging runner. The uploaded script was **not** executed, was **not** parser-tested under Windows PowerShell 5.1 in this review, and has **not** been installed. No project workspace file was changed by this review.

**Operational rule:** This record is documentation only. The uploaded variant is not an installer payload, not an active module, and not an approved replacement for `LocalAI/Launcher/Modules/PipelineRunner/run.ps1`.

## Follow-up integration disposition

**Follow-up date:** 2026-12-25  
**Implementation branch:** `benchmark-campaign-v0.6`  
**Staging PR:** https://github.com/ianbencher-hash/localai/pull/3

The original replacement warning remains correct: the uploaded 990-line runner must not replace the newer v0.6 Pipeline Runner. The useful selected-model configuration feature has now been ported separately into the current v0.6 codebase.

The port adds a dedicated `Launcher/Engine/SelectedModelConfiguration.ps1` helper and a Windows PowerShell regression diagnostic. When the saved selection passes model file identity, launch-profile hash, generation-profile path/hash and preset-source checks, the runner makes that preset the default in its ordinary single-request preset selector. The helper modifies a JSON-cloned in-memory profile only; installed generation-profile files are not written.

Scope is deliberately limited:
- Explicit pipeline-stage `GenerationPreset` values remain authoritative and are not overridden.
- The bridge does not turn the selected preset into a global pipeline sampler.
- The legacy `TaskRole` value is not wired into execution because no tested task-role contract exists.

The installer now accepts the exact uploaded SHA-256 recorded at the top of this review as a supported **upgrade source only**. It installs the newer v0.6 runner with campaign, thermal-pacing, strict-budget and reasoning-source safeguards plus the new bridge. This is not approval to install the uploaded runner itself and does not authorize arbitrary modified runner hashes.

**Validation recorded:** GitHub Actions push run `51749756058` completed successfully, including Windows PowerShell 5.1 parsing, campaign diagnostics, matched-pipeline diagnostics, the new selected-preset integration tests, thermal diagnostics, installer ZIP creation and staging preflight. The separate pull-request event run for the clean-base install/idempotency test was still queued at the time of this addendum; do not treat clean-baseline upgrade validation as passed until that run completes successfully.

The implementation changes are in the staging PR and have not been merged or installed into the user's local workspace.
