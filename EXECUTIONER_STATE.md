# Executioner State

Last updated: 2026-12-26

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

The amendment authorizes PR #10 to resume. It explicitly requires exact Git-blob extraction and verification, staging four support dependencies only in disposable test workspaces, preserving canonical-main files, executing both actual installer transactions, leaving production installer logic and payload untouched, and stopping for PM review after exact-head CI. This is permission to complete the test, not a pass declaration. Phase One remains open.

### Relevant PR and branch state at last verified checkpoint

- PR #10: https://github.com/ianbencher-hash/localai/pull/10
- Feature branch: `workbench-v017-preserve-only-regression-v0.1`
- PR #10 head at last checkpoint: `1fe46b62a1ef4135fa695111964483b28e3e5869`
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
- The four-file fixture amendment now addresses the identified missing support files. Re-run from the amended order and verify all four exact blobs before staging.

## Required next execution steps

1. Re-fetch live PR #8 head and PR #10 state; confirm the amendment is still controlling and branch ancestry is unchanged.
2. Extract the original four dependency Git blobs from their authorized source refs using raw Git object bytes; verify each exact blob ID before writing any file.
3. Also re-verify the authentic v0.17.0 pair's pinned commit, Git blob IDs, and SHA-256 values.
4. Stage the four dependencies only into disposable positive and negative test workspaces at the intended LocalAI paths. Do not alter canonical-main source files or production payload.
5. Run the actual extracted Execution Campaign v0.5 installer in apply mode for the positive transaction. Verify all 41 of 43 package payload files against package hashes, while the authentic Workbench pair remains byte-identical, same lengths and LastWriteTimeUtc, is not backed up/replaced, and its module folder, v0.17.0 identity, cooldown/nightly dependencies and files remain intact.
6. Run the negative transaction in a separate disposable workspace: seed the authentic pair, alter one byte in exactly one member, inventory all workspace file paths and hashes before/after, and require installer rejection before apply with the complete inventory unchanged.
7. Retain historical-upgrade, unknown-variant, clean-install, idempotence, and rollback tests.
8. If the actual installer fails a transaction, stop and report. Do not change production installer logic.
9. Run exact-head Windows PowerShell 5.1 CI. Open no new implementation PR and do not merge. Stop for PM review after exact-head CI success.
10. Keep this file current after materially relevant Executioner responses. Never write to `PM_STATE.md`.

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
