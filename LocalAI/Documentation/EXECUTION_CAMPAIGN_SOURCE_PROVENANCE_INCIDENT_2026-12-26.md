# Execution Campaign workspace source-provenance incident — 2026-12-26

**Status: OPEN — provenance and recovery of two local source variants remain unresolved.**  
**Affected package:** `LocalAI_ExecutionCampaign_v0.5`  
**Affected workspace paths:**
- `Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1`
- `Launcher/Modules/ExecutionCampaign/run.ps1`

## Executive summary

The v0.5 installer has been run twice against the user's existing `C:\LocalAI` workspace. Both attempts stopped during the pre-apply compatibility gate and explicitly reported:

> Unsupported workspace file version(s). No files have been modified.

The second attempt used the corrected package, which now recognises the exact Execution Campaign source revisions on PR #8. It still rejected the two files in the user's workspace. The attached archive `LocalAI-Blocked-Source-Files.zip` supplied the exact bytes from those paths. Their SHA-256 values and Git blob identities were independently recalculated.

**Finding:** the local files are content-distinct source variants. They are not merely the PR #8 files checked out with Windows CRLF line endings. The installer is correctly failing closed because their provenance and semantic differences have not yet been established.

This also exposed an inadequate earlier regression: it staged the package's own source files into a disposable workspace before running the installer. That proved that the installer accepted the package's current files; it did not prove acceptance or safe reconciliation of the two actual user-local files.

The operator's working hypothesis is that these files contain accumulated partial progress from roughly 10–20 interrupted or truncated chat sessions, with later sessions continuing work left by earlier ones. Repository history independently confirms repeated truncation/orphan-fragment repairs in the same campaign engine during the Qwen3.6 development sequence. It does **not** establish the number of chats or prove which chat/session produced the supplied files.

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

These checks establish that the supplied files do not match the PR #8 head or the integrated branch head snapshots checked here. They do **not** exhaustively search every historical commit, branch, old installer archive, or local uncommitted chat-generated copy. The original source lineage remains unresolved.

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

This history corroborates a real pattern of partial/truncated edits and later cleanup in the relevant source area. It does not demonstrate that each commit corresponds to a separate chat. Nor does it yet connect the two supplied local hashes to a particular commit, session, or package.

The operator's estimate of 10–20 affected chats is recorded as an operator assessment, not an independently verified count. The most defensible interpretation is that the workspace may contain accumulated, partially reconciled work from multiple handoffs. The exact lineage and intended precedence of the local edits remain unknown.

## Current root-cause statement

**Confirmed immediate cause:** the two source files in the user's workspace are distinct from all accepted source snapshots currently recorded for those paths. The installer rejects them before modifying the workspace.

**Likely contributing process issue:** repeated interrupted work and handoffs may have left multiple source variants in the workspace, while subsequent sessions continued from different snapshots. This is consistent with the repository's truncation/orphan cleanup history, but not proven for the exact supplied file bytes.

**Not established:** whether the local versions are newer, older, partially completed, or a useful combination of changes; whether they came from a different branch, chat continuation, manual edit, or earlier package; and which code changes should be preserved.

## Required recovery procedure

1. **Preserve the supplied files as immutable evidence.** Do not overwrite, normalize in place, or discard them. The two SHA-256 values in this report identify the received bytes.
2. **Trace provenance separately for each file.** Search known branch heads, relevant commit history, prior installer/package artifacts and uploaded snapshots for the normalized Git blob IDs and distinctive code blocks. Do not assume both files share the same origin.
3. **Diff against the closest verified ancestors.** Identify additions, removals, and changed behavior by function and feature. Pay particular attention to the Qwen3.6 pilot functions, Qwen4 isolation, legacy core dispatch, JSON journal dependency, thermal/processor ceiling handling, review gates, and menu routing.
4. **Classify each delta.** Record whether it is already represented in PR #8, a valid later change that should be recovered, obsolete code, a partial/truncated insertion, or an unresolved conflict.
5. **Reconcile intentionally.** Preserve legitimate user-local work by applying reviewed changes to the canonical source. Do not replace the whole file merely because one revision has a newer timestamp or a higher line count.
6. **Update installer compatibility only after review.** If an exact local snapshot is intentionally retained or safely superseded, add its path-scoped fingerprint with a provenance note and a regression that exercises that exact variant. Otherwise leave the fail-closed rejection in place.
7. **Strengthen regression coverage.** A future test must distinguish: (a) exact PR/package source acceptance; (b) exact known historical variant upgrade; and (c) unknown/unreviewed variant rejection with byte-for-byte unchanged target state. A fixture made by copying the package's own source over the target path is not a substitute for (b).
8. **Retry the target installer only after the PM-approved recovery state and package have been revalidated.** No target operation is authorized by this incident record.

## Current governance and safety state

- PR #8 is OPEN and UNMERGED, targeting `execution-campaign-v0.5-clean-main`; head at the time of this report: `41c8fd4ccc00fdf0e509144b4df33d7c44704623`.
- PR #7 remains OPEN and UNMERGED, with no changes made by this incident.
- No source file on the user's machine was modified by either reported installer attempt.
- No target installation, runtime, inference, benchmark, queue, model, or preset operation was performed as part of this investigation.
- The installer must continue to fail closed on unrecognised source content until its provenance is understood.

## Related records

- [Installer hash compatibility ledger](INSTALLER_HASH_COMPATIBILITY_LEDGER_2026-12-26.md)
- [Installer and evidence-upload failure catalog](INSTALL_PACKAGE_FAILURE_CATALOG.md)
- [PR #8](https://github.com/ianbencher-hash/localai/pull/8)
- [CI run #114](https://github.com/ianbencher-hash/localai/actions/runs/51918085484)
