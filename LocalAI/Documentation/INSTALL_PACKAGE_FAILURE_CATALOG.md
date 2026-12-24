# LocalAI installer and evidence-upload failure catalog

**Purpose:** Record concrete packaging, installer, PowerShell-test and upload-bootstrap failures so future patches can check for known failure modes before a package reaches the user. This is a living log. Add new cases with the exact error, affected package/version, failure stage, root cause, correction and recurrence status.

## Current assessment

Three consecutive failed NightlyPreflight repair-package attempts exposed three different defects in the newly authored repair/test packages. They share a broader process weakness: package-level regression tests were not executed end-to-end in the target Windows PowerShell 5.1 environment before delivery. They were not evidence of corruption or damage in the user's pre-existing LocalAI installation. Each reported installer failure occurred during pre-apply validation, before target replacement.

Do not collapse the individual causes into one generic error. Track them separately because each requires a different guard.


## Mandatory installer-management error protocol

Use this protocol whenever an installer, BAT wrapper, package preflight, repair, regression test, backup, replacement or rollback reports an error. This is an operational procedure, not just a list of old incidents.

### 1. Freeze and preserve

- Stop at the first unexpected error. Do not retry installation, rerun a repair, approve APPLY, delete a lock/journal, or continue to a benchmark queue until the failure stage is understood.
- Preserve the complete visible console output, the BAT diagnostic log, any captured PowerShell child output, package filename/version, branch and commit, and the exact affected file path.
- Record the exact SHA-256 and (where applicable) Git blob SHA-1 for the installed file and the intended payload. Do not infer installed-file identity from a filename or version label.
- Do not modify or clean the user's workspace merely to make a preflight pass. Keep a distinction between files created in temporary staging, files accepted as replacement candidates, verified backups, and destinations actually written.

### 2. Classify the failure stage

Record the earliest stage at which the operation stopped:

1. **Launcher/bootstrap:** BAT did not start, menu/input failed, path resolution failed, or PowerShell was not invoked.
2. **Package/staging validation:** embedded payload, package identity, required-path, parser, JSON or cross-file check failed.
3. **Workspace/baseline preflight:** dependency missing, target file absent, or installed content did not match an explicitly approved baseline.
4. **User approval:** APPLY was not entered or the operation was cancelled.
5. **Backup/write/verification:** backup creation/hash verification, atomic replacement, installed hash verification or manifest write failed.
6. **Rollback:** restoration was attempted and either verified or incomplete.
7. **Post-install/regression:** files were installed but regression or integration checks failed.
8. **Runtime/qualification:** installed code was executed and failed during model loading, preflight, inference, evidence persistence or queue operation.

Never describe a preflight refusal as a failed installation if APPLY was never accepted and no destination write occurred.

### 3. Determine whether target state changed

Use the installer output and its own operation order to establish this. For example, the v0.17.0 guarded installer stages payloads in a temporary directory and validates existing destinations before asking for APPLY. A baseline refusal in that loop is a **pre-apply no-write stop**: earlier "Workspace destination accepted" messages mean only that the path passed validation, not that it was installed. The staging directory is removed in the script's final cleanup.

If the failure occurred after APPLY, inspect the backup manifest, destination hashes, adjacent temporary backups and rollback report before stating that the workspace is unchanged. If rollback is incomplete, preserve the backup and stop using the affected installation until reconciled.

### 4. Handle an unrecognised installed baseline safely

An "unrecognised installed file" refusal is a deliberate integrity guard, not proof that the file is corrupt and not permission to weaken the installer.

- Preserve the installed file byte-for-byte and record its SHA-256 and Git blob SHA-1.
- Compare its full content against the exact package target and every known historical baseline. Determine whether it contains local hotfixes, user changes, an older package, a partial repair, or unexplained drift.
- Do **not** add the observed hash to the allowlist solely because the installer refused it. Do not use a wildcard/accept-any policy, disable the hash gate, or force replacement.
- If the file is a known, reviewed supported version, record its provenance and exact digest, add it to the accepted baseline list only after source comparison and regression coverage, then rebuild and re-audit the package.
- If it contains required local fixes, reconcile those changes into the intended new source or create a narrowly scoped migration that preserves them. Back up and hash-verify the original before any replacement.
- If its origin or contents remain uncertain, leave it untouched and report the blocked state. A read-only export/comparison must precede any install retry.

### 5. Close the incident and add a recurrence guard

Every incident must record: ID/date; package/version/branch/commit; exact error text; affected relative path; expected and observed hashes; stage; whether APPLY was reached; whether any destination changed; root cause or explicitly unresolved cause; correction; evidence/backup location; regression guard; target Windows PowerShell 5.1 execution status; and recurrence status.

A correction is not qualified merely because the BAT or source passes static inspection. Test the exact delivered file on the target Windows CMD/PowerShell 5.1 path when the defect is environment-specific. Keep source static checks, authoring-environment execution, and user-machine execution separately labelled.

### 6. BAT-first user operation

All user-facing install, repair and diagnostic workflows remain double-clickable BAT-first. The BAT must preserve visible output and pause after errors, record stage/exit-code diagnostics, and call the intended Windows PowerShell 5.1 executable. Do not ask the user to type or edit PowerShell commands. Never use a recursive CMD/ComSpec self-launch as a generic window-retention workaround.



## Incident log

### IP-001 — unsupported FunctionDefinitionAst method

- **Package:** Nightly preflight DeepSeek smoke-budget repair v0.1.0.
- **Observed error:** FunctionDefinitionAst has no method named GetScriptBlock.
- **Stage:** Regression test, before APPLY/target mutation.
- **Cause:** Test code assumed an AST helper method that was not available on the PowerShell AST object.
- **Correction:** Extract function source from AST extent text and compile it explicitly. The first correction used the function body's extent, which led to IP-003 below.
- **Recurrence status:** Distinct API-assumption defect; guard against unsupported PowerShell AST methods in future tests.

### IP-002 — installer references a test file that is not in the package

- **Package:** Nightly preflight failed-only delta retest v0.2.0.
- **Observed error:** Regression test script is missing. The ZIP contained Tests/Test-DeltaPreflight.ps1, while the installer looked for Tests/Test-PreflightRepair.ps1. Its console banner also retained the older v0.2.1 product name.
- **Stage:** Installer package validation, before APPLY/target mutation.
- **Cause:** Installer path, ZIP inventory and displayed package identity were not kept in sync.
- **Correction:** v0.2.0.1 changed the installer reference to the exact packaged test filename, pinned that test's SHA-256 and corrected the banner.
- **Recurrence status:** Packaging-coherence defect. Always compare every installer-referenced relative path with the final ZIP inventory and assert the package/version/banner/manifest identities agree.

### IP-003 — AST body evaluated as a nested ScriptBlock instead of the function

- **Package:** Nightly preflight failed-only delta retest v0.2.0.1.
- **Observed error:** PowerShell could not convert a System.Management.Automation.ScriptBlock containing Get-NightlyPreflightSmokeMaxTokens to System.Int32.
- **Stage:** Regression test, before APPLY/target mutation.
- **Cause:** The test extracted FunctionDefinitionAst.Body.Extent.Text. That text already represents a brace-delimited script block. Creating and invoking it returned a nested ScriptBlock value rather than defining and executing the named function, so the following integer assertion received the wrong type.
- **Correction:** v0.2.0.2 extracts the complete FunctionDefinitionAst.Extent.Text declaration, dot-sources the declaration into test scope, then calls the named function. It explicitly asserts Int32 return values of 512 for DeepSeek (case-insensitive) and 96 for another model.
- **Recurrence status:** AST-extraction/test-harness defect. Regression tests must invoke the actual named function and validate both value and CLR type, not merely compile or invoke a detached body fragment.

### IP-004 — uploader requests a branch ref that does not exist

- **Observed error:** GitHub API 404 for GET /repos/ianbencher-hash/localai/git/ref/heads/uploaderworkaround.
- **Stage:** Automated GitHub upload bootstrap, before file upload.
- **Cause:** The uploader was configured for branch uploaderworkaround, but that branch did not exist. A Git directory also cannot be created as an empty directory through the Git data model; at least one file must establish it.
- **Correction:** Created branch uploaderworkaround from main, then committed LocalAI/Incoming/AutomatedUploads/README.md as the directory placeholder.
- **Current target:** Branch uploaderworkaround; repository path LocalAI/Incoming/AutomatedUploads/.
- **Recurrence status:** Configuration/bootstrap issue, separate from installer defects. Before upload, verify the configured branch ref exists and the destination path has a committed file. Do not force-push or automatically delete previous evidence.

## Mandatory pre-delivery package checklist

Use this checklist for every repair ZIP, not just NightlyPreflight:

1. **Clean staging:** Build from a clean versioned staging directory. Inventory the final ZIP after it is closed; do not rely on the source folder inventory alone.
2. **Path closure:** Extract every file path referenced by installer, rollback script, manifest and regression runner. Assert each required path exists in the ZIP with exact case/spelling. Assert obsolete paths are absent.
3. **Identity closure:** Assert package version, console banner, README, manifest, backup/rollback naming and package filename all identify the same version.
4. **Hash closure:** Generate hashes from final staged files; pin the exact packaged regression test and payload hashes in the installer; verify all manifest entries against extracted bytes after ZIP creation.
5. **PowerShell target compatibility:** Parse and run under Windows PowerShell 5.1 (powershell.exe -NoProfile), not only PowerShell 7 or static text inspection. Treat AST APIs and .NET overload behaviour as version-sensitive.
6. **Test actual behavior:** Execute the exact packaged regression script through the same path the installer uses. For extracted functions, test the real function declaration, representative inputs, exact output values and CLR types. Include case-insensitive IDs and non-target models.
7. **Installer lifecycle:** Exercise source hash mismatch, missing test, test failure, user decline, APPLY success, backup verification, installed hash verification and rollback. Confirm every failed pre-apply test leaves the target unchanged.
8. **Extraction-path test:** Run from a fresh extraction folder whose path includes spaces. Resolve all child paths relative to $PSScriptRoot; do not depend on the developer's current working directory.
9. **Final package audit:** Reopen the exact ZIP to verify CRC/integrity, inventory, hashes, versions, required scripts and no stale references. The hash reported to the user must be computed from that exact final ZIP.

If the Windows PowerShell 5.1 runtime is unavailable to the authoring process, mark it as **not executed** and do not imply full regression validation. Prefer a reproducible Windows PowerShell 5.1 CI/self-test runner before another package is issued.

## Tracking fields for future incidents

For each new incident record: ID; date; package/tool version; exact observed error; affected file and line/function when known; stage (package build, extraction, pre-apply test, APPLY, post-install, runtime, upload); whether target state changed; root cause; correction; regression guard added; whether the guard was run under Windows PowerShell 5.1; recurrence count/status.


### IP-005 — uploader GitHub credential rejected (401)

- **Observed error:** `GitHub API 401 for POST /repos/ianbencher-hash/localai/git/blobs: Bad credentials`.
- **Stage:** Automated upload, Git Data API blob creation. This is after the uploader has attempted to make a GitHub API request; it is not the earlier missing-branch 404.
- **Current repository state:** Branch `uploaderworkaround` and placeholder `LocalAI/Incoming/AutomatedUploads/README.md` were created and independently verified through the connected GitHub integration. That confirms the destination exists, but it does not validate the separate uploader's credential.
- **Likely cause:** The uploader is sending an invalid, expired, revoked, malformed, or incorrectly loaded token/credential. A missing repository permission more commonly produces a 403, so do not treat scope as the primary explanation for this exact 401 without further evidence.
- **Target/path status:** No evidence that the branch or destination path caused this response. The request was rejected during authentication. User's uploader reports no automatic deletion or force-push; do not infer whether any earlier upload requests in the same batch succeeded without checking the repository.
- **Safe recovery:** Do not paste tokens into chat, GitHub issues, logs or repository files. Check the uploader's configured credential source locally; re-authenticate or replace the stored token with a newly generated credential that has access to this repository and the required Contents write permission. Check for stale environment variables/config entries, accidental whitespace/quotes and wrong GitHub account. If a token was exposed in logs or files, revoke it and create a replacement.
- **Recurrence status:** Credential/configuration fault distinct from IP-004. Before bulk upload, add a harmless authenticated API preflight using the same credential, then verify repository identity and target branch. Do not retry a large upload until authentication succeeds.


### Resolution update — successful upload (2026-12-23)

- User subsequently reported that an upload to `uploaderworkaround/LocalAI/Incoming/AutomatedUploads/` succeeded.
- Operationally, the 401 is no longer blocking uploads. The user had been directed to replace or correct the uploader's GitHub credential; the successful upload followed that troubleshooting. The exact credential change was not independently observed, so record the outcome as resolved without claiming a specific token setting was conclusively identified.
- IP-004's missing branch/path and IP-005's authentication failure are therefore both resolved operationally. Retain their preflight checks: verify branch/path first, then authenticate with the same credential the uploader uses before a bulk upload.
- The newly uploaded files have not yet been reviewed. Upload success confirms transport, not the correctness or qualification status of the evidence.


### IP-006 — uploader writes the bulk scan outside the intended nested intake directory

- **Observed state (2026-12-23):** The user reported a successful upload to the newly created intake path, but inspection of the resulting `uploaderworkaround` branch found the bulk workspace scan under repository-root `AutomatedUploads/` and `LocalAI/`. The intended `LocalAI/Incoming/AutomatedUploads/` directory contained only the README placeholder.
- **Stage:** Upload destination/routing configuration. Transport succeeded; destination selection did not match the intended nested folder.
- **Impact:** A future chat looking only under `LocalAI/Incoming/AutomatedUploads/` would miss the uploaded diagnostic and benchmark files. The full upload remains isolated on `uploaderworkaround`; no files were moved or deleted.
- **Correction for current snapshot:** Treat branch-root `AutomatedUploads/` as the actual intake location. See `AutomatedUploads/UPLOAD_INTAKE_README.md`. The active preflight and queue files are under `AutomatedUploads/Logs/Diagnostics/` and `AutomatedUploads/Launcher/State/`.
- **Recurrence guard:** After every bulk upload, inspect the branch root and verify the expected file paths before recording the destination as successful. Do not infer success at the configured path from a successful commit alone.
- **Recurrence status:** Operational upload works, but nested-path targeting is not verified. Correct uploader destination settings separately; do not relocate the existing full scan automatically.


### IP-007 — Nightly revision BAT exits during menu operations (root cause unresolved)

- **Date:** 2026-12-23.
- **Package:** Nightly batch revision v0.17.0; user-facing entry point `Apply_LocalAI_NightlyBatchRevision_v0.17.0.bat`.
- **Observed behaviour:** User double-clicked the launcher and selected menu option 1 (read-only preflight) and option 3 (regression test only). On both attempts, a console appeared only briefly and closed before useful output could be captured. The user did not report seeing a PowerShell error or installer/test output.
- **Initial assessment:** Static inspection found explicit pause paths after both success and failure outcomes, and the BAT was designed to return to its menu after the pause. Static inspection did not explain the reported exit. No evidence establishes whether the PowerShell child process was reached.
- **Attempted correction that did not work:** Commit `d5546857b3449c59eb2145f19d39decbb134a389` added a recursive `%ComSpec% /d /k` self-launch wrapper. The user reported that the flash then occupied the full screen rather than a small console, but the window still disappeared. This wrapper changed launch behaviour and did not solve the problem. It was removed in commit `1f63d795222bff61a13a2a8bca310218308a2f75`. **Do not reintroduce this recursive wrapper.**
- **Diagnostic test:** Added `LocalAI/Tests/Diagnostics/Test_LocalAI_BAT_Window.bat` in commit `1dd123b5f498b3eff213fc8af34e33ee49d52ac4`. The user ran it successfully. It printed its banner and instructions, reached the first `pause`, continued after a keypress, printed the second message, reached the second `pause`, and closed after the second keypress. The German `Drücken Sie eine beliebige Taste . . .` prompt is the normal Windows `pause` message. Closing after the second keypress is intentional because the diagnostic ends immediately afterwards.
- **What this proves:** A basic double-clicked BAT can open, display output, pause, continue after a keypress, pause again, and then exit. The observed close at the end of this diagnostic is expected. This does not identify why the v0.17.0 menu launcher appeared to close, and it does not prove that its PowerShell preflight or regression test ran.
- **Current launcher state:** The branch now contains the ordinary non-recursive BAT again. The user has **not yet reported retesting this reverted version**. Therefore the original failure remains unresolved; do not claim the reverted launcher is fixed or validated.
- **Target impact:** No evidence that the installer was applied, any LocalAI file was modified, the regression test ran, or the benchmark queue was touched. Installation status remains not installed.
- **Next diagnostic action:** Test the exact current non-recursive BAT from the PR branch, not an older downloaded copy. If it still exits, add file-based stage logging around startup, menu input, preflight/test invocation, returned exit code and pause handling. Capture the log even if the console closes. Check exact downloaded file identity and encoding/line endings. Do not attempt another shell-wrapper workaround before locating the exit path.
- **Regression guard:** Test menu options 1, 3 and 4 by double-click on Windows PowerShell 5.1/Windows CMD; verify that success, missing-file, PowerShell-not-found and non-zero child-process paths all leave readable output and pause. Verify option 1 performs no writes and option 3 does not start model inference. Keep the diagnostic BAT as a distinct control test.
- **Recurrence status:** Basic BAT window and `pause` behaviour confirmed. v0.17.0 menu-launcher exit unresolved and latest reverted launcher not yet retested. No Windows PowerShell 5.1 or full installer regression has been executed in the authoring environment.


### IP-007 update — diagnostic launcher revision committed (2026-12-23)

- Commit: b7ed35b89d45ec0f50892c7925a88abaaa4d0841.
- Changed file: LocalAI/Apply_LocalAI_NightlyBatchRevision_v0.17.0.bat.
- Correction: Replaced set /p menu selection with the built-in choice command, retained a single non-recursive console, resolved Windows PowerShell 5.1 explicitly from %SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe, and added persistent stage/exit-code logging under %TEMP%.
- Output capture: Read-only preflight and regression-test output is written to temporary text files, displayed after completion, and appended to the diagnostic log. The guarded installer remains attached to the interactive console so its APPLY confirmation prompt remains usable.
- Static verification: Menu branch, same-folder PS1 resolution, child output capture, exit-code logging, pause/return flow and removal of the recursive shell wrapper were checked. The downloadable BAT's Git blob identity matches the branch file.
- Important boundary: No Windows CMD/PowerShell 5.1 execution has been performed by the authoring environment. The new BAT still requires target-machine testing. The original closure's root cause remains unresolved; this change improves diagnosability and avoids the previous unhelpful wrapper.
- Next action: Download the BAT and its matching PS1 from the same commit into one folder. Test option 1 first and retain the displayed %TEMP% log path. Do not run option 2 or start the nightly queue until option 1 is reviewed and the main menu is confirmed stable.


### IP-007 update — quoted directory check corrected (2026-12-23)

- User tested the hardened BAT and received exit code 2, "LocalAI workspace was not found: C:\LocalAI", while reporting that Explorer showed the workspace at that exact path.
- Cause identified in the BAT: the quoted CMD check "%WORKSPACE%\NUL" is unreliable. Quoting the NUL device can make CMD report a real directory as absent. See the documented CMD test comparison: https://devio.wordpress.com/2012/02/16/test-if-directory-exists-in-batch-file-cmd/ and https://superuser.com/questions/1858400/windows-command-line-checking-existence-of-folder-directory-using-nul-device-d/1858411
- Correction committed as 02638124482bb6df77c4f15224b3d8275b135337: both workspace checks now use "%WORKSPACE%\.".
- This is a BAT-only change. No LocalAI workspace files were changed. Download and retest the exact revised BAT using option 1 only; the PowerShell preflight has not yet run.


### IP-007 follow-up — workspace check passed; PowerShell preflight reached (2026-12-23)

- The user tested the revised launcher after the quoted NUL-device check was replaced with the quoted directory form %WORKSPACE%\. in both menu paths.
- The next run accepted C:\LocalAI and launched the PowerShell installer. It displayed embedded-payload/parser/JSON checks and accepted the first three existing destinations before reaching the NightlyQualification.ps1 destination.
- This confirms the directory-detection correction advanced execution to the PowerShell workspace-baseline validation. It does not establish that the installer passed or that any target file was written. The run stopped before APPLY because of the separate IP-008 baseline mismatch below.


### IP-008 — installed NightlyQualification.ps1 does not match an approved installer baseline

- **Date:** 2026-12-23.
- **Package:** LocalAI Nightly Batch Revision v0.17.0; guarded installer Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1, invoked through the revised BAT option 1.
- **Observed error:**
  Refusing to overwrite an unrecognised installed file: Launcher/Engine/Benchmarks/NightlyQualification.ps1 | SHA256=f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a | GitBlob=d21e965e906ac0c4fb877f783143cff81c8ced36
- **Installer target identity:** The v0.17.0 payload's Git blob is fa629f5b091eca6c8d49acb1f8affa8191d7e9e8. The installer currently recognises three prior SHA-256 baselines for this destination: 66cdfcb3c8d9805bea0a72a0d31ff90f8f053bbd705ac2ccafe6ffcab1c4d816, c1c49d709a7e794cf1e039ef37144ffe3920a60aeedcbec60c2136a46d50bf8e, and e9b387262e151c4a1065c9257e42b9035f78e31a8d04ec51c1349c7d4d739fd7. The observed installed SHA-256 matches none of them; the installed Git blob also differs from the target payload.
- **Stage:** Workspace/baseline preflight, before the APPLY confirmation prompt.
- **Other checks observed before stop:** Embedded registry, nightly plan, and standalone benchmark runner payloads passed integrity/source validation; their corresponding workspace destinations were accepted. The NightlyQualification payload itself passed embedded integrity and parser validation. The destination check then rejected the installed file.
- **Target impact:** No evidence of APPLY being reached or any destination file being replaced. The installer checks all destinations before printing the installation summary and before the APPLY prompt; this exception therefore aborts the pre-apply loop. Previously printed "Workspace destination accepted" messages indicate validation only, not writes. Temporary staging is cleaned in the installer's finally block. Queue, run evidence, models, runtime, power settings and fan configuration were not package destinations.
- **Cause classification:** **Unrecognised local baseline / source drift; exact provenance not yet established.** The observed digest proves the installed file is different from the payload and all three approved baselines. It does not prove corruption, identify which local changes are present, or establish whether the file contains useful fixes from earlier local repair work.
- **Correction status:** No allowlist was widened and no forced overwrite was attempted. The existing refusal is the correct safe behaviour until the installed source is inspected.
- **Required next action:** Obtain a read-only byte-for-byte copy/export of the installed NightlyQualification.ps1, preserve its original hash, and compare its content with the v0.17.0 payload plus the three known baselines. Identify and reconcile any local PlanHash, fingerprint/Int64 or other repairs before deciding whether the file is an approved baseline, needs a migration, or should remain untouched. Only add a new accepted digest after exact source review and regression coverage. Keep the user-facing workflow BAT-first.
- **Regression guard:** Test at least four cases: exact target payload already installed; each explicitly approved baseline; a known but unapproved local variant (must refuse without target writes); and an unknown altered file (must refuse without target writes). Verify the refusal occurs before APPLY and that every other destination remains unchanged. Add the actual user-observed digest as a negative fixture, not as an accepted baseline, until provenance is resolved.
- **Recurrence status:** Safely blocked; not a completed installation. The hash gate prevented an unreviewed local file from being overwritten. Root cause/provenance and the safe reconciliation decision remain open.

### IP-008 resolution review — exact local baseline recovered and recognised (2026-12-23)

- **Source recovery:** The exact installed Git blob d21e965e906ac0c4fb877f783143cff81c8ced36 was retrievable from the repository's Git object store. Its contents match the Git blob identity reported by the user. The blob was not located in the current branch trees as a tracked file, so its original commit provenance is not established. However, the same SHA-256 was already recorded in recovery sections 17–18 as the NightlyQualification runtime candidate for the v0.2.0.1/v0.2.0.2 delta-retest package. Those dated snapshots marked package installation as pending at the time, so they establish an earlier matching candidate artifact, not which exact installation action put it on the laptop. It is treated as a reviewed live-install baseline, not given a release label.
- **Source comparison:** The retrieved 757-line installed file was compared line-by-line with the 786-line v0.17.0 target. 736 lines were identical; 21 installed lines were superseded and 50 target lines added. All differences mapped to the intended v0.17.0 redesign: per-model output-token allowances propagated into queue cells and plan descriptors; required four-model/exact-80-job validation; disabling fallback padding; superseded-plan identity and verified archive gates; and model-level token-budget checks/reporting. No unrelated code changes were found in this comparison.
- **Prior repair preservation:** The installed version contains the explicit PSCustomObject PlanHash Add-Member correction and the Int64 file-fingerprint seek-offset correction. Both exact code paths are also present in the v0.17.0 target. These earlier repairs are therefore retained by the replacement.
- **Installer correction:** The exact observed live baseline has been added to the NightlyQualification.ps1 ExactBaseline allowlist in Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1: SHA-256 f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a; Git blob SHA-1 d21e965e906ac0c4fb877f783143cff81c8ced36. The three former approved SHA-256 baselines remain. No wildcard or accept-any policy was added. The installer still creates and SHA-256-verifies the original-file backup before atomic replacement.
- **Target status:** This resolves the baseline-identification blocker in the package metadata, but it does not mean installation has happened. The updated installer has not yet been run on the user's Windows machine; backup verification, actual replacement, post-write payload verification and Windows PowerShell 5.1 regression remain pending.
- **Regression guard:** The observed exact digest is an accepted positive fixture for this one reviewed live baseline. Other unmatched digests must still refuse before APPLY with no target writes. After installation, verify the backup contains the original bytes and the destination Git blob equals the v0.17.0 target fa629f5b091eca6c8d49acb1f8affa8191d7e9e8.
- **Recurrence status:** Preflight refusal root cause is resolved at source-review/installer-manifest level. Live installation and runtime qualification remain unverified.


### IP-009 — v0.17.0 nightly queue builder excludes every model because speculative sampler definitions are incomplete

- **Date:** 2026-12-23.
- **Package:** Nightly Batch Revision v0.17.0; Standalone Model Benchmark Workbench option 9.
- **Observed error:** `No registered model pack has a valid exact GGUF and four valid assigned scenes. The nightly queue was not built.`
- **Stage:** In-memory nightly-plan candidate construction, before the queue save/replacement step.
- **Root cause from source review:** The v0.17.0 `NightlyExperimentPlan.json` retained the eight speculative preset IDs, hypotheses, expected benefits and failure modes, but omitted each preset's `Name` and `Parameters` object. `Add-NightlyPresetsToPack` copied the null Parameters value into a temporary model pack; `Get-StandalonePreset` then rejected each incomplete preset. The per-model catch stored the specific error but the final zero-eligible-model exception discarded all exclusion details. This was a plan-package defect, not evidence that the GGUF inventory or benchmark scene files had disappeared.
- **Parameter recovery:** Exact sampler values were recovered from the API `Request` objects in the earlier successful dynamic preflight evidence, PreflightId `20261223_165918_045_b7a6101f`. The values restored to the plan are the settings actually sent to KoboldCpp for P4/P5, N3/N4, G4/G5 and S3/S4. They are recorded as observed preflight values, not as proven optimums. The Phi exploratory smoke had a separate Markdown-fenced JSON raw-format warning; that does not invalidate the request parameters themselves.
- **Correction committed to the draft PR:** the plan now includes explicit names, parameters and provenance for all eight speculative presets; the builder validates supported numeric fields, detects conflicts with any pre-existing preset, and includes per-model exclusion reasons in the final failure message; the regression suite checks that every model's two speculative presets carry explicit numeric parameters and provenance.
- **Target impact:** The builder throws before saving/replacing the queue, so the new 80-job queue was not created and no inference was started. The builder calls the launch-profile helper with `CreateIfMissing` during model candidate construction, so some baseline/3072/6144 launch-profile JSON files may have been created before the later eligibility failure. Inspect them only if a later hash/identity diagnostic calls for it; do not delete them blindly. No model/runtime process, power setting, fan setting or run-evidence record is a destination of this repair.
- **Repair package:** BAT-first `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1` targets only the nightly plan, NightlyQualification builder and regression test. It recognises exact v0.17.0 source blobs, creates and verifies backups, applies changes atomically, runs the regression test and restores verified originals on a failed test. Its Windows PowerShell 5.1 execution is pending.
- **Next action:** Run repair BAT option 1 (read-only preflight), then option 2 only if the exact baselines are recognised. Review the backup path and require the regression suite to pass. Then run Workbench option 2 to confirm the queue is empty, option 9 to build, option 2 to verify exactly 80 unique Pending jobs, and option 10 for dynamic preflight. Do not run option 11 until the dynamic report is reviewed.
- **Recurrence status:** Source defect identified and corrected on the draft PR branch; laptop installation and Windows PowerShell 5.1 regression are still pending. The old generic error is replaced by model-specific diagnostics in the patched source.


### IP-010 — recurring transient CMD-sized window on repair-launcher option 1

- **Date:** 2026-12-23.
- **Package:** `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.bat`, option 1 (read-only preflight).
- **User report:** After selecting 1, an apparently invisible / blank CMD-sized window opens and immediately disappears. This resembles an earlier launcher/window-handoff failure. The user has not yet established whether the original menu window remains open, whether this is a second window, or whether the PowerShell process itself is involved.
- **Stage:** After choice selection, before any preflight result was reported. No PowerShell output, returned exit code, or child log content was supplied with the report.
- **Source inspection:** The v0.17.1 BAT uses a synchronous direct invocation of the explicit Windows PowerShell 5.1 executable. It contains no `start`, `cmd /c`, `ComSpec`, recursive CMD relaunch, or window-style switch. The repair PS1 preflight contains no `Start-Process` or secondary CMD invocation. This is materially different from the earlier recursive ComSpec wrapper that was removed from the v0.17.0 launcher.
- **Comparison:** The v0.17.1 BAT follows the same basic direct-child PowerShell launch pattern used by the earlier v0.17.0 BAT. Its wrapper is less instrumented than the v0.17.0 launcher, however: it omits some phase-specific console/log messages and resets less menu state. Static source inspection alone cannot explain why a CMD-sized window appears, nor prove the earlier and current incidents share a cause.
- **Potential evidence already written:** The v0.17.1 BAT creates a persistent log under `%TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.1_*.log`. It writes the menu selection and `Starting read-only preflight` before launching PowerShell, then writes `Preflight exit code` only if the child returns. The presence/absence of that last marker distinguishes a returned child from a handoff that did not return to the BAT, but no current log was supplied or inspected.
- **Target impact:** Option 1 is intended to be read-only. No evidence indicates that the plan, nightly builder, regression test, queue, model, runtime process, processor setting or fan setting was modified by this attempt. Do not retry this same BAT repeatedly and do not proceed to option 2.
- **Cause classification:** **Recurring console/process-handoff symptom; root cause unresolved.** Do not classify as the old ComSpec recursion, PowerShell syntax failure, or workspace path failure without the relevant log or process evidence.
- **Required correction:** Reissue the repair launcher using the previously tested v0.17.0 BAT structure, restore detailed checkpoints before launch and immediately after child return, reset result/menu state on each loop, and keep direct synchronous PowerShell invocation with no nested CMD. Preserve a uniquely named log and retain the console after every success or failure. Static checks must confirm the launcher contains no hidden/recursive shell path. A Windows PowerShell 5.1 target run is still required to validate the result.
- **Next action:** Do not use the current v0.17.1 BAT again. The next package should have a corrected, instrumented BAT launcher and its own versioned ZIP. Only after its read-only preflight visibly returns and pauses should the guarded repair be considered.
- **Recurrence status:** Documented as a second/recurring symptom, but exact equivalence to the earlier incident is unproven. The earlier wrapper defect is not present in the current source; a corrective reissue is required.


## IP-011 — v0.17.2 sampler-repair launcher reissue (2026-12-23)

- **Affected package:** Apply_LocalAI_NightlyBatchSamplerRepair_Launcher_v0.17.2.bat with the unchanged Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1 repair engine; ZIP: LocalAI_NightlyBatchSamplerRepair_LauncherReissue_v0.17.2.zip.
- **Reason:** Reissue the BAT wrapper after IP-010. The v0.17.1 symptom's exact cause remains unknown. Static source review had not found a recursive shell launch, so this package does not claim to have fixed a proven ComSpec or PowerShell defect.
- **Changes:** Rebuilt the BAT from the previously tested v0.17.0 wrapper structure; restored per-menu RESULT, MENU_CHOICE and CHILDLOG resets; retained choice /c 1234; retained the explicit, direct, synchronous Windows PowerShell 5.1 executable path; added separate before-invocation and after-return checkpoints for preflight, repair and regression-test options; added a unique per-run main log and matching child-output logs under %TEMP%; retained pause-and-return behavior. The option 2 wrapper message reports exit code 0 without calling it a passed repair, because the engine also returns 0 when APPLY is cancelled; the engine's own final report is authoritative.
- **Repair engine:** The v0.17.1 PS1 is included byte-for-byte unchanged. It remains the engine that performs the guarded repair, backup verification, atomic replacement, and regression test. Its existing v0.17.1 backup directory naming is intentionally unchanged.
- **Static package checks:** ZIP CRC and entry list passed; extracted bytes exactly match the two source files; BAT is ASCII with CRLF line endings; static checks passed for menu/reset structure, direct PowerShell invocation, all three return checkpoints, pause-and-return, and absence of ComSpec, cmd /c, start, Start-Process and PowerShell window-style switches.
- **Integrity:** BAT SHA-256 bf8c2c07483d0493a93eb32d9404a9531d6afd38ad7945f75e9799a84983efdd; repair-engine PS1 SHA-256 eb66df7a8c0b1f615bb614b034ee0f9c16470b41d589ff2af61cbb23558c29af; ZIP SHA-256 4f9c761917d9499f2baf733596ed1bb10c8e79babc1652c16461641ccf1d9dcb.
- **Validation boundary:** This environment cannot execute Windows CMD or Windows PowerShell 5.1. The package is statically checked only. It is not a verified runtime fix and must not be described as Windows-tested.
- **Target impact:** Package creation and source inspection do not alter C:\LocalAI. No repair was installed; no queue was built or run.
- **Next action:** Use the v0.17.2 BAT and keep it beside the unchanged v0.17.1 PS1. Run option 1 only. Do not use the old v0.17.1 BAT. Proceed to option 2 only after option 1 visibly returns to the same console and pauses with the preflight result. If the console disappears, preserve the newest %TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.2_*.log and matching *_preflight_*.txt; the main log's last checkpoint distinguishes a launch path that did not return from a completed child call.
- **Recurrence status:** Launcher has been reissued with stronger observability and the known-tested wrapper structure. IP-010's underlying process/window cause remains unresolved until the target run produces evidence.


## IP-012 — v0.17.2 repeats the launcher disappearance (2026-12-23)

- **Affected package:** v0.17.2 BAT launcher reissue, using the unchanged v0.17.1 repair PS1.
- **User report:** The user reports the same disappearance/blank CMD-sized-window behaviour after trying v0.17.2. Treat this as a recurrence of IP-010's observed symptom. The user has not supplied the v0.17.2 main log or child-output file yet.
- **Source review:** The exact v0.17.2 BAT has CRLF line endings and ASCII encoding. It uses the same current console for a direct synchronous Windows PowerShell 5.1 call. There is no start, cmd /c, ComSpec, recursive shell relaunch, or window-style switch. The repair PS1 contains no Start-Process, secondary CMD invocation, or process-window manipulation. Its read-only preflight returns through the PowerShell process; the BAT should then write CHECKPOINT PREFLIGHT 3, display the child output, and pause.
- **Conclusion:** The v0.17.2 wrapper reissue did not resolve the user-visible symptom. Do not claim that the symptom is fixed or that IP-010 has the same root cause as the earlier ComSpec incident. The present evidence still does not distinguish failure before BAT bootstrap, a PowerShell handoff that does not return, or a separate transient process/window.
- **Stop condition:** v0.17.2 is now superseded for use. Do not run v0.17.1 or v0.17.2 again, and do not select repair/install options on either package.
- **Required evidence:** Obtain the newest %TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.2_*.log and, if present, the matching *_preflight_*.txt. The main log's last checkpoint is decisive: no file suggests the BAT did not reach log creation (or the temp path cannot be inspected); CHECKPOINT MENU without a selection suggests it stopped at the menu; CHECKPOINT PREFLIGHT 2 without CHECKPOINT PREFLIGHT 3 means the BAT logged the launch but did not record PowerShell returning; CHECKPOINT PREFLIGHT 3 proves control returned to the BAT and the reported disappearing window must be investigated elsewhere.
- **How to retrieve:** In File Explorer, enter %TEMP% in the address bar, sort by Date modified, and find the newest file beginning LocalAI_NightlyBatchSamplerRepair_v0.17.2_. Preserve the matching main .log and preflight .txt; do not clean temporary files.
- **Target impact:** The reported option 1 is read-only. Package creation and the failed launcher attempt do not establish any change to C:\LocalAI. No repair was installed and no queue was built or run.
- **Next diagnostic:** Do not create another wrapper based on the same direct-launch pattern until the log identifies where execution stopped. If needed, run the existing BAT from a Command Prompt opened in its extracted folder so the parent console remains available, rather than adding another nested cmd /k wrapper.
- **Status:** Recurrence confirmed at the symptom level; technical root cause unresolved.


## IP-013 — No fresh v0.17.2 log; isolate BAT bootstrap (2026-12-23)

- **New evidence:** After the v0.17.2 attempt, the user checked the expected location and reports no newly created log; the newest matching log is from hours earlier. No preflight child-output file from the latest attempt was found or supplied.
- **Meaning:** In the exact v0.17.2 BAT source, the main log is the first file write after simple environment assignments and before the menu, menu input, path checks, or any PowerShell invocation. Absence of a fresh log therefore means either that this BAT did not execute through its initial logging commands, the user did not launch this exact revision, or the configured temp/log location was not writable or inspected. It is not evidence of a PowerShell preflight failure.
- **Stop condition:** Do not use v0.17.1 or v0.17.2 again. Do not create another repair wrapper using the same handoff path. Do not run repair/install or queue options.
- **New isolated probe:** LocalAI_BAT_Bootstrap_Diagnostic_v0.1.bat. It performs only simple CMD built-ins, attempts a log beside the BAT and a second log under TEMP, displays the write results, writes a PAUSE_REACHED marker, waits for a keypress, and then writes PAUSE_RETURNED. It does not call PowerShell, spawn another CMD, launch LocalAI, or modify C:\LocalAI. ZIP contains exactly this BAT. BAT SHA-256 cb824670d44455c0235c1276fe39dd73a3f410b3751b379e083c72e519b5ab80; ZIP SHA-256 b823775464404900ad846e67d45e2ea31dac0b9c0aa39f2369373e8768abae41.
- **Interpretation:** If both logs appear and contain PAUSE_REACHED, batch execution and pause were reached; PAUSE_RETURNED appears only after a keypress. If only the beside-BAT log appears, TEMP logging failed. If only the TEMP log appears, writing beside the BAT failed. If neither appears, verify that the exact diagnostic BAT was launched and that the folder/TEMP destinations are accessible; a fresh wrapper is not the next step.
- **Target impact:** The isolated probe does not touch the live workspace. No repair or queue action occurred.
- **Validation boundary:** Static format and ZIP checks passed. It has not been executed on Windows. The test is diagnostic, not a fix for the original launcher.

## IP-014 — generic Windows PowerShell handoff is confirmed working (2026-12-23)

- **Diagnostic:** `LocalAI_PowerShell_Handoff_Diagnostic_v0.2`, run from an extracted folder named `Neuer Ordner (4)`.
- **Observed timestamp:** 2026-12-23 23:38:23 (as recorded by the user's machine).
- **Results:** The BAT reached its bootstrap and menu; inline PowerShell `-Command` returned to the BAT with exit code 0 and its marker was found; the companion `-File` call returned with exit code 0; the companion script logged entry and exit; a temporary file write/read check passed; and the result screen was displayed.
- **Runtime identity:** Windows PowerShell 5.1.22621.4391 at `C:\\WINDOWS\\System32\\WindowsPowerShell\\v1.0\\powershell.exe`. The companion PS1 path contained spaces and was invoked successfully.
- **Interpretation:** This rules out a general inability of CMD to launch the configured Windows PowerShell executable, execute a companion PS1, write/read a temporary file, or regain control after these two synchronous calls. It does **not** prove that the v0.17.2 launcher itself executes correctly, that the v0.17.1 repair engine accepts its actual arguments, or that the repair preflight completes. The remaining fault is specific to the repair launcher's control flow, the actual repair-script invocation/arguments or execution path, or another window/process outside this generic test. The root cause remains unresolved.
- **Target impact:** The diagnostic does not access or modify `C:\\LocalAI`, the queue, model files, runtime, processor settings or fan settings. No repair was installed and no queue was built or run.
- **Stop condition:** Continue to treat the v0.17.1 and v0.17.2 repair launchers as superseded. Do not select repair option 2 or start queue work.
- **Next action:** Inspect the exact v0.17.2 BAT file that the user ran, then compare its menu/label flow and exact PowerShell argument line against the successful v0.2 diagnostic. Only after that source review should a targeted repair-script invocation probe be built. Do not issue another generic BAT/PowerShell wrapper.
- **Validation boundary:** This is user-machine runtime evidence for the isolated v0.2 diagnostic only. It is not validation of the repair BAT, repair PS1 or installation package.

## IP-015 — repair-specific preflight invocation isolated after generic handoff passes (2026-12-23)

- **Source files located:** The user identified two staged files under `Data/upload`; the exact Git blobs were found on branch `uploaderworkaround` at `AutomatedUploads/Data/upload/`:
  - `Apply_LocalAI_NightlyBatchSamplerRepair_Launcher_v0.17.2.bat`, 9,339 bytes, Git blob `8380242130a9b4304b3ed75adba32f5e2c88ebe3`.
  - `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1`, 25,086 bytes, Git blob `d691584705b9333b3cecb3c972cdf8b0f73b7b93`.
- **Generic handoff evidence:** IP-014 confirms Windows PowerShell 5.1.22621.4391 successfully completed direct `-Command` and companion `-File` handoffs, including a PS1 path containing spaces, temporary-file write/read, exit code 0 and return to the same parent BAT.
- **Source inspection:** v0.17.2 option 1 directly invokes the explicit Windows PowerShell 5.1 executable with `-File "%REPAIR%" -WorkspaceRoot "%WORKSPACE%" -PreflightOnly`, synchronously and in the current console. The repair PS1's preflight path reads the three target files, validates known Git blob identities, parses/builds candidate content in memory, and exits at the `$PreflightOnly` branch. It has no `Start-Process`, nested CMD, secondary PowerShell invocation or console/window manipulation before that exit. The later nested PowerShell invocation at line 318 is inside the guarded APPLY/install path, after the preflight exit, and is not reached by option 1.
- **Expected script outcomes:** The PS1 writes `PREFLIGHT ONLY: no files were changed.` and exits 0 after successful checks. Its outer catch prints `REPAIR BLOCKED: <reason>` and exits 1 for a caught failure. Both should be captured in the parent BAT's child-output file when the process returns.
- **Conclusion:** The source review has not identified a defect that explains a disappearing CMD-sized window. IP-014 rules out a generic PowerShell launch failure, but does not prove this actual repair preflight runs correctly. Root cause remains unresolved pending repair-specific runtime evidence.
- **New probe package:** `LocalAI_SamplerRepair_PreflightProbe_v0.3.zip` contains a single-purpose BAT and instructions. It keeps the exact v0.17.1 repair PS1 as a required companion, checks the expected paths, pauses before invocation, executes only the same read-only `-PreflightOnly` command, logs immediately before and after the call, captures child output, and pauses again. It contains no menu, subroutine, regression mode, APPLY path or queue action.
- **Probe static verification:** BAT encoded as ASCII/CRLF; exact PowerShell executable and argument list checked; forbidden secondary-shell/install paths absent; before/after checkpoints present; ZIP CRC and archive/source byte identity pass. BAT SHA-256 `c1d80fe0e3553b6a76cc1a3f06f97110195fc7e79cbb2a4e2c5a796d4d0bacaf`; ZIP SHA-256 `e5f1ef04a5ba928126c574cdd6a10dadc64a789005da79aab1d8dbf7c7b6db48`.
- **Validation boundary:** Probe has not yet been run on Windows. It is a diagnostic artifact, not a confirmed fix or installer qualification.
- **Target impact:** Source retrieval and static inspection do not touch `C:\\LocalAI`. Probe option is read-only and contains no install branch. No repair has been installed and no queue built/run.
- **Next action:** Put the v0.3 BAT beside the exact v0.17.1 PS1 and run it once. Upload the newest matching main `.log` and `_child.txt` from `%TEMP%`. If both BEFORE and AFTER markers appear, the child log will identify the repair engine's exact preflight result. If BEFORE appears without AFTER, the actual repair invocation is the first demonstrated boundary that fails. Do not use old installer options 2 or 3; do not start queue options.

## IP-016 — v0.17.1 repair patch anchor fails under Windows PowerShell 5.1 due to Unicode source decoding (2026-12-23)

- **Observed target result:** The v0.3 isolated probe reached the exact repair invocation, then returned exit code 1. The child output reported that the plan and NightlyQualification candidates had been prepared, followed by: `REPAIR BLOCKED: Patch anchor count for sampler regression coverage was 0; expected exactly one. No files have been written.`
- **Process boundary:** The v0.3 main log contains both `EXACT_REPAIR_PREFLIGHT_CALL_BEFORE` and `EXACT_REPAIR_PREFLIGHT_CALL_AFTER EXIT_CODE=1`. This proves the actual repair script ran and returned normally. The earlier transient-window report was not evidence of a PowerShell handoff failure; the isolated handoff works.
- **Root cause:** The v0.17.1 repair PS1 is UTF-8 without a BOM and contains the non-ASCII multiplication character `×` inside the multiline old/new test-source patch block. Windows PowerShell 5.1 can decode a no-BOM script using the active ANSI code page. The target regression file is separately loaded with `[System.IO.File]::ReadAllText` (UTF-8). The anchor therefore contains a differently decoded character and the exact string match returns zero. The replacement block also contains the same character, so merely bypassing the first comparison would risk writing corrupted text into the test.
- **Correction:** New engine `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.2.ps1` uses short, unique ASCII-only anchors and ASCII-only inserted test code. It inserts the new assertions before the existing 80-job assertion without replacing that existing Unicode-bearing line. The script's remaining diagnostic text was also changed to ASCII, making its no-BOM decoding unambiguous. Existing source Git-blob baselines, plan values, validation, backup, atomic replace, regression and verified rollback logic are retained. The probe remains read-only and calls only `-PreflightOnly`.
- **New package:** `LocalAI_SamplerRepair_PreflightProbe_v0.4.zip`, branch `uploaderworkaround`, path `AutomatedUploads/Data/upload/`. ZIP contains the v0.4 BAT, corrected v0.17.2 PS1 and README. GitHub commit: `cf673b87271c4847d16ca55da8fb66d7feb48066`. ZIP blob `e5f9b1a6071eaad9c3b9beaea38e7929f1d127bb`; PS1 blob `a6ae352c63ff52125dcc2f26e648f65503b0ff5f`; BAT blob `ef82eb4cf18e875cd76a9d146749482bf284db45`.
- **Static verification:** Corrected PS1 contains no non-ASCII characters. Both target insertion anchors occur exactly once in the known baseline regression file. The BAT uses the exact synchronous `powershell.exe -File ... -WorkspaceRoot C:\\LocalAI -PreflightOnly` command, with before/after markers and child-output capture; it contains no secondary shell or installation path. ZIP local headers, entry CRCs, entry sizes, central directory offsets and EOCD were validated in memory. Target Windows PowerShell 5.1 execution remains pending.
- **Target impact:** v0.3 stopped before the `PreflightOnly` success exit because the test candidate could not be constructed. It explicitly reports no files written. No destination files, backups, queue, model/runtime, power or fan settings were changed.
- **Next action:** Retire v0.17.1 PS1 and old v0.17.1/v0.17.2 launchers. Run v0.4 package only, once, and upload the newest main `.log` and `_child.txt`. Do not use the APPLY path or queue options until all three candidates are prepared and the read-only preflight returns zero.
- **Recurrence status:** Source-level cause identified and corrected; the corrected engine still requires target Windows PowerShell 5.1 preflight and regression validation.
\n\n## IP-017 — v0.4 preflight passed; output encoding hazard corrected before APPLY (2026-12-24)\n\nThe target Windows PowerShell 5.1 run of the v0.4 read-only probe returned exit code 0. All three exact v0.17.0 baselines were recognised; all three candidates were prepared; all eight model-specific speculative sampler definitions had explicit numeric parameters; and both candidate scripts parsed. The user log ended with `PREFLIGHT ONLY: no files were changed.` The recognised blobs were plan `9803c807a182d77cf1e24a2cdcc18f51ee77f19d`, engine `fa629f5b091eca6c8d49acb1f8affa8191d7e9e8`, and test `6653ee4644160261d025be3fbc1171b8bdf71464`.\n\nThis proves the v0.17.2 read-only candidate-preparation path on target Windows PowerShell 5.1. It does not validate APPLY or the write/regression path. No LocalAI destination file, backup, queue, model or runtime was changed by the preflight.\n\n**Second encoding exposure:** v0.17.2 wrote all three candidates using UTF-8 without BOM. The regression-test candidate contains two `×` characters in its existing 80-job assertion message. Although its candidate parses in memory, the installed test would later be invoked using Windows PowerShell 5.1 `-File`; without a BOM, those characters may be decoded through the active ANSI code page. This could corrupt the displayed assertion text. The NightlyQualification candidate is ASCII-only, but a consistent output policy is safer.\n\n**v0.17.3 prevention:** the new engine writes modified PowerShell files as UTF-8 with BOM, verifies the BOM bytes on each temporary file before replacement, and adds regression assertions for the installed NightlyQualification and running test script BOMs. The JSON plan remains UTF-8 without BOM. The engine source is itself BOM-prefixed and ASCII-only. Backup verification, atomic replacement, regression execution and rollback are retained.\n\n**v0.5 probe package:** current staging branch `uploaderworkaround`, head `db2ec2cfe93c57b24030c19ae313b83164c7c5d0`; ZIP `LocalAI_SamplerRepair_PreflightProbe_v0.5.zip`, blob `5e471da11441a74d6ac114418dd6f8b6012561f2` (31,498 bytes); engine blob `e9875e5f00393f2f21754318315b7d6e3f21c545`; BAT blob `c1ec3bc340623d16257d9e00a6f19cf1d8c72aa2`.\n\nThe first draft of the v0.5 ZIP had an incomplete central-directory header and was replaced before release. The final archive was validated entry-by-entry: local and central signatures, names, offsets, byte sizes, CRCs, directory boundaries and EOCD all pass. Only the corrected ZIP at the current branch path is valid.\n\nThe v0.5 BAT invokes only `-PreflightOnly`. Its target Windows run is pending. Do not APPLY or build/run the queue until v0.17.3 preflight passes. The next install artifact must be a BAT-first package with an explicit APPLY prompt; do not ask the user to execute raw PowerShell.

## IP-018 — v0.5 BAT used LF-only line endings; v0.6 corrected (2026-12-24)

- **Observed target report:** The user double-clicked the v0.5 probe and reported the same brief CMD-sized window that immediately closed, with no visible preflight.
- **Root cause in the package created here:** The v0.5 BAT was generated with LF-only line endings (93 LF, zero CR). It should have used Windows CRLF. This was directly confirmed by fetching the exact staged BAT blob. This is a concrete packaging defect in our artifact, not evidence of user error or hostile interference. It is a plausible explanation for CMD's failure to process the batch file as intended; Windows execution of the corrected file remains the definitive test.
- **Correction:** v0.6 reuses the same read-only v0.17.3 preflight logic and companion engine, but the BAT is ASCII with 93 CRLF line endings and zero lone LF. The README explicitly warns not to convert line endings.
- **Current package:** `LocalAI_SamplerRepair_PreflightProbe_v0.6.zip`, staging branch `uploaderworkaround`, branch head `e7dce6edcd7ee5e4bf38fadc076ba7a7438fcc29`, ZIP blob `260d64dec5c53f817e43153622f044edc3b0d4b3`, size 31,642 bytes. BAT blob `023be9eee28435d28740cad44d592619a58a140b`. It contains the unchanged BOM-prefixed v0.17.3 engine blob `e9875e5f00393f2f21754318315b7d6e3f21c545`.
- **Package revalidation:** The staged BAT was fetched back and confirmed as CRLF (93 CR / 93 LF / 0 lone LF). The fetched ZIP was decoded and all three local and central records, offsets, sizes, CRCs, and EOCD were checked. The engine still has its BOM and UTF-8-with-BOM write policy. No target Windows execution has yet occurred.
- **Superseded artifact:** Do not use v0.5. Its BAT has LF-only line endings. Use only v0.6 for the next read-only check.
- **Safety:** v0.6 calls only `-PreflightOnly`; it does not apply changes, create backups, replace files, build/change the queue, load a model, or run inference. No LocalAI workspace files have been changed by these repeated probe launches.
- **Next step:** Run v0.6 once, then inspect its main log and child log. If the window still disappears, stop issuing new BATs and switch to a persistent, user-opened Command Prompt diagnostic so the console cannot vanish before the error can be read. Do not APPLY or run the benchmark queue.


## IP-019 — v0.6 still disappears on double-click; switch to persistent CMD (2026-12-24)

The user reports that v0.6, which was staged with CRLF line endings and independently re-fetched/revalidated, produces the same brief window disappearance when double-clicked. This confirms the visible launch symptom persists, but does not establish whether the BAT starts, reaches its first logging write, or invokes PowerShell. No new v0.6 log was provided in this report. No evidence points to a failure inside the v0.17.3 repair engine because the process boundary has not yet been observed.

**Stop issuing new BAT/ZIP variants.** The next diagnostic must avoid the disposable double-click console: open the extracted v0.6 folder in File Explorer, focus the address bar, enter `cmd`, then in the persistent Command Prompt run `call "Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.6.bat"`. The existing console should remain available after the batch returns, preserving any parse or runtime error. Capture the complete visible output. This still invokes only the v0.17.3 `-PreflightOnly` path; no APPLY, queue, model or inference action is permitted.

The user previously secured copies of the relevant files. Do not request a new archive upload for this diagnostic. Do not infer hostile interference from repeated launch failures; the prior v0.5 LF-only line-ending defect was confirmed in our own generated file, while the cause of the v0.6 symptom remains unresolved.


## IP-020 — v0.6 CMD parse failure caused by parentheses in extraction path (2026-12-24)

- **Exact target evidence:** The user ran `call "Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.6.bat"` from `C:\LocalAI\Data\upload\Neuer Ordner (3)` in a persistent Command Prompt. The BAT displayed its banner and then Windows CMD returned the German syntax error: `"\Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1" kann syntaktisch an dieser Stelle nicht verarbeitet werden.`
- **Root cause:** v0.6 contains parenthesised `IF ... (` blocks. Inside the missing-repair-script block, it expands and echoes `%REPAIR%` without quotes. `%REPAIR%` contains the extraction directory `Neuer Ordner (3)`; CMD parses the expanded closing parenthesis as command-group syntax, terminating the block incorrectly. PowerShell is never started. The error is entirely consistent with the user's exact path and visible stopping point.
- **Correction:** v0.7 removes all parenthesised IF blocks and uses single-line IF/GOTO checks plus labels. It keeps the same fixed workspace, the same BOM-safe v0.17.3 engine, and the exact read-only `-PreflightOnly` invocation. The PS1 remains a companion file beside the BAT.
- **Current package:** `LocalAI_SamplerRepair_PreflightProbe_v0.7.zip`, staging branch `uploaderworkaround`, branch head `866125175620f1ec85a6e859d3d1b49029b6a02a`; ZIP blob `8eef4213414833661c64c75b6ea5c8cb47cba4c2`, size 31,905 bytes; BAT blob `ec0d65203269a2286c857a172c2f58e048f81d06`; companion engine blob remains `e9875e5f00393f2f21754318315b7d6e3f21c545`.
- **Static validation after fetch-back:** BAT has 111 CRLF pairs, zero lone LF, and zero parenthesised IF blocks. The fetched ZIP has three entries and validates local/central signatures, offsets, names, sizes, CRCs, directory boundaries and EOCD. The companion engine is BOM-prefixed and contains the UTF-8-with-BOM output policy.
- **Execution status:** v0.7 has not been run on Windows. It only runs read-only preflight. No APPLY, file replacement, backup creation, queue build/change, model load or inference is permitted yet.
- **Next:** Use only v0.7, extracted to any folder including one with spaces or parentheses. If the error recurs, keep using the persistent Command Prompt and capture the complete output. Do not create another launcher until the result is understood.


## IP-021 — nightly queue build blocked by missing plan DisplayName (2026-12-24)

- The user reported that the v0.8 guarded sampler repair installer completed successfully on Windows. The installer/regression step is therefore user-confirmed passed. No queue was built or executed by that installer.
- The active standalone benchmark queue was reported empty following its earlier successful clear. The user then selected Workbench option 9 (Build nightly qualification queue) and received the Windows PowerShell strict-mode exception: `Die Eigenschaft "DisplayName" wurde für dieses Objekt nicht gefunden`.
- Source inspection confirmed the exact defect: `NightlyExperimentPlan.json` declared `PlanId`, `TargetRunCount=80`, and the expected superseded PlanHash, but omitted the `DisplayName` property. `Build-NightlyQualificationQueue` accessed `$plan.Matrix.DisplayName` directly while constructing the new `NightlyPlan` metadata object. Under StrictMode 2.0, the missing property throws before `Save-StandaloneQueue` is reached. Because the active queue was empty, there was no superseded queue to archive, and no replacement queue was saved.
- `New-LocalAINightlyQueuePlan -CreateLaunchProfiles` executes before that failing line. It may have created the planned model-specific `CONTROL-CTX3072` and `SPEC-A-CTX6144` context variant JSON profiles for eligible models. Those are intended immutable one-factor launch profiles, not queue jobs; the next build validates and reuses matching existing variants.
- Corrective source change: add `DisplayName: LocalAI Nightly Qualification (80 Jobs)` to the plan JSON and add a regression assertion that requires a non-empty plan DisplayName. PR source changes are committed on this draft branch. No queue-engine redesign is required.
- Targeted local hotfix package staged on `uploaderworkaround`: `LocalAI_NightlyPlan_DisplayName_Hotfix_v0.1.zip`. It updates only the plan JSON and regression test; creates SHA-256-verified backups; preserves JSON UTF-8 without BOM and PowerShell UTF-8 with BOM; verifies installed candidates; runs the Windows PowerShell 5.1 regression test; and rolls back changed files on failure. BAT CRLF and ZIP entry CRCs were verified after fetch-back. The hotfix has not yet been executed on target Windows.
- Next: apply the hotfix, close/reopen the Standalone Model Benchmark Workbench, retry option 9, confirm the queue contains exactly 80 jobs with a new PlanHash, then run option 10. Option 11 remains blocked until the current PlanHash preflight is READY or READY_WITH_WARNINGS.


## IP-022 — DisplayName hotfix v0.1 literal-anchor mismatch; structural v0.2 replacement (2026-12-24)

- User ran the v0.1 hotfix. It passed the 80-job target and approved superseded-PlanHash checks, then stopped with `Plan identity anchor count was 0; expected exactly one.` This happens before the APPLY confirmation, backup creation or file replacement. The active queue was not touched.
- The exact local plan bytes were not supplied, so the character-level reason the PlanId line did not match the v0.1 literal anchor is not independently known. The repair engine does parse and reserialize the plan through `ConvertFrom-Json` / `ConvertTo-Json`; relying on an exact source-text line after that transformation was an unnecessary brittle assumption. v0.1 is retired.
- Rebuilt v0.2 uses the already-parsed JSON object: it validates TargetRunCount=80, the approved SupersedesPlanHash, a non-empty PlanId, four model definitions and five launch conditions; it adds DisplayName through `Add-Member`; serializes the object; then reparses and verifies the expected metadata and superseded-plan identity. No exact PlanId line text is required.
- Regression-test insertion uses a unique semantic 80-job assertion regex, not an exact whole-line string.
- Fetch-back static checks: PowerShell companion has exactly one UTF-8 BOM; BAT has 36 CRLF and zero bare LF; ZIP has three entries, verified central directory/EOCD, offsets and per-entry CRC32. Structural simulation against the known no-DisplayName plan (Git blob `5cf175828f17203fd651d3d4e64f6fa762a7354d`) preserved TargetRunCount and SupersedesPlanHash and added the DisplayName. The regression insertion regex matched exactly one expected line in the known test source.
- **Still untested on target Windows:** v0.2 has not yet run under Windows PowerShell 5.1. Do not claim parser/runtime success from these static checks.
- v0.2 package: `LocalAI_NightlyPlan_DisplayName_Hotfix_v0.2.zip` on `uploaderworkaround`. It changes only NightlyExperimentPlan.json and Test-NightlyBatchRevision.ps1, creates verified backups, uses JSON UTF-8 without BOM and PowerShell UTF-8 with BOM, verifies installed candidate hashes, runs the regression test, and rolls back on failure. It does not touch the queue or launch variants.
- Next after v0.2 passes: close/reopen Workbench, retry option 9 (expect 80 jobs and new PlanHash), then option 10. Option 11 remains blocked until READY or READY_WITH_WARNINGS.


## IP-023 — first real nightly benchmark interrupted by missing QueueWaitSeconds (2026-12-24)

The user reported that option 10 preflight completed, but option 11 interrupted on its first real job after Gemma 4 26B A4B loaded and passed runtime/model identity verification. The exception was a strict-mode property-not-found error for `QueueWaitSeconds`. Source review identified the exact defect: `Add-StandaloneQualificationIndexRecord` read `$RunRecord.QueueWaitSeconds` directly, but `Invoke-StandaloneQueueJob` did not create that property on its run record. The evidence-index failure correctly caused a fail-closed batch interruption; this was not a model-load failure.

The old preflight validated launch, smoke inference, context/output budgets, queue identity and cooldown handling, but did not exercise or verify the post-run qualification-index contract. The source repair now calculates `QueueWaitSeconds` from the queued job's `AddedAt` timestamp to job start, stores it on the run record, reads it with `Get-NightlyObjectValue` defaulting to null for legacy records, and adds a source-contract check to option 10 preflight. Regression assertions were added for the field, safe index read and preflight check.

The saved run JSON/text are written before the qualification-index append. The queue attempt checkpoint also stores the run JSON path. Therefore, inspect the first interrupted job's saved attempt record before using option 5 or option 11. Determine from its recorded status, stage completion, runtime stability and final output whether the inference completed and can be reindexed, or whether only that job needs a deliberate retry. Do not clear or rebuild the 80-job queue; the remaining 79 jobs are still Pending unless the local queue shows otherwise.

A guarded BAT-first repair package is prepared as `LocalAI_NightlyQueueWaitSeconds_Hotfix_v0.1.zip`. It targets only `Launcher/Modules/StandaloneBenchmarks/run.ps1`, `Launcher/Engine/Benchmarks/NightlyQualification.ps1` and `Tests/Benchmarks/Test-NightlyBatchRevision.ps1`; creates SHA-256-verified backups; preserves UTF-8 BOM/line-ending state; performs PowerShell parser checks; runs the Windows regression test; and rolls back on failure. It does not touch the active queue, run records, models, launch profiles or runtime. Static preparation and ZIP checks are complete; target Windows PowerShell 5.1 execution remains required. After installation, rerun option 10 so the new source-contract check is included in the current preflight report.


The v0.1 repair package also includes BAT option 3, a read-only inspector for interrupted attempts. It reads the latest attempt's run JSON, checks RunId/QueueJobId/PlanHash identity and reports saved status, stage completion, runtime stability and output-file presence. It does not alter the queue or evidence.

## IP-024 — verified recovery path for the first saved completed nightly run (2026-12-24)

The first option-11 Gemma job completed inference with `Status=Completed`, `StageSuccess=Completed`, `OutputIntegrityStatus=Complete`, `RuntimeStability=Stable`, `BatchDisposition=Continue`, no truncation and a saved final output. The runner then failed while appending the qualification index because `RunRecord.QueueWaitSeconds` was absent. The saved run JSON is written before indexing, so its `EvidenceIndexStatus=NotApplicable` and null `QualificationIndexPath` are pre-index values; they do not by themselves mean the inference was rejected.

A BAT-first package `LocalAI_NightlyQueueWaitSeconds_Hotfix_v0.2.zip` is prepared. It retains the source repair from v0.1 and adds a guarded recovery option. Recovery proceeds only when exactly one queue job is Interrupted and its latest attempt's saved evidence matches the exact RunId, QueueJobId, PlanHash, model, scene and preset; the run is Completed, stage completed, output integrity Complete, runtime Stable, non-truncated with non-empty output; output SHA-256 matches; run text exists; and post-run idle is complete. It then creates verified backups, appends or verifies exactly one qualification-index record, updates the saved run JSON's index status/path, and marks only that queue job and latest attempt Completed. It does not call the model or repeat inference. All other queue entries and IDs remain unchanged. Readback verification and rollback are included.

Package static checks: ZIP CRCs pass; BAT is CRLF-only; PowerShell source is ASCII-only; source insertion anchors match the original PR baseline exactly once. Windows PowerShell 5.1 parsing, source installation and regression execution remain pending on the target machine. The package must first pass BAT option 1, then install via option 2 with APPLY. Run Workbench option 10 again, then use BAT option 4 and type RECOVER only if the displayed candidate identity matches the first saved run. Confirm queue status shows one completed job and 79 pending, then run Workbench option 11. Do not rebuild or clear the queue.


## IP-025 — recovery atomic-replacement path defect (2026-12-24)

The user invoked recovery for the first Gemma benchmark and confirmed the exact RunId/model/scene/preset. Recovery verified the saved inference (Completed, Complete output integrity, Stable runtime, matching output SHA-256), created backups, then failed while replacing the existing run JSON. The recovery transaction restored the active queue and run JSON from verified backups and removed the newly created qualification index. Thus no partial recovery was committed; the first job remains Interrupted and the other 79 entries remain untouched.

The v0.2 recovery helper used `[System.IO.File]::Replace($temp,$Path,$null)`. The v0.3 utility changes this to a unique, valid same-directory replacement-backup path, with cleanup and a local restore attempt on failure, while retaining the outer verified rollback. The source repair itself was already installed: BAT option 2 took the already-patched fast path and ran the regression suite without writing source files. That path deliberately does not request APPLY because no source change is made; v0.3 makes this explicit in its console output and menu text.

Prepared `LocalAI_NightlyQueueWaitSeconds_Hotfix_v0.3.zip`. It is a recovery-utility correction; it does not re-install or modify the active queue, run JSON, qualification index, models, launch profiles or runtime during preflight/verification. BAT option 1 performs read-only candidate/parser checks; option 2 verifies installed source markers and runs the regression test (or asks for APPLY only if source files actually need changing); option 3 is read-only inspection; option 4 performs strict one-job recovery after explicit RECOVER. Archive CRCs pass, BAT line endings are CRLF-only, PowerShell source is ASCII-only, and the prior v0.2 patch source is retained. Target Windows PowerShell 5.1 execution of v0.3 remains pending.

Next: extract v0.3; run option 1, then option 2 and require regression PASS; run option 4 and confirm the same Gemma RunId before typing RECOVER. Verify queue Completed=1, Pending=79, Interrupted=0; then use Workbench option 11. Do not rebuild or clear the queue.
