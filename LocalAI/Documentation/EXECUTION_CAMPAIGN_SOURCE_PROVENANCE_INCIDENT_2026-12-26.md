# Execution Campaign workspace source-provenance incident — 2026-12-26

**Status: PM-APPROVED AND CI-VALIDATED — exact historical provenance, path-scoped compatibility, and historical/negative installer lifecycle regressions passed Windows PowerShell 5.1 run #116 (244 lifecycle assertions). Target installation and merge remain unauthorized.**  
**Affected package:** `LocalAI_ExecutionCampaign_v0.5`  
**Affected workspace paths:**
- `Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1`
- `Launcher/Modules/ExecutionCampaign/run.ps1`

## Executive summary

The v0.5 installer has been run twice against the user's existing `C:\LocalAI` workspace. Both attempts stopped during the pre-apply compatibility gate and explicitly reported:

> Unsupported workspace file version(s). No files have been modified.

The second attempt used the corrected package, which now recognises the exact Execution Campaign source revisions on PR #8. It still rejected the two files in the user's workspace. The attached archive `LocalAI-Blocked-Source-Files.zip` supplied the exact bytes from those paths. Their SHA-256 values and Git blob identities were independently recalculated.

**Finding:** the local files are content-distinct from the current PR #8 payload, but their exact historical provenance has now been established: both are present together in the Git tree at commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`. They are the exact pre-fix source pair from that repository snapshot.

This also exposed an inadequate earlier regression: it staged the package's own source files into a disposable workspace before running the installer. That proved that the installer accepted the package's current files; it did not prove acceptance or safe reconciliation of the two actual user-local files.

The operator's working hypothesis is that the wider workspace may contain accumulated work from roughly 10–20 interrupted or truncated chat sessions. Repository history confirms repeated truncation/orphan-fragment repairs in the same engine. However, these **two supplied files specifically** are exact matches to one clean historical repository tree, not evidence of truncation. The wider hypothesis remains unverified for other files.

## Exact evidence from the supplied workspace files

The user supplied `LocalAI-Blocked-Source-Files.zip`, containing the two files copied from the paths above. The following values were calculated directly from the extracted bytes.

| Workspace-relative path | Size | Lines | Local SHA-256 | Local Git blob SHA-1 after CRLF normalization |
|---|---:|---:|---|---|
| `Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` | 211,053 bytes | 2,369 | `bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5` | `281487d1d0374e0b439e5598e30d6d43a5097a08` |
| `Launcher/Modules/ExecutionCampaign/run.ps1` | 12,741 bytes | 181 | `a28abfd5a12c41a031f7011d3e7b2b8494bd5432a4266ea8def449e7dfcf1b34` | `bcf1a9686f44297115ffc21aeb8acce434a19071` |

Both files are ASCII, have no UTF-8 BOM, and contain CRLF line endings throughout. The Git blob SHA-1 values above were calculated using the same normalization implemented by the installer's `Get-GitBlobSha1`: decode as UTF-8, replace CRLF pairs with LF, re-encode UTF-8, prepend the Git `blob <length>\0` header, then hash with SHA-1.

The normalized Git blob identities therefore distinguish these files from source revisions independently of Windows checkout line endings. A CRLF-only explanation is ruled out.

A structural inventory found 101 uniquely named function declarations in the local engine and 8 in the local module runner. No duplicate function declarations were found. This is only a source inventory; it is **not** a PowerShell parser result, a semantic comparison, or proof that every function is complete or correct.

## Comparison with known repository snapshots

At PR #8 head `41c8fd4ccc00fdf0e509144b4df33d7c44704623`:

| File | PR #8 Git blob SHA-1 | Supplied local Git blob SHA-1 | Match |
|---|---|---|---|
| `ExecutionCampaignEngine.ps1` | `08d5736e3e25530adc030a01ae0b34806af7bcf4` | `281487d1d0374e0b439e5598e30d6d43a5097a08` | No |
| `ExecutionCampaign/run.ps1` | `0c2c75f90efc87261d94c8e5a5f4aef262897d4f` | `bcf1a9686f44297115ffc21aeb8acce434a19071` | No |

The `execution-campaign-v0.5-integrated` branch head was also checked. Its engine and module runner blobs are respectively `1a728e1dff5860b158c40236f6b1d8120e1792c7` and `f90ba5e1b778c37bd8797bcf299b0ce0f8fba5b1`; neither matches the supplied local files.

These checks establish that the supplied files do not match the PR #8 head or the integrated branch head snapshots checked here. Exact historical lookup subsequently resolved their lineage: both normalized local Git blobs match the same commit tree, `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`.

The later changes are narrow and identifiable:
- Commit `b4e0d8465ad98081f15e98b5c77e670978eab69d` adds the four missing JSON utility import/validation lines to the engine.
- Commit `32f6331d79a98cf460cd8bbecd19c4912506c4f3` removes the Qwen3.6 pilot-approval prerequisite from legacy option 9.

Both exact local blob identities were fetched independently at `ee71e65`; they are an internally consistent historical pair, not two unrelated source versions.

## Installer attempts and why the first correction was insufficient

### Attempt 1 — package did not yet recognise PR #8's current files

The installer rejected both workspace files by SHA-256. Its path-specific compatibility arrays contained older Git blob identities but did not yet contain the current PR #8 source identities. The installer stopped before applying changes.

### Attempt 2 — PR #8 source identities added, local variants still rejected

The installer was updated to recognise the current PR #8 Git blob identities:
- Engine: `08d5736e3e25530adc030a01ae0b34806af7bcf4`
- Module runner: `0c2c75f90efc87261d94c8e5a5f4aef262897d4f`

The user's second console report shows those entries in the accepted list, but the same local SHA-256 values remained rejected. The local content was unchanged. Again, the installer reported that no files had been modified.

### Regression gap identified

The PR #8 lifecycle regression added during that correction copied the exact package payload files over the corresponding paths in a disposable canonical-main fixture, then ran the installer. It verified acceptance of the package's own source identities and the subsequent install lifecycle. It did not use the exact two files supplied from the user's workspace.

That distinction matters. The test was valid for its stated fixture, but its name/coverage was too easy to overinterpret as evidence that the user's unknown source variants were compatible. The earlier “fixed” conclusion was therefore premature.

## CI and package evidence

GitHub Actions run [#114](https://github.com/ianbencher-hash/localai/actions/runs/51918085484) completed SUCCESS on exact PR #8 head `41c8fd4ccc00fdf0e509144b4df33d7c44704623`.

- All configured workflow steps passed.
- The Windows PowerShell 5.1 installer lifecycle suite reported 241 passing assertions.
- The package preflight, clean install, no-op second install and controlled rollback tests passed.
- The staged-upgrade test accepted the two exact source files copied from the package payload.
- The installer artifact was uploaded successfully.

This is valid CI evidence for the package, the repository's known source variants, and the tested disposable fixtures. It is **not** target-machine validation and does not resolve the two supplied local source variants. The artifact's successful upload does not change that limitation.

## Repository history relevant to the interruption hypothesis

The current PR branch contains a rapid sequence of edits to the same `ExecutionCampaignEngine.ps1` during 2026-12-25. Several commit subjects explicitly describe truncated or orphaned code repair:

| UTC timestamp | Commit | Recorded change |
|---|---|---|
| 2026-12-25 21:49:01 | [`d73de594`](https://github.com/ianbencher-hash/localai/commit/d73de5940aa09d38c1d2b689c991075970927f1c) | Repair truncated Qwen3.6 template determinism helper |
| 2026-12-25 21:50:39 | [`ba94b7b`](https://github.com/ianbencher-hash/localai/commit/ba94b7b8260f09d0aa9ca1623df099507b0f5e89) | Remove duplicate closing braces from routed Qwen release declarations |
| 2026-12-25 21:51:45 | [`82b56e9`](https://github.com/ianbencher-hash/localai/commit/82b56e9e72a25ef4a126db6d1780338a559d3e4a) | Remove orphaned Qwen helper fragments between duplicate wrappers |
| 2026-12-25 21:59:02 | [`ace1d38`](https://github.com/ianbencher-hash/localai/commit/ace1d380f755858dd679933462e17ff1931fd7d6) | Repair truncated stopped-runtime validator and remove orphaned readiness fragment |
| 2026-12-25 21:59:46 | [`970fda1`](https://github.com/ianbencher-hash/localai/commit/970fda14226d40330c6fa5686b390b8ca36fccc3) | Remove second orphaned Qwen3.6 helper tail |
| 2026-12-25 22:00:29 | [`efa25b8`](https://github.com/ianbencher-hash/localai/commit/efa25b824135b55376f7e7de61e865a7c53fcaf2) | Remove third orphaned Qwen3.6 stopped-validator fragment |
| 2026-12-25 22:01:09 | [`c33acee`](https://github.com/ianbencher-hash/localai/commit/c33acee892985daf2d15a1629a775019d3818934) | Complete the Qwen3.6 render-contract SHA assertion |
| 2026-12-25 22:01:50 | [`696c106`](https://github.com/ianbencher-hash/localai/commit/696c106cfee3ddcb0894580a1d082de44970deae) | Replace the entire truncated Qwen36 template hash assertion line |
| 2026-12-25 23:23:48 | [`ff904ba`](https://github.com/ianbencher-hash/localai/commit/ff904ba333618f472d3eedfca763b24150599ce4) | Repair Qwen36 diagnostics insertion |
| 2026-12-25 23:25:00 | [`d7e7f4c`](https://github.com/ianbencher-hash/localai/commit/d7e7f4c69ab0601189e265fa8529888ea16d35b0) | Remove duplicate diagnostics tail after exit |

This history corroborates a real pattern of partial/truncated edits and later cleanup in the relevant source area. It does not demonstrate that each commit corresponds to a separate chat. The two supplied local hashes are now conclusively connected to the same exact repository tree at commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`; they are a coherent pre-fix source pair, not unexplained fragments.

The operator's estimate of 10–20 affected chats remains an operator hypothesis, not an independently verified count. The exact lineage of these two files is resolved to `ee71e65`; the wider workspace may still contain accumulated or partially reconciled work from other handoffs, but the new inventory has not yet been compared with the repository and that wider hypothesis is not established by these two files.

## Current root-cause statement

**Confirmed immediate cause:** the workspace contains the exact pre-fix source pair from commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`. Those two historical hashes were missing from the installer's accepted path-specific baselines, so it rejected the files before modifying the workspace.

**Confirmed code delta:** the current package adds the shared JSON utility import/validation to the engine and removes the Qwen pilot-review gate from legacy option 9. These are the two approved changes introduced later in PR #8.

**Not established:** whether other workspace files contain accumulated work from interrupted sessions. The two supplied files do not demonstrate such truncation.

## Required recovery procedure

1. **Preserve the supplied files as immutable evidence.** Their byte hashes and exact Git tree provenance are recorded above.
2. **PM approval recorded.** PM explicitly approved the exact historical Git blob identities as path-scoped compatibility baselines and authorized the corrected disposable lifecycle regression ([PR #8 decision comment](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8094851807)).
3. **Apply the narrow compatibility correction.** The installer allowlists only the exact `ee71e65` engine and module-runner blobs under their respective paths; the existing Git-blob-to-local-SHA256 conversion and fail-closed policy remain in place.
4. **Correct the regression.** CI checks out commit `ee71e65`, copies those actual historical files into a disposable canonical-main workspace, runs the installer, and verifies all package manifest hashes after replacement.
5. **Retain a negative test.** The regression modifies the historical engine, runs the installer, and compares every file path and SHA-256 in the disposable workspace before/after to prove rejection occurs without file changes.
6. **Run exact-head Windows PowerShell 5.1 CI** for the historical upgrade, unknown-variant rejection, normal install/idempotence, and rollback. Target installation remains separately unauthorized; CI success does not authorize target mutation or merge.

## Current governance and safety state

- PR #8 remains OPEN and UNMERGED, targeting `execution-campaign-v0.5-clean-main`. The approved changes are repository implementation and disposable CI tests only; no merge or target operation is authorized.
- PR #7 remains OPEN and UNMERGED, with no changes made by this incident.
- No source file on the user's machine was modified by either reported installer attempt.
- No target installation, runtime, inference, benchmark, queue, model, or preset operation was performed as part of this investigation.
- The installer must continue to fail closed on unrecognised source content until its provenance is understood.

## Related records

- [Installer hash compatibility ledger](INSTALLER_HASH_COMPATIBILITY_LEDGER_2026-12-26.md)
- [Installer and evidence-upload failure catalog](INSTALL_PACKAGE_FAILURE_CATALOG.md)
- [PR #8](https://github.com/ianbencher-hash/localai/pull/8)
- [CI run #114](https://github.com/ianbencher-hash/localai/actions/runs/51918085484)


## 2026-12-26 implementation and CI completion update

PM approval was recorded in [PR #8 decision comment 8094851807](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8094851807). The two exact historical Git blob identities are now present only in their corresponding path-specific installer compatibility arrays. The existing fail-closed SHA validation and Git-blob-to-local-SHA256 mapping remain intact.

The lifecycle regression now uses the real source files from commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`, checks both historical blob identities before invoking the installer, and verifies all 43 payload hashes after installation into a disposable canonical-main workspace. Its negative case deliberately modifies the historical engine and confirms the installer rejects it before APPLY, with every workspace file path and SHA-256 unchanged.

**Validation:** GitHub Actions run [#116](https://github.com/ianbencher-hash/localai/actions/runs/51960517907) completed with conclusion `success` on executable/test/workflow head `89e7873abf1674c20df976b6f0329fd51e1074a7`. The Windows PowerShell 5.1 lifecycle suite reported **244 passing assertions**. All other workflow steps, including parse checks, campaign diagnostics, thermal tests, installer build/preflight, and artifact upload, also passed.

Published installer artifact: `LocalAI_ExecutionCampaign_v0.5`, artifact ID `17916582864`, SHA-256 `b0fcee024be105fcc2774d8221a6b3a461b807240e82c6b75addc7be623e62cf`.

This completion note is documentation-only and does not change the executable, workflow, or test files validated by run #116. No target installation, whole-directory replacement, or PR merge was performed or authorized. PR #8 remains open and unmerged; PR #7 remains untouched.
