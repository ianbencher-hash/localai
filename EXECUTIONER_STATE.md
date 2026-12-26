# Executioner State

Last updated: 2026-12-26 (after PM amendment and completed PR #10 CI)

This file is the Executioner-side continuity record for the LocalAI repository. It is intentionally separate from `PM_STATE.md`. Read `PM_STATE.md` for authoritative project/PM state when needed, but do not edit it from the Executioner role.

## Role and operating boundaries

- This conversation is the Executioner implementation tier.
- PM controls scope, authorization, priority, and acceptance.
- Preserve exact provenance: distinguish verified repository facts, test results, assumptions, and claims.
- Keep changes narrowly scoped to the current PM order.
- Do not merge PRs, install on the target machine, run inference/runtime/benchmarks/queues/presets, or touch `E:\\RAG` unless the PM explicitly authorizes it.
- CI success is not target-machine readiness.
- Do not modify `PM_STATE.md`; this file is Executioner-owned.

## Current task: Workbench v0.17.0 preserve-only installer regression

Controlling PM amendment: Issue #5 comment 8098955312:
https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098955312

Prior order: Issue #5 comment 8098385408:
https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098385408

The amendment authorizes PR #10 to resume and supplies the four missing fixture sources at immutable commit `c77ad4d450c90c1aee0bde65f6fdce3dfbdbd7ac`. It requires raw Git-blob extraction and verification, fixture-only staging in disposable workspaces, preserving canonical-main files, executing both actual installer transactions, leaving production installer logic and payload untouched, and stopping for PM review after exact-head CI. The actual transactions have now passed in CI. Phase One remains open pending PM review; this is not target-machine qualification.

### Relevant PR and branch state at last verified checkpoint

- PR #10: https://github.com/ianbencher-hash/localai/pull/10
- Feature branch: `workbench-v017-preserve-only-regression-v0.1`
- PR #10 head after completed test work: `5e7c421f187f6e30abb4954e206c1718923e72b6` (re-fetch live refs before relying on status)
- PR #10 stacked base: `qwen36-semantic-pilot-readiness-v0.1`
- Base SHA at last checkpoint: `64e15eebab04608872ad076198a9189541f9000f`
- PR #10 was open, unmerged, non-draft at last verification.
- Its diff contained only:
  - `.github/workflows/test-execution-campaign-v0.5.yml`
  - `Tests/InstallerLifecycle/Test-ExecutionCampaignInstallerLifecycle.ps1`
- No production installer, baseline, package payload, or production Workbench files were changed.
- PRs #7, #8, and #9 were open and unmerged at last verification. Re-fetch live state before relying on any of these statuses.

This continuity file is being added on a separate branch, `executioner-state-continuity`, based on the then-current PR #10 head. It is not intended to alter PR #10's test diff.

## Authentic Workbench v0.17.0 pair

Pinned source commit: `uploaderworkaround@8dc2dd4d38faecaee1ab1bc4836ce5dbe08cba35`

- `AutomatedUploads/Launcher/Modules/StandaloneBenchmarks/run.ps1`
  - SHA-256: `2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d`
  - Git blob: `a407879711c0019b28fa79eb25b0820b6845c693`
- `AutomatedUploads/Launcher/Modules/StandaloneBenchmarks/module.json`
  - SHA-256: `c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad`
  - Git blob: `c6a30cc7a43d9c602811b26ff336d4ed86aa3a4b`

Manifest identity: Id `standalone-model-benchmarks`, Name `Standalone Model Benchmark Workbench`, Version `0.17.0`, EntryPoint `run.ps1`, Enabled true, Order 22.

## Newly authorized disposable fixture dependencies

The PM amendment identifies these exact Git blobs:

| File | Git blob |
|---|---|
| `ThermalCooldownGate.ps1` | `5eae7cc9abaf16c81641aacefd96746194e85378` |
| `NightlyQualification.ps1` | `40083634eaccad1143dd9eb3650dd2328dd91f69` |
| `StandaloneBatchDisposition.ps1` | `9491591d1813b31ea12ee0157febaec3ac7ff5cf` |
| `NightlyExperimentPlan.json` | `630479163cbb3d5fc432bfb314a2b5522e82c6f9` |

Known intended destination paths in the disposable LocalAI workspace:

- `Launcher\\Engine\\Compute\\ThermalCooldownGate.ps1`
- `Launcher\\Engine\\Benchmarks\\NightlyQualification.ps1`
- `Launcher\\Engine\\Benchmarks\\StandaloneBatchDisposition.ps1`
- `Config\\Benchmarks\\Standalone\\NightlyExperimentPlan.json`

The Nightly plan's upload archive path is:
`AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/NightlyExperimentPlan.json`.
The archive prefix is upload storage only; the intended LocalAI path is the destination above.

The user clarified these files were uploaded after the earlier dependency search. Their absence in the earlier search was not an Executioner oversight. When asking for a missing uploaded file in future, include its presumed intended directory in the request to reduce back-and-forth.

## Previous CI results

- CI #118: run `51979647032`, prior head `027ec59d7829d917609153418663b8f68c156611`. Failed because Windows checkout line-ending normalization changed fixture bytes. Corrected by extracting raw Git blobs using `git cat-file blob`.
- CI #120: run `51979852148`, head `1fe46b62a1ef4135fa695111964483b28e3e5869`. Exact pair raw-byte SHA checks passed; earlier parse/build/preflight checks passed. Lifecycle suite stopped before invoking the installer because the canonical-main disposable fixture lacked `Launcher\\Engine\\Compute\\ThermalCooldownGate.ps1`. This was a fixture-completeness failure, not an installer transaction failure.
- The four-file fixture amendment was executed successfully. Exact raw-byte SHA-256 values are recorded below.

## Completed execution and acceptance evidence

PM's completion report is Issue #5 comment 8099175520:
https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8099175520

PR #10 final reported head: `5e7c421f187f6e30abb4954e206c1718923e72b6`, stacked on `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`. Exact changed files remain the workflow and lifecycle test only.

Pinned support fixture commit: `c77ad4d450c90c1aee0bde65f6fdce3dfbdbd7ac`.

| Disposable destination | Git blob | Raw-byte SHA-256 | Bytes |
|---|---|---|---:|
| `Launcher/Engine/Compute/ThermalCooldownGate.ps1` | `5eae7cc9abaf16c81641aacefd96746194e85378` | `07c24e2d8af53727e03e4b0f5623f4e036928b1f027ec3093182b7f780e5d513` | 3,992 |
| `Launcher/Engine/Benchmarks/NightlyQualification.ps1` | `40083634eaccad1143dd9eb3650dd2328dd91f69` | `df827f70d4d13f131c435a416ce66d90a0de68ef7450e3d3a51bc84d026e7f95` | 87,354 |
| `Launcher/Engine/Benchmarks/StandaloneBatchDisposition.ps1` | `9491591d1813b31ea12ee0157febaec3ac7ff5cf` | `078ce013db9cc528e406cd4c491ede3e9b5bbc1e5be20dd1adb942f654d23696` | 2,324 |
| `Config/Benchmarks/Standalone/NightlyExperimentPlan.json` | `630479163cbb3d5fc432bfb314a2b5522e82c6f9` | `365394493514efae89ec3eeb5a947811b2a5f4c15c4108a937660bc7c69fc67b` | 18,524 |

Exact-head Windows PowerShell 5.1 CI:
- Push run #124: `51983289164`, job `160724497979`, success.
- PR run #125: `51983293939`, job `160724515396`, success.
- Each lifecycle suite reported 345 assertions passed.

Positive actual installer transaction: apply mode, exit 0; all 41 non-protected payload files matched package SHA-256; authentic Workbench pair retained SHA-256, lengths, and `LastWriteTimeUtc`; neither protected file backed up; v0.17.0 identity and all expected support files retained in disposable workspace. Canonical-main Registry, Scenes, TemporaryProcessorCeiling, and StandaloneBenchmarkUtilities remained unchanged.

Negative actual installer transaction: exactly one runner byte altered; actual installer rejected before apply with exit 1; complete disposable workspace path/hash inventory unchanged.

Historical-upgrade, unknown-variant, clean-install, idempotence, and rollback tests passed. No production installer, baseline, package payload, manifest, Workbench production file, or canonical-main file changed. No target installation, runtime, inference, benchmark/queue release, E:\\RAG operation, or merge occurred.

## Current stop point

PR #10 remains open and unmerged at the PM-reported head above. Stop for PM review as ordered. Do not merge, do not declare Phase One closed, and do not perform target installation/runtime/inference/benchmark/queue work. Re-fetch live PR state before any future action.

## Continuity workflow for future turns

1. Read this `EXECUTIONER_STATE.md` first, then locate/read `PM_STATE.md` for authoritative PM context. Never edit `PM_STATE.md`.
2. Re-fetch the controlling Issue #5 order/amendments and live PR/branch/CI state before acting; the records here are checkpoints, not live truth.
3. After each materially relevant Executioner response, update this file on `executioner-state-continuity`, using the current fetched blob SHA. Verify the new commit/blob/content after writing.
4. Keep Executioner state separate from PM state and implementation PRs. Do not silently add continuity documentation to PR #10.
5. When a required uploaded file is missing, state its presumed intended destination path in the request so the user can locate it efficiently.
6. Preserve exact hashes, blob IDs, run IDs, and source paths. Label reports as verified, reported, inferred, or pending as appropriate.

Never write to `PM_STATE.md`.

## Last published checkpoint

Issue #5 comment 8098570709:
https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098570709

That checkpoint reported CI #120's pre-installer fixture failure and asked PM for provenance. It is superseded by the amendment comment 8098955312, which supplies the four exact blob identities and authorizes continuation.

## Update discipline

- Update this file on its own Executioner continuity branch/PR, not in `PM_STATE.md` and not by silently expanding the active implementation PR.
- Before every update, fetch the current file and use its live blob SHA for replacement.
- Record only durable or operationally relevant changes, including temporary blockers/results that a continuity session needs.
- Keep dated live status separate from stable role boundaries and rationale.
- After writing, re-fetch and verify the commit/blob and contents.


## Update discipline

- Update this file on its own Executioner continuity branch/PR, not in `PM_STATE.md` and not by silently expanding the active implementation PR.
- Before every update, fetch the current file and use its live blob SHA for replacement.
- Record operationally relevant temporary blockers and outcomes, not only permanent architecture.
- After writing, re-fetch and verify the commit/blob and contents.
