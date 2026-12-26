# LocalAI installer and evidence-upload failure catalog

**Purpose:** Record concrete packaging, installer, PowerShell-test and upload-bootstrap failures so future patches can check for known failure modes before a package reaches the user. This is a living log. Add new cases with the exact error, affected package/version, failure stage, root cause, correction and recurrence status.

## Current assessment

Three consecutive failed NightlyPreflight repair-package attempts exposed three different defects in the newly authored repair/test packages. They share a broader process weakness: package-level regression tests were not executed end-to-end in the target Windows PowerShell 5.1 environment before delivery. They were not evidence of corruption or damage in the user's pre-existing LocalAI installation. Each reported installer failure occurred during pre-apply validation, before target replacement.

Do not collapse the individual causes into one generic error. Track them separately because each requires a different guard.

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


### IP-007 — installer compatibility baseline omitted previously delivered file snapshots (2026-12-26)

- **Package:** LocalAI Integrated Execution Campaign v0.5.
- **Observed error:** The installer rejected exact local files whose SHA-256 values were not present in the corresponding path-specific compatibility arrays.
- **Stage:** Pre-apply file compatibility validation. The early rejection explicitly stated that no files had been modified.
- **Cause:** The workspace contained legitimate snapshots from previously delivered packages and a read-only local collection, but the current installer's compatibility record did not yet include all those exact variants. The evidence does not indicate file corruption.
- **Correction:** Added six path-scoped SHA-256 values from the read-only collector and the exact v0.7 Benchmark Menu diagnostic hash. The sources, byte lengths, exact paths and protected v0.17.0 pair fingerprints are recorded in [INSTALLER_HASH_COMPATIBILITY_LEDGER_2026-12-26.md](INSTALLER_HASH_COMPATIBILITY_LEDGER_2026-12-26.md). No global hash bypass was added.
- **Verification:** GitHub Actions run #95 (`51884242817`) passed for source commit `d72d88119d66ff9fb80134123c4ea8d6ff20ab20`. A subsequent user-machine run advanced past hash validation and detected the exact v0.17.0 pair.
- **Recurrence status:** The known snapshots are now documented and path-scoped. Future hash additions require the same provenance and verification process; do not add a fingerprint based only on a console error.

### IP-008 — v0.17.0 preserved-pair diagnostic misclassified its legacy cooldown helper (2026-12-26)

- **Package:** LocalAI Integrated Execution Campaign v0.5.
- **Observed error:** The user-machine installer passed the exact v0.17.0 runner/module pair check and the cooldown/nightly contract-marker check, but failed `v0.6 adaptive pacing is not layered over the v0.17.0 cooldown gate`.
- **Stage:** Post-install regression diagnostics. The installer reported that it was attempting rollback of only files changed by the attempt.
- **Root cause:** The check treated the presence of `Wait-StandalonePostRunCooldown` as evidence of a v0.6 pacing overlay. Inspection of the exact protected v0.17.0 runner showed that this is its own saved post-run cooldown function and is called by its queue-resume and job-completion paths. The v0.6 adaptive helper `Get-LocalAIThermalPacingDecision` is not called by that runner.
- **Correction:** Replaced the text-presence test with a PowerShell AST contract check. The v0.17 branch now requires the legacy cooldown function definition, its command invocation, and a call to `Get-LocalAIThermalCooldownDecision`; it rejects an actual command call to `Get-LocalAIThermalPacingDecision`. Comments do not count as command calls. The protected v0.17.0 runner/module bytes were not changed. The installer also recognizes the exact previous v2 diagnostic hash as a path-scoped baseline.
- **Regression guard:** Added a Windows PowerShell 5.1 CI step with a legacy cooldown fixture, an actual adaptive-pacing call fixture, and a comment-only helper-name case.
- **Verification:** GitHub Actions run #100 (`51885242401`) passed, including the new AST regression step, all existing campaign/matched-pipeline/preset/thermal diagnostics, installer build/preflight and installer lifecycle tests (clean install, no-op second install, injected interruption and file-state rollback). The rebuilt 43-file payload matched its manifest.
- **Rollback note:** The earlier user-machine console excerpt confirmed rollback was attempted but did not include final rollback verification. The corrected package has not yet been run on the user's machine.
- **Recurrence status:** Source defect and regression test corrected; awaiting target-machine installation verification. This incident is separate from IP-007 and does not justify weakening hash validation.


### IP-009 — local Execution Campaign source variants remain outside installer compatibility baseline (2026-12-26)

- **Package:** LocalAI Integrated Execution Campaign v0.5.
- **Observed error:** On two user-machine attempts, the installer reported `Unsupported workspace file version(s)` for `Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` and `Launcher/Modules/ExecutionCampaign/run.ps1`. Both console reports explicitly stated that no workspace files had been modified.
- **Stage:** Pre-apply workspace compatibility validation.
- **Exact local evidence:** The user supplied the two workspace files in `LocalAI-Blocked-Source-Files.zip`. Engine: 211,053 bytes, SHA-256 `bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5`, normalized Git blob `281487d1d0374e0b439e5598e30d6d43a5097a08`. Module runner: 12,741 bytes, SHA-256 `a28abfd5a12c41a031f7011d3e7b2b8494bd5432a4266ea8def449e7dfcf1b34`, normalized Git blob `bcf1a9686f44297115ffc21aeb8acce434a19071`.
- **Comparison:** Neither normalized local Git blob matches PR #8 head source blobs `08d5736e3e25530adc030a01ae0b34806af7bcf4` / `0c2c75f90efc87261d94c8e5a5f4aef262897d4f`, nor the checked `execution-campaign-v0.5-integrated` branch snapshots. CRLF was normalized before SHA-1 calculation; line endings alone do not explain the difference.
- **Why the prior correction did not resolve it:** The earlier patch added the PR #8 package-source Git blob IDs. Its lifecycle regression staged the package's own versions in the disposable target before invoking the installer. The regression therefore proved acceptance of package source, not acceptance or safe migration of the supplied local variants. The package was incorrectly described as resolving the user's local error.
- **Likely contributing process issue:** The operator suspects accumulated partial progress from approximately 10–20 interrupted/truncated chat sessions, with later sessions continuing from earlier partial work. The same engine's repository history includes explicit truncated-helper, duplicate-brace, and orphaned-fragment repairs during Qwen3.6 development on 2026-12-25. This is corroborating context, not proof of the number of chats or the provenance of the exact supplied files.
- **Correction/status:** Provenance is RESOLVED to the exact historical tree at commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`. PM has approved adding the two exact Git blob identities as path-scoped compatibility baselines. The implementation and corrected historical/negative regression are on PR #8; exact-head Windows PowerShell 5.1 CI is pending.
- **Regression required:** The lifecycle test must begin with the exact `ee71e65` historical engine and runner files copied from a dedicated historical checkout into a disposable canonical-main workspace. The installer must replace them with the package hashes. A second disposable target uses a deliberately modified historical file and proves rejection with every workspace file path and SHA-256 unchanged. The former package-source-copy test was inadequate and is removed.
- **Safety/governance:** No target files were modified by either reported attempt. Do not rerun installation until the two variants are individually traced and reconciled. PR #8 remains open/unmerged; PR #7 remains untouched.
- **Recurrence status:** OPEN — do not weaken fail-closed hash validation. See [the full incident report](EXECUTION_CAMPAIGN_SOURCE_PROVENANCE_INCIDENT_2026-12-26.md).


#### IP-009 evidence update — exact historical source pair identified (2026-12-26)

The supplied local files have now been matched to **the same exact repository tree**, commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08`:

- Engine Git blob: `281487d1d0374e0b439e5598e30d6d43a5097a08`.
- Execution Campaign module runner Git blob: `bcf1a9686f44297115ffc21aeb8acce434a19071`.

The subsequent approved changes are narrow and identifiable:
- `b4e0d8465ad98081f15e98b5c77e670978eab69d` adds the shared JSON utility import/validation to the engine.
- `32f6331d79a98cf460cd8bbecd19c4912506c4f3` removes the Qwen3.6 approval dependency from legacy option 9.

This resolves provenance for these two files and shows they are a consistent pre-fix source pair, not arbitrary chat fragments. The wider interrupted-chat hypothesis remains unverified and may concern other workspace files.

**PM decision and implementation authorization (2026-12-26):** PM approved the exact historical engine blob `281487d1d0374e0b439e5598e30d6d43a5097a08` and module-runner blob `bcf1a9686f44297115ffc21aeb8acce434a19071` for their respective path-specific compatibility arrays, and approved the corrected installer lifecycle regression. See [PM decision on PR #8](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8094851807). The implementation uses a checkout of commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08` as the disposable historical source fixture and includes a separate altered-file rejection test that verifies all workspace file paths and SHA-256 values remain unchanged. Windows PowerShell 5.1 run [#116](https://github.com/ianbencher-hash/localai/actions/runs/51960517907) completed successfully on executable/test/workflow head `89e7873abf1674c20df976b6f0329fd51e1074a7`; the lifecycle suite reported 244 passing assertions.

**Current status:** Historical provenance RESOLVED; compatibility acceptance APPROVED; repository implementation and tests committed on PR #8; run #116 SUCCESS (244 lifecycle assertions). The follow-on documentation-only commit does not change the executable/test/workflow files validated by run #116. No target installation, whole-directory replacement, or merge is authorized.
