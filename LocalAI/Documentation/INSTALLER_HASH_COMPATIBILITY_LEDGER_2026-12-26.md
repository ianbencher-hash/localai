# Installer hash compatibility ledger — 2026-12-26

## Scope

This record documents the exact pre-existing LocalAI file variants that were identified during the 2026-12-26 compatibility repair for `LocalAI_ExecutionCampaign_v0.5`.

The installer deliberately uses path-scoped SHA-256 checks. The entries below recognize specific, provenance-checked file snapshots already present in the user's workspace or in previously delivered packages. They do **not** disable hash validation, accept arbitrary edits, or authorize wildcard matching.

## Newly documented local-file snapshots

The following six hashes came from the read-only compatibility collector uploaded to the repository under `AutomatedUploads/Data/upload/SourceFiles/`. Its source manifest recorded the byte lengths and SHA-256 values. The file bytes were checked against those values, and their Git blob identities were cross-checked against the repository source tree. The collector was committed as `feb5297516981b84e24899e36e651231f989514f`.

| Workspace-relative path | Size (bytes) | SHA-256 |
|---|---:|---|
| `Launcher/Engine/PipelineEngine.ps1` | 67,449 | `7aa79d8f297a5fa32d7dfcddcfbd5715cfece8e4f24620c62e17283588850461` |
| `Launcher/Engine/Diagnostics/Test-MatchedPipelinePilot.ps1` | 7,682 | `bb3d835ad99ae121c0bef577b21df474287043792739d232a589e3ffdf2910fd` |
| `Launcher/Modules/RuntimeManager/run.ps1` | 44,549 | `de35bf364a1714818661174f34e8b4be4cb6ffb74989c5a664626cf2790ff967` |
| `Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt` | 36,707 | `5c16b11f592ff9cb11a89919aab2615e735e3b533537117950ba7a81f62a6abb` |
| `Launcher/Modules/KoboldCpp/run.ps1` | 30,719 | `c6aa79e6c0b90b595f4947762c5dadad1bba81b750b935d9f8c076e46efbfc96` |
| `Launcher/Modules/PipelineRunner/run.ps1` | 122,258 | `b21495e218735f8440682bf4c19ee44411565ddffb06dc12f25cff4e9d7d1f5b` |

A seventh compatibility entry was identified separately:

| Workspace-relative path | Size (bytes) | SHA-256 | Provenance |
|---|---:|---|---|
| `Launcher/Engine/Diagnostics/Test-BenchmarkCampaignV0160.ps1` | 11,666 | `d971e96acffc25d5b97a4c0b71c7b8ef787517ff621ad8f2152da0b3de3c6c3f` | Exact file extracted from the previously delivered `LocalAI_BenchmarkMenu_v0.7_install.zip`; its Git blob SHA-1, `596e006281faff1059624eba04e3dae3f25ba3d0`, matched the repository source file. |

The v0.7 diagnostic hash was added to the installer baseline on 2026-12-26. The change is recorded by commit `d72d88119d66ff9fb80134123c4ea8d6ff20ab20`. The installer continues to recognize the earlier v0.6 diagnostic snapshot `ebc3e9e9b49a88a555d8ce50bd3cff70d60a51fe174d203800a7b3967021fea3`; the current package's own payload hash is checked separately through its update manifest.

## Protected Standalone Workbench v0.17.0 pair

The installer has a separate exact-pair preservation check for the user-local Workbench v0.17.0 files:

| Workspace-relative path | Required SHA-256 for exact-pair recognition |
|---|---|
| `Launcher/Modules/StandaloneBenchmarks/run.ps1` | `2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d` |
| `Launcher/Modules/StandaloneBenchmarks/module.json` | `c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad` |

These two fingerprints form one protected pair. Both must match before preserve mode is selected; a partial match is rejected. They are preservation fingerprints, not additional general-purpose compatibility alternatives. The pair is intended to remain byte-for-byte unchanged, including its existing cooldown/nightly behavior.

## Why these mismatches occurred

The earlier installer errors said that files already in the workspace had hashes outside the installer's then-current per-path baseline. The exact files were not unexplained or newly corrupted variants: six matched the read-only local collector, and the seventh matched a previously delivered v0.7 package and its repository source. The immediate cause was an incomplete compatibility record in the installer, not evidence that GitHub had rewritten the files.

A GitHub service-load issue or the execution chat's truncation may have contributed to workflow interruptions, but neither is established as the cause of these hash mismatches. A SHA-256 mismatch only establishes that the target bytes differ from the set currently accepted for that path. Here, the historical package/collector evidence explains those differences.

## Follow-up installer result — separate from hash compatibility

In the subsequent user-machine run, the installer proceeded through the listed file installations, detected the exact v0.17.0 pair, and passed the pair-preservation and cooldown/nightly-marker checks. It then failed this separate diagnostic:

`v0.6 adaptive pacing is not layered over the v0.17.0 cooldown gate`

The diagnostic implements that assertion using raw text checks for the presence of `Get-LocalAIThermalPacingDecision` and `Wait-StandalonePostRunCooldown`. The failed assertion means one or both strings were found in the exact runner that the pair detector had just recognized. That text-only result does not by itself prove that adaptive pacing is actively layered into the v0.17.0 execution path; it may be an over-broad marker assertion. This is a separate diagnostic/behavior question and must not be “fixed” by adding more hashes or weakening file-integrity checks.

The installer reported that it was attempting rollback of only the files changed by that attempt. The supplied console excerpt does not include the final rollback verification, so the post-failure workspace state remains unconfirmed from that excerpt.

## Rules for future compatibility additions

1. Identify the exact workspace-relative path and reported SHA-256. Never add a hash without its path.
2. Find the exact source snapshot in a prior package, a read-only collection, or a verified repository commit.
3. Confirm byte length and SHA-256 against the extracted or collected bytes. Where applicable, cross-check the Git blob identity separately; Git object IDs are not SHA-256 file hashes.
4. Add the fingerprint only to that path's compatibility list, with a source comment. Do not add a global “accept unknown” switch or disable fail-closed behavior.
5. Keep protected-pair detection separate from ordinary old-file compatibility. Paired files must be recognized together.
6. Run the exact installer and diagnostics under Windows PowerShell 5.1, then verify the final ZIP's manifest, inventory and hashes.
7. Record any post-install regression failure separately from package hash validation, and include the rollback verification result.

## Validation reference

GitHub Actions run `51884242817` (run #95) completed successfully for the installer source at commit `d72d88119d66ff9fb80134123c4ea8d6ff20ab20`. That CI result covered the Windows PowerShell 5.1 installer/lifecycle and the configured static/runtime diagnostics. It did not execute the user's local v0.17.0 runner on the OMEN; the later user-machine result above is separate evidence.
