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

The first user-machine attempt passed hash validation, detected the exact v0.17.0 pair, and passed the pair-preservation and cooldown/nightly-marker checks. It failed a separate diagnostic:

`v0.6 adaptive pacing is not layered over the v0.17.0 cooldown gate`

Inspection of the exact protected runner (SHA-256 `2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d`) established the cause. It defines and calls `Wait-StandalonePostRunCooldown` as part of its own saved cooldown workflow and calls `Get-LocalAIThermalCooldownDecision` from the cooldown engine. The v0.6 helper `Get-LocalAIThermalPacingDecision` is not called. The old diagnostic incorrectly treated the expected legacy `Wait-StandalonePostRunCooldown` function name as proof of a v0.6 adaptive overlay.

**Correction:** The diagnostic now parses the runner with the PowerShell AST. It checks that the legacy cooldown function is defined and called, that the legacy cooldown-decision helper is called, and that the adaptive pacing command is not called. Comments containing a helper name do not count as executable calls. The v0.17.0 runner itself remains unchanged and byte-for-byte protected.

The installer now accepts the exact previous v2 diagnostic payload hash `8f43340ef394c0758f9178deb9b3ca8ab9a70f799ac82be5dbd6e898c94d8987` as a path-scoped compatibility baseline while replacing it with the corrected diagnostic.

**Verification:** GitHub Actions run #100 (`51885242401`) completed successfully at commit `a5f8895512a927aa8a4ef07bdcec0810f4898624`. Windows PowerShell 5.1 parsed the scripts, the campaign/pipeline/thermal diagnostics passed, the AST regression fixtures verified both legacy and adaptive command paths, and the installer lifecycle suite passed clean install, idempotent second install, and rollback-after-interruption. The resulting 43-file payload matched its manifest with no hash/length failures. The corrected packaged diagnostic SHA-256 is `b9b3de2109fe22a07ade8d9413d43a059d5afcd1af6296cb0ab91ea0963d39bd`.

The user-machine installer has **not** yet been rerun with this corrected package. The previous console excerpt ended after rollback was attempted and did not include final rollback verification; do not claim that the earlier attempt's final target state was independently confirmed.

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


## Local Execution Campaign source pair — historical provenance identified (2026-12-26)

The user supplied `LocalAI-Blocked-Source-Files.zip` containing the current files from `C:\LocalAI`. Their provenance is resolved: both files exactly match the same historical repository tree at commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`. PM approved adding these exact Git blob identities to the two path-specific installer compatibility arrays. The source correction and historical/negative lifecycle tests were validated by Windows PowerShell 5.1 run [#116](https://github.com/ianbencher-hash/localai/actions/runs/51960517907), which completed successfully with 244 lifecycle assertions on executable/test/workflow head `89e7873abf1674c20df976b6f0329fd51e1074a7`. Subsequent changes to this ledger, the incident report and the failure catalog are documentation-only.

| Workspace-relative path | Size | Local SHA-256 | Git blob SHA-1 after CRLF normalization | PR #8 head Git blob SHA-1 | Exact historical tree match |
|---|---:|---|---|---|---|
| `Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` | 211,053 bytes | `bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5` | `281487d1d0374e0b439e5598e30d6d43a5097a08` | `08d5736e3e25530adc030a01ae0b34806af7bcf4` | `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08` |
| `Launcher/Modules/ExecutionCampaign/run.ps1` | 12,741 bytes | `a28abfd5a12c41a031f7011d3e7b2b8494bd5432a4266ea8def449e7dfcf1b34` | `bcf1a9686f44297115ffc21aeb8acce434a19071` | `0c2c75f90efc87261d94c8e5a5f4aef262897d4f` | Same commit |

Both files were independently fetched at commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08` and their Git blob IDs matched the supplied bytes exactly. This establishes that they formed one internally consistent historical pair.

The later changes are narrow and identifiable:
- `b4e0d8465ad98081f15e98b5c77e670978eab69d` ("Load shared JSON utility before processor ceiling engine") adds the four missing JSON utility import/validation lines to the engine.
- `32f6331d79a98cf460cd8bbecd19c4912506c4f3` ("Decouple legacy core dispatch from Qwen pilot review") removes the Qwen3.6 pilot-approval prerequisite from legacy option 9.

The current PR #8 payload contains those two later approved changes. The old local pair therefore predates those changes; the differences are not explained by CRLF conversion. The local files themselves are not evidence of truncation.

The `execution-campaign-v0.5-integrated` branch head was also checked: its corresponding blob identities are `1a728e1dff5860b158c40236b1d8120e1792c7` and `f90ba5e1b778c37bd8797bcf299b0ce0f8fba5b1`. Neither matches the supplied pair.

**PM decision:** Approved in [PR #8 comment 8094851807](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8094851807). The installer source adds only these exact historical Git blob IDs to the corresponding path-specific arrays. The lifecycle regression checks out the exact `ee71e65` source pair, stages it in a disposable canonical-main workspace, and verifies package-hash replacement. A separate unknown-variant test proves rejection with all disposable workspace file paths and SHA-256 values unchanged. Run #116 completed successfully; its lifecycle suite reported 244 passing assertions. The published installer artifact is `LocalAI_ExecutionCampaign_v0.5` (ID `17916582864`, SHA-256 `b0fcee024be105fcc2774d8221a6b3a461b807240e82c6b75addc7be623e62cf`). PM approval and CI success do not authorize local installation, whole-directory replacement, or PR merge.

The operator's estimate of roughly 10–20 interrupted/truncated chats remains a hypothesis about the wider development/handoff history. The repository history does contain explicit truncation/orphan-fragment repairs in the same engine, but the two supplied files specifically are clean historical source versions. See [Execution Campaign source-provenance incident](EXECUTION_CAMPAIGN_SOURCE_PROVENANCE_INCIDENT_2026-12-26.md) for the full evidence and recovery recommendation.
