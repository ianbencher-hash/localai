# Handoff — Nightly Batch Revision v0.17.0 and BAT Launcher Diagnosis

**Snapshot:** 2026-12-23  
**Repository:** [ianbencher-hash/localai](https://github.com/ianbencher-hash/localai)  
**Active branch:** `codex/nightly-batch-revision-2026-12-23`  
**Pull request:** [PR #2 — Revise nightly batch: model-level token caps and critical-only interruption](https://github.com/ianbencher-hash/localai/pull/2)  
**Current user workspace:** `C:\LocalAI`  
**Status:** Draft PR only. Not merged. Not installed. Regression tests not executed on the user's Windows machine.

## 1. Instructions for the next chat

Continue the existing LocalAI engineering task; do not restart the project design or ask the user to repeat information contained here or in the linked repository documents.

Read these authoritative documents first:

1. [Shared Chat Context](../Documentation/LOCALAI_SHARED_CHAT_CONTEXT.md) — project mission, fixed constraints, compute/thermal policy, architecture, user workflow requirements and current project-wide state.
2. [Installation and Qualification Recovery, 2026-12-23](../Documentation/LOCALAI_INSTALLATION_AND_QUALIFICATION_RECOVERY_2026-12-23.md) — detailed source history, repair context, recovery precautions and current qualification boundary.
3. [Nightly Batch Revision Specification, 2026-12-23](../Documentation/NIGHTLY_BATCH_REVISION_SPEC_2026-12-23.md) — approved v0.17.0 design and rationale.
4. [Installer and Evidence-Upload Failure Catalog](INSTALL_PACKAGE_FAILURE_CATALOG.md) — incident history. IP-007 records the current BAT launcher investigation.
5. Review the current source files on the active branch, not only the prose documents. Repository state and the user's installed `C:\LocalAI` state are different things.

This handoff is a navigation and state document. If a discrepancy appears, inspect the latest source/commit and report the conflict; do not silently assume either the prose or installed workspace is current.

## 2. User interaction requirements

The user is technically experienced in specialised areas and has some HTML, PHP and general computer knowledge, but is not comfortable executing or editing PowerShell scripts or coding. This is a narrow coding-capability boundary, not general computer illiteracy.

**Every LocalAI workflow intended for the user must be BAT-first.** Provide a double-clickable `.bat` launcher for installers, repairs, diagnostics and tests that call PowerShell or another runtime. It should provide paths/defaults, numbered choices where appropriate, visible errors, and pause-on-exit behaviour. Do not give raw PowerShell commands as the normal user execution instructions. Keep implementation scripts editable and documented internally, but do not make the user operate them directly.

The user values exact distinctions between:
- static inspection versus execution;
- repository/PR state versus the live Windows installation;
- a successful generation versus schema validity, semantic quality and task success;
- confirmed facts versus claims and unverified assumptions.

Avoid claims of successful Windows validation unless the user supplies evidence from the target device. Do not ask them to re-provide known hardware, workspace or UX constraints.

## 3. Immediate active task: diagnose the v0.17.0 BAT menu exit

### User-reported sequence

- The user double-clicked `Apply_LocalAI_NightlyBatchRevision_v0.17.0.bat` and selected option **1** (read-only preflight), then separately option **3** (regression test only).
- Both attempts appeared as a brief console/window and closed before useful output could be captured.
- The original BAT statically inspected in the PR includes pause/error paths after those operations. Static inspection did not establish the cause.
- A recursive `%ComSpec% /d /k` self-launch wrapper was added in commit `d5546857b3449c59eb2145f19d39decbb134a389`. It did not solve the reported closure; the user observed a full-screen flash instead of a small window. This was an incorrect workaround and has been removed. **Do not reintroduce it.**
- Commit `1f63d795222bff61a13a2a8bca310218308a2f75` reverted the BAT to the ordinary, non-recursive launcher.
- Commit `1dd123b5f498b3eff213fc8af34e33ee49d52ac4` added a minimal diagnostic BAT.

### Diagnostic result confirmed by the user

The user ran `Test_LocalAI_BAT_Window.bat`. It printed its banner and messages, displayed the normal Windows German pause prompt:

`Drücken Sie eine beliebige Taste . . .`

After the first keypress it continued and reached the second pause. After the second keypress it closed. That close is intentional: the diagnostic ends immediately after the second pause.

This establishes that a basic double-clicked BAT can open a console, display output, pause, continue after a keypress and pause again. It does **not** explain why the main menu launcher appeared to close, does not prove that its PowerShell child process ran, and does not validate PowerShell 5.1.

**Important current gap:** After the non-recursive BAT was restored in commit `1f63d795...`, the user has not yet reported retesting that exact reverted version. The original menu-launcher issue is unresolved. Do not say the main launcher is fixed.

### Next action

1. Ask the user to test the exact latest non-recursive BAT in the active branch, with a fresh download. Do not let them use the old copy containing the recursive wrapper.
2. Run only option 1 initially. Do not start installation or the nightly queue.
3. If the window still vanishes, do not guess. Add deterministic file-based diagnostic logging to a new BAT revision. Log launcher startup, resolved paths, menu input, each preflight/test command before and after invocation, returned exit code, and the pause/return path. The log must be written even when the console closes.
4. Inspect file encoding/line endings and CMD control flow. Confirm whether PowerShell is reached. Retain the minimal BAT test as a separate control.
5. Validate menu options 1, 3 and 4 plus missing-file, missing-PowerShell and non-zero child-exit paths on a real Windows/PowerShell 5.1 system. There is no PowerShell runtime in the authoring environment and no GitHub Actions workflow in this repository, so static review alone is not qualification.
6. Only once the BAT menu is reliable, run read-only preflight. Do not proceed to option 2/install until the preflight and package checks are understood.

No install or regression execution has been demonstrated. No known target files, queue records, model files, power settings or fan settings were modified by these launcher attempts.

## 4. GitHub state

- Repository: `ianbencher-hash/localai`
- PR: [#2](https://github.com/ianbencher-hash/localai/pull/2)
- Branch: `codex/nightly-batch-revision-2026-12-23`
- The handoff and failure-catalog updates are committed on this branch. Query the branch endpoint for the exact current HEAD before making changes; do not rely on a commit hash copied from this handoff, because this document itself may be updated.
- The PR is open and draft, targeting `main`; it is unmerged.
- The PR and all v0.17.0 content remain a proposal. Do not merge or install until target Windows tests and preflight pass.

Relevant branch files:

- `LocalAI/Apply_LocalAI_NightlyBatchRevision_v0.17.0.bat` — user-facing menu, ordinary non-recursive version after commit `1f63d795...`.
- `LocalAI/Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1` — self-contained guarded installer; do not instruct the user to invoke it directly.
- `LocalAI/Tests/Benchmarks/Test-NightlyBatchRevision.ps1` — PowerShell 5.1 regression suite; the BAT should call it.
- `LocalAI/Tests/Diagnostics/Test_LocalAI_BAT_Window.bat` — basic console/pause control test.
- `LocalAI/Documentation/INSTALL_PACKAGE_FAILURE_CATALOG.md` — incident catalog, including IP-007.
- `LocalAI/Documentation/HANDOFF_NIGHTLY_BATCH_REVISION_AND_LAUNCHER_DIAGNOSTIC_2026-12-23.md` — this handoff.

The seven implementation payloads embedded in the installer are:
- `LocalAI/Config/Benchmarks/Standalone/Registry.json`
- `LocalAI/Config/Benchmarks/Standalone/NightlyExperimentPlan.json`
- `LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1`
- `LocalAI/Launcher/Engine/Benchmarks/NightlyQualification.ps1`
- `LocalAI/Launcher/Engine/Benchmarks/StandaloneBatchDisposition.ps1`
- `LocalAI/Launcher/Modules/StandaloneBenchmarks/module.json`
- `LocalAI/Tests/Benchmarks/Test-NightlyBatchRevision.ps1`

## 5. Approved v0.17.0 nightly-batch design

The user-approved design is documented in the revision specification. Do not casually alter these decisions while debugging the BAT.

### Fixed model-level requested completion allowances

| Model | Requested cap |
|---|---:|
| Phi-4-mini-instruct | 2048 |
| Nemotron-3-Nano-4B | 2048 |
| Gemma-4-26B-A4B | 2048 |
| L3-8B-Stheno-v3.2 | 2048 |
| DeepSeek-R1-Distill-Llama-8B-Uncensored | 3072, dedicated trace task only |

These are initial controlled requested caps, not empirically qualified optimal values. Context-limited applied tokens must be recorded separately.

### Ordinary nightly matrix

Exactly four ordinary models × four assigned scenes per model × five launch conditions = **80 jobs**. DeepSeek is excluded from the ordinary sampler sweep. Fallback filler repeats are disabled. Missing a required standard model blocks queue creation.

### DeepSeek policy

Do not score DeepSeek's ordinary final answer. Retain raw response/token/finish/truncation provenance, extract `ReasoningText` and `ReasoningSource`, and reserve a dedicated sophisticated single-run `BM-DEEPSEEK-TRACE-001` for the next results-batch/analysis phase. Evaluate only observable trace quality: evidence coverage, competing hypotheses, causal links, disconfirmation tests, counterfactual reasoning, confidence boundaries and unresolved questions. Presence or length of a trace is not a pass.

### Continue versus interrupt

Continue after completed inference even when the result is truncated, empty/malformed, schema-invalid, loop-warning, semantic/task failure, classification mismatch or Not Reached. Record the defect; do not turn it into a pass.

Interrupt only for critical infrastructure/integrity problems: model/API load failure, runtime/process/model identity instability, changed fingerprints/plan, evidence or qualification-index persistence failure, queue checkpoint failure, processor-ceiling transaction/journal/restore failure, or an unknown exception where inference/evidence integrity cannot be established. Unknown classifications fail closed. Remaining jobs stay pending on interruption.

### Old queue protection

The old 100-job PlanHash is:
`50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7`.

It is the sole plan hash the new queue builder may supersede, and only if there are no Running/Interrupted jobs and the old queue is archived and verified by SHA-256, JSON parsing, job count and plan identity before replacement. Do not resume the old queue unchanged or start option 11. No new PlanHash has been calculated; no v0.17.0 queue has been built.

## 6. Installer and qualification sequence (after the BAT problem is fixed)

The BAT menu is intended to offer:
1. Read-only preflight.
2. Guarded install: runs preflight, then requires the user to type `APPLY`; on success automatically runs the regression test.
3. Regression test only.
4. Exit.

The single-file PowerShell installer embeds all seven payload files, checks identities/parser/JSON and known baselines, creates verified backups under:
`C:\LocalAI\Backups\LocalAI_NightlyBatchRevision_v0.17.0\<timestamp>\`,
installs atomically and attempts rollback with hash verification on failure. It does not intentionally modify the queue, run evidence/index, model files, runtime process, power plan or fan configuration.

Required sequence:
- Fix and retest BAT menu.
- Run option 1; inspect the full output.
- Only if preflight is clean, option 2; review changes and type APPLY only when expected.
- Confirm the automatic regression test passes under Windows PowerShell 5.1.
- Then inspect the actual queue state/hash and let the revised workbench archive/verify the exact superseded queue before building the new 80-job queue.
- Run full dynamic preflight.
- Do not execute the nightly run until all qualification and the 80% processor-ceiling execution/restore path have been verified.

## 7. Hardware, thermal and compute constraints

Target machine: HP OMEN 16-n0033dx, Ryzen 7 5800H, 16 GB RAM, AMD RX 6600M mobile GPU with 8 GB VRAM; user reports the laptop GPU operates around 110–115 W.

- Windows-first, portable/local where practical. Main LocalAI workspace is `C:\LocalAI`.
- Windows PowerShell 5.1 compatibility is mandatory.
- For sustained benchmark batches, the user prefers a temporary **80% Windows processor maximum-performance ceiling**, not a CPU utilization limit or TDP cap. Apply only through the existing recovery-safe TemporaryProcessorCeiling transaction; preserve lock/journal and restore exact original AC/DC values. Do not change the persistent/global power plan.
- User generally manages OMEN fans manually: set maximum vents in OMEN Gaming Hub before a sustained CPU-heavy workload, then close Gaming Hub. Do not automate fan/BIOS/EC writes. Do not uninstall/reinstall OMEN Gaming Hub.
- Slow overnight operation is acceptable; safe completion, recovery and evidence integrity matter more than speed.
- Do not start unbounded/high-CPU work during diagnosis. BAT debugging should not start model inference.

## 8. Validation boundary and do-not-do list

- Static checks were performed on source, JSON, 80-job cardinality, key source anchors and installer embedded payloads.
- The Windows PowerShell 5.1 regression test has not been run on target.
- The new installer has not been executed on target.
- The main BAT menu issue is not yet diagnosed or retested after the recursive wrapper was removed.
- No queue replacement, new PlanHash, or preflight has occurred.
- No CI workflow is configured in this repository.
- Do not merge, install, start option 11, resume the old 100-job queue, or imply the code is runtime-qualified.
- Do not ask the user to type PowerShell commands or edit scripts.
- Do not reintroduce the recursive `ComSpec /k` wrapper.
- Do not assume the contents of `C:\LocalAI` match the latest branch. Obtain evidence from a read-only preflight when the BAT works.

## 9. Opening prompt for the next chat

Use this as the first message in the new chat:

> Continue the LocalAI nightly batch revision v0.17.0 from the handoff in GitHub: `LocalAI/Documentation/HANDOFF_NIGHTLY_BATCH_REVISION_AND_LAUNCHER_DIAGNOSTIC_2026-12-23.md` on branch `codex/nightly-batch-revision-2026-12-23`.
>
> First read `LOCALAI_SHARED_CHAT_CONTEXT.md`, `LOCALAI_INSTALLATION_AND_QUALIFICATION_RECOVERY_2026-12-23.md`, `NIGHTLY_BATCH_REVISION_SPEC_2026-12-23.md`, and `INSTALL_PACKAGE_FAILURE_CATALOG.md`. Then inspect the current PR #2 branch source.
>
> Immediate task: diagnose why the main v0.17.0 BAT menu options 1 and 3 appeared to close immediately. The basic two-pause diagnostic BAT worked; closing after its second keypress was expected. The recursive ComSpec wrapper was a failed workaround and has been removed. The exact reverted non-recursive launcher has not yet been retested. Continue from that state, don't assume a root cause, and record all confirmed launcher defects in the GitHub failure catalog.
>
> Do not install or merge yet. The PR is draft, Windows PowerShell 5.1 regression and target preflight remain unexecuted, and the old queue must not be resumed unchanged. Keep every user-facing workflow BAT-first; I do not execute raw PowerShell scripts.



## Launcher hardening update — 2026-12-23 (commit b7ed35b)

The branch's BAT was revised after this handoff's initial snapshot. The previous set /p menu has been replaced with the built-in choice menu. The new BAT:
- uses the normal console without a recursive CMD/ComSpec relaunch;
- resolves the companion installer from the BAT's own directory;
- calls the explicit Windows PowerShell 5.1 executable under %SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe;
- checks the workspace, companion installer and PowerShell executable before running;
- records menu selection, execution stage and PowerShell exit codes in a log under %TEMP%;
- captures read-only preflight and regression-test output to temporary text files, then displays and appends that output to the log;
- leaves the guarded install invocation attached to the interactive console so the installer's APPLY prompt continues to work;
- pauses after results/errors and returns to the menu.

The new launcher passed static assertions for its menu branches, logging, child-output capture, pause path, companion-file resolution and absence of the failed recursive wrapper. Its byte-level Git blob SHA-1 was checked against the branch file. This is not a Windows CMD execution test. The root cause of the original window closure remains unknown until the user tests this exact new BAT on the target machine.

The exact BAT must remain beside Apply_LocalAI_NightlyBatchRevision_v0.17.0.ps1. Download both from the same branch/commit. Start with option 1 only. Do not install or build/start the queue until the Windows menu and read-only preflight have been reviewed.


## Workspace directory-check correction — 2026-12-23

The user's first test of the hardened BAT still stopped before PowerShell invocation. Explorer showed the workspace path as C:\LocalAI, but CMD displayed "workspace not found." The BAT's directory test used the quoted form "%WORKSPACE%\NUL". Research found this quoted NUL-device check is unreliable in CMD and can return false for a real directory. Both workspace checks were corrected to use "%WORKSPACE%\.", which is the quoted directory-path form recommended by tested CMD examples. This is a launcher-only correction; no workspace files were touched.

- Commit: 02638124482bb6df77c4f15224b3d8275b135337
- Exact changed checks: 2 (common preflight/install path and regression-test path)
- Next test: download this exact BAT and its matching companion PS1; double-click and select option 1 only.
- Expected next stage: the BAT should accept C:\LocalAI and begin the self-contained installer's read-only package/workspace preflight. Do not choose option 2 yet.
- This path correction is supported by CMD directory-check behaviour documented in external examples; the exact target Windows run remains pending.


## Latest installer state — IP-007 resolved to next stage; IP-008 blocking (2026-12-23)

The revised BAT directory check now accepts C:\LocalAI. The user's latest option-1 run entered the PowerShell installer and passed embedded payload/source checks for the Registry, NightlyExperimentPlan, StandaloneBenchmarks runner and NightlyQualification payload parser. The workspace destination checks for the first three files were accepted.

The preflight then refused the currently installed Launcher/Engine/Benchmarks/NightlyQualification.ps1:
- Installed SHA-256: f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a
- Installed Git blob SHA-1: d21e965e906ac0c4fb877f783143cff81c8ced36
- v0.17.0 target Git blob SHA-1: fa629f5b091eca6c8d49acb1f8affa8191d7e9e8
- Existing installer accepts only three recorded historical SHA-256 baselines for this destination; none matches the observed installed hash.

This is IP-008: a deliberately blocked unrecognised baseline, not evidence of corruption. The error occurred before APPLY; the installer did not replace destination files. "Workspace destination accepted" messages for earlier files mean only that preflight validation passed. No package files, queue, run records, models, runtime process or power settings are known to have changed.

**Do not add the reported hash to the installer allowlist and do not force installation.** The installed file's provenance is unknown. It may contain local repair work or other changes; the hash alone cannot determine that. Obtain a read-only byte-for-byte copy, compare its full content against the v0.17.0 payload and the known historical baselines, then decide whether to preserve/reconcile a local fix, recognise an exact supported baseline, or leave it untouched.

The cumulative error protocol and IP-007/IP-008 records are in LocalAI/Documentation/INSTALL_PACKAGE_FAILURE_CATALOG.md. Follow its mandatory protocol for all installer/repair errors.

**Current status:** no installation; no Windows PowerShell 5.1 regression test; no queue replacement/build/run. PR #2 remains draft and unmerged. BAT-first only; user must not be asked to run or edit PS1 manually.

## IP-008 source comparison complete — updated installer baseline (2026-12-23)

The exact NightlyQualification.ps1 Git blob reported by the user's preflight was recovered from the repository Git object store and compared with the v0.17.0 target. The installed 757-line source shares 736 lines with the 786-line target. Its 21 removed / 50 added lines all map to the intended nightly revision: model-level token caps, exact four-model/80-job validation, no filler padding, verified superseded-queue archival, and token-budget/descriptor/report updates. No unrelated source changes were identified.

The installed file contains the earlier explicit PlanHash Add-Member correction and Int64 fingerprint seek-offset correction; both are present unchanged in the v0.17.0 target. The original blob was not found in a current tracked tree, so its original commit provenance remains unknown. It is accepted only as an exact reviewed live-install baseline, not identified as a released package version.

The installer companion now accepts this exact file identity and no broader wildcard:
- SHA-256: f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a
- Git blob: d21e965e906ac0c4fb877f783143cff81c8ced36
- Target v0.17.0 Git blob remains: fa629f5b091eca6c8d49acb1f8affa8191d7e9e8.

The regular verified backup and atomic replacement sequence is unchanged. The three previous approved SHA-256 baselines remain. This should remove the specific IP-008 preflight blocker while retaining refusal for any other unknown file.

**Not yet installed:** target Windows PowerShell 5.1 preflight, APPLY, verified backup, post-install file hashes and the regression suite still need to run. Do not claim the installation has succeeded until the user's next BAT-driven run proves it.

### Historical identity clarification

The installed file's SHA-256 f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a was already documented in recovery sections 17–18 as the NightlyQualification candidate runtime payload for the v0.2.0.1/v0.2.0.2 delta-retest work. Those earlier snapshots recorded installation as pending at the time, so this confirms the exact candidate identity was previously known but does not prove which action placed it in the current workspace. The source content has now been recovered and compared with the v0.17.0 target as described above.


## IP-009 — queue builder failed before producing the revised 80-job plan (2026-12-23)

The user cleared/reviewed the queue and ran Workbench option 9. It returned the generic error that no registered model pack had a valid exact GGUF and four valid assigned scenes. The error occurred during in-memory plan construction, before the queue save step.

The v0.17.0 plan omitted the explicit `Name` and `Parameters` values for all eight speculative sampler definitions. The builder copied null parameters into temporary presets, the preset validator rejected them, and the per-model exception handler silently excluded each model. The final exception failed to print the exclusion list, making a preset-data defect look like GGUF/scene discovery failure.

All eight sampler maps have now been recovered from actual successful KoboldCpp preflight API requests recorded under PreflightId `20261223_165918_045_b7a6101f`. The draft PR source contains the complete plan values, strict preset validation and per-model exclusion diagnostics, plus regression checks. This source edit is committed but is not installed on the laptop.

The accompanying BAT-first v0.17.1 repair script updates only the plan, nightly builder and regression test. It recognises exact v0.17.0 Git blob baselines, makes verified backups, writes atomically, runs the regression test and restores originals on failure. No Windows PowerShell 5.1 execution has yet been observed.

The failed option 9 did not save a new 80-job queue or start inference. It may have created launch-profile variant JSON files before the later model validation failed; leave them in place unless a subsequent diagnostic identifies a specific conflict. Next: run repair BAT option 1, then option 2 if exact baselines pass; after successful regression, inspect queue with option 2, build with option 9, verify with option 2, and run option 10. Do not start option 11 until the dynamic preflight report is reviewed.


## IP-010 — repair BAT console/window handoff failure (2026-12-23)

The user reports that selecting option 1 in `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.bat` causes an apparently blank/invisible CMD-sized window to open and immediately disappear. The symptom resembles an earlier launcher/window failure. The original menu-window state and any child log/exit code are not yet known.

Static comparison found no recursive CMD wrapper in v0.17.1: its BAT invokes the explicit Windows PowerShell 5.1 executable directly and contains no `start`, `cmd /c`, `ComSpec`, recursive relaunch or window-style switch. The repair PS1 preflight path contains no `Start-Process` or secondary CMD launch. This is materially different from the older recursive ComSpec wrapper that had been removed. The v0.17.1 BAT does use the same direct synchronous PowerShell-launch pattern as the earlier v0.17.0 launcher, but it lost some of that wrapper's detailed phase logging and menu-state reset.

The v0.17.1 BAT's existing log is under `%TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.1_*.log`. It records selection and a preflight-start marker; a later `Preflight exit code` marker is written only if PowerShell returns. No log from the failed attempt has yet been read, so the exact cause cannot be assigned. Do not claim this is the same cause as the earlier ComSpec issue.

**Current action:** Do not retry the v0.17.1 BAT or proceed to option 2. The next repair reissue must restore the previously tested v0.17.0 BAT structure with detailed before/after process markers, per-loop state reset, persistent logs, direct synchronous PowerShell only, and pause-on-error. The reissued BAT requires target Windows PowerShell 5.1 validation before guarded installation.

No evidence currently indicates that option 1 changed workspace files; it is a read-only preflight. No queue build, inference, model/runtime, processor ceiling or fan operation occurred as part of this reported attempt.


## Launcher reissue update — v0.17.2 (2026-12-23)

The v0.17.1 BAT must no longer be used. A new package is available:
- Apply_LocalAI_NightlyBatchSamplerRepair_Launcher_v0.17.2.bat
- Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1 (unchanged engine, required beside the BAT)
- LocalAI_NightlyBatchSamplerRepair_LauncherReissue_v0.17.2.zip (contains both files)

The launcher was rebuilt on the previously tested v0.17.0 wrapper structure. It resets menu state on every return, logs before and after each direct synchronous PowerShell call, uses unique per-run main and child logs under %TEMP%, and pauses before returning to the menu. Option 2 reports only that the engine returned exit code 0; it does not claim the repair was applied, because cancellation at APPLY also returns 0. There is no recursive CMD, ComSpec, cmd /c, start, Start-Process or window-style switch in the BAT.

Static checks and ZIP integrity/byte-match checks passed. SHA-256: BAT bf8c2c07483d0493a93eb32d9404a9531d6afd38ad7945f75e9799a84983efdd; PS1 eb66df7a8c0b1f615bb614b034ee0f9c16470b41d589ff2af61cbb23558c29af; ZIP 4f9c761917d9499f2baf733596ed1bb10c8e79babc1652c16461641ccf1d9dcb.

**Not validated on target Windows:** no Windows CMD or Windows PowerShell 5.1 run has occurred. Do not describe the reissue as a confirmed fix. IP-010's exact root cause remains unresolved. The next test is option 1 only with the v0.17.2 BAT and its companion v0.17.1 PS1. Do not select option 2 until option 1 returns visibly to the same console and pauses. If it disappears, preserve the main LocalAI_NightlyBatchSamplerRepair_v0.17.2_*.log and matching preflight child text file from %TEMP%.

Package creation made no changes to C:\LocalAI; no repair was installed and no queue was built or run.


## v0.17.2 recurrence — diagnostic stop condition

The user reports the same disappearance/blank CMD-sized-window symptom after trying the v0.17.2 launcher. The reissue did not solve it. Do not run v0.17.1 or v0.17.2 again; do not select repair option 2 or attempt queue construction.

Source inspection of v0.17.2 shows a direct synchronous PowerShell invocation in the current console, a main log under %TEMP%, explicit before/after handoff checkpoints, and a pause after PowerShell returns. No recursive CMD/ComSpec, cmd /c, start, Start-Process, or window-style switch is present in the BAT/PS1 preflight path. The symptom's root cause remains unknown.

Obtain the newest LocalAI_NightlyBatchSamplerRepair_v0.17.2_*.log and matching *_preflight_*.txt from %TEMP% (File Explorer address bar: %TEMP%, sort by Date modified). The last main-log checkpoint determines whether the BAT reached menu display, attempted PowerShell, or regained control after PowerShell. Do not create another launcher with the same process-launch design until this evidence is examined. A persistent Command Prompt opened in the extracted folder is the next diagnostic path if required; do not add a nested cmd /k wrapper.

The attempted option 1 was read-only. No repair was installed, and no new queue was built or run.


## No fresh v0.17.2 log — bootstrap diagnostic next

The user reports no new v0.17.2 main log; the newest matching file is hours old. The exact BAT writes its main log before menu display or any PowerShell invocation. Do not classify this as a preflight failure. The failure may be before BAT execution reaches its first write, may involve a different launched file, or may be a logging-destination problem.

Do not use v0.17.1 or v0.17.2 again. Do not issue another repair wrapper using the same direct-launch structure before isolating bootstrap.

A standalone probe, LocalAI_BAT_Bootstrap_Diagnostic_v0.1.bat, writes markers beside itself and under %TEMP%, then pauses. It uses no PowerShell, no nested CMD, and does not touch C:\LocalAI. It is packaged alone in LocalAI_BAT_Bootstrap_Diagnostic_v0.1.zip. Static checks passed; Windows execution remains untested.

Run the probe from a newly created writable folder on the Desktop. Extract, double-click the BAT, observe the on-screen log-write statuses, then press a key. Check for LocalAI_BAT_Bootstrap_Diagnostic_v0.1.log beside the BAT and under %TEMP%. PAUSE_REACHED means the batch reached its pause; PAUSE_RETURNED is written after a keypress. Absence of both log files requires checking exact file identity/path and Windows batch launch handling, not another installer revision.

No repair or queue action occurred.

## Generic PowerShell handoff diagnostic — user-machine result

The user executed `LocalAI_PowerShell_Handoff_Diagnostic_v0.2` on 2026-12-23 at 23:38 (local machine timestamp), from an extracted folder containing spaces. Both launch forms passed under Windows PowerShell 5.1.22621.4391:

- Inline `-Command`: exit code 0; `INLINE_HANDSHAKE_OK` found.
- Companion `-File`: PS1 entry and exit markers recorded; temporary-file write/read passed; exit code 0; `PS1_HANDSHAKE_OK` output captured.
- Parent BAT regained control after both calls and displayed `BOTH_HANDOFF_TESTS_PASSED`.

This rules out a generic CMD-to-PowerShell handoff failure and confirms that a PS1 path containing spaces works in the test. It does not execute the repair engine or validate the v0.17.2 launcher's actual argument list. Root cause remains unresolved and specific to the repair launcher/repair invocation or a separate transient process/window.

Keep v0.17.1 and v0.17.2 repair launchers retired. Do not select repair option 2 or run queue operations. Next engineering action: compare the exact v0.17.2 BAT and its real PowerShell command/arguments against this successful probe, then isolate the actual repair PS1 preflight read-only. No new generic wrapper should be issued.

## Repair-specific preflight probe — exact uploaded sources inspected

The user supplied the staged GitHub paths and file sizes. Exact files were located on branch `uploaderworkaround` under `AutomatedUploads/Data/upload/`:
- v0.17.2 BAT — 9,339 bytes; Git blob `8380242130a9b4304b3ed75adba32f5e2c88ebe3`.
- v0.17.1 PS1 — 25,086 bytes; Git blob `d691584705b9333b3cecb3c972cdf8b0f73b7b93`.

The generic PowerShell handoff diagnostic v0.2 passed on the user's Windows PowerShell 5.1.22621.4391. The actual repair source was inspected. Its option-1 command is a direct synchronous `powershell.exe -File <repair.ps1> -WorkspaceRoot C:\\LocalAI -PreflightOnly` call. The preflight branch itself does not launch another process, invoke CMD/ComSpec, or manipulate windows. The only nested PowerShell invocation is for the post-install regression test and is unreachable in `-PreflightOnly` mode. Successful preflight prints `PREFLIGHT ONLY: no files were changed.` and exits 0; caught errors print `REPAIR BLOCKED: ...` and exit 1. No source-level smoking gun for the disappearing window was found.

A repair-specific, read-only isolated probe has been built:
- [Download LocalAI_SamplerRepair_PreflightProbe_v0.3.zip](sandbox:/mnt/data/LocalAI_SamplerRepair_PreflightProbe_v0.3.zip)
- ZIP contains a single BAT plus README; keep the unchanged v0.17.1 PS1 beside the BAT.
- It checks paths, pauses, executes the exact real preflight call once, captures the child output and exit code, writes before/after markers, then pauses.
- It has no installer menu, subroutine, APPLY path, regression path, queue action or inference operation.
- Static format, safety-path and ZIP integrity checks passed. Windows execution remains pending.

Next: run the v0.3 BAT once beside the exact v0.17.1 PS1, then upload the newest matching main `.log` and `_child.txt` from `%TEMP%`. Do not use the v0.17.1/v0.17.2 installer options 2 or 3. Queue operations remain blocked.

## IP-016 — v0.3 actual preflight result and corrected engine

The v0.3 probe reached and executed the real v0.17.1 PS1, then regained control with exit code 1. It prepared the first two candidates, then failed while patching the regression-test source: `Patch anchor count for sampler regression coverage was 0; expected exactly one. No files have been written.` This rules out a generic handoff failure for this invocation.

**Root cause:** the v0.17.1 PS1 is UTF-8 without BOM and includes `×` in its exact multiline patch anchor and replacement. Windows PowerShell 5.1 may decode a no-BOM script using the ANSI code page, while the target test is read separately as UTF-8. Exact string matching therefore fails; bypassing it would also risk corrupting the replacement text.

Corrected package committed to upload staging branch `uploaderworkaround`:
- `AutomatedUploads/Data/upload/LocalAI_SamplerRepair_PreflightProbe_v0.4.zip`
- Commit `cf673b87271c4847d16ca55da8fb66d7feb48066`.
- ZIP contains v0.4 read-only BAT, v0.17.2 ASCII-only PS1, and README.
- Source anchors are ASCII-only and statically verified unique against the baseline regression file. The original 80-job assertion line is preserved.
- ZIP local headers, CRCs, sizes, central directory and EOCD have been checked.

Run only the v0.4 probe and provide the newest main `.log` and `_child.txt`. The PS1's guarded APPLY path remains unavailable through this probe. Windows target validation remains pending. No destination writes, queue operation or inference occurred in v0.3.
\n\n## Current status after v0.4 preflight — 2026-12-24\n\n### Confirmed target-machine result: v0.4 read-only preflight (2026-12-24)

The user ran the v0.4 probe on the target Windows installation at 2026-12-24 00:00. Windows PowerShell 5.1 returned normally with exit code 0. All three exact v0.17.0 baselines were recognised, all three candidates were prepared, all eight model-specific speculative sampler definitions had explicit numeric parameters, and both candidate PowerShell scripts parsed. The report ended with `PREFLIGHT ONLY: no files were changed.` The three target Git-blob identities remained: plan `9803c807a182d77cf1e24a2cdcc18f51ee77f19d`, engine `fa629f5b091eca6c8d49acb1f8affa8191d7e9e8`, and regression test `6653ee4644160261d025be3fbc1171b8bdf71464`.

This is a successful read-only preflight only. It did not test the APPLY/write path, install any files, create backups, build or alter the queue, load a model, or run inference.

### Second encoding safeguard caught before APPLY

Reviewing the v0.17.2 write path after the successful preflight exposed a related but distinct Windows PowerShell 5.1 risk: it wrote all candidate files with `UTF8Encoding(false)`. The candidate `Test-NightlyBatchRevision.ps1` retains two multiplication signs (`×`) in an assertion message. Its candidate parses in memory, but if written UTF-8 without a BOM, Windows PowerShell 5.1 may later read that script through the active ANSI code page when invoked with `-File`. The visible assertion text could then be corrupted. `NightlyQualification.ps1` is ASCII-only, but it is still a PowerShell script and should follow one consistent encoding rule.

The new v0.17.3 engine therefore:
- writes both modified `.ps1` files as UTF-8 with BOM;
- reads back the temporary files and verifies the BOM bytes before atomic replacement;
- leaves the JSON plan as UTF-8 without BOM, since JSON consumers explicitly read UTF-8;
- adds regression assertions that the installed `NightlyQualification.ps1` and the running regression-test script both carry the UTF-8 BOM;
- retains the existing exact-baseline checks, backup verification, atomic replacement, regression execution, and verified rollback.

The v0.17.3 repair source itself is BOM-prefixed and otherwise ASCII-only. The regression test, not the read-only preflight, verifies the installed-file BOMs after APPLY. This distinction must remain explicit.

### v0.5 read-only package

The v0.5 probe package is staged on `uploaderworkaround`:
- ZIP: `LocalAI_SamplerRepair_PreflightProbe_v0.5.zip`
- ZIP blob: `5e471da11441a74d6ac114418dd6f8b6012561f2`
- Companion engine: `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1`, blob `e9875e5f00393f2f21754318315b7d6e3f21c545`
- BAT: `Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.5.bat`, blob `c1ec3bc340623d16257d9e00a6f19cf1d8c72aa2`
- Staging branch head: `db2ec2cfe93c57b24030c19ae313b83164c7c5d0`.

The final ZIP was rebuilt after a packaging check caught an omitted two-byte central-directory field in the first draft. The released archive now has three entries and has been checked for local headers, central-directory records, all local offsets, sizes, CRCs, central-directory boundaries, and EOCD. ZIP size is 31,498 bytes. Do not use any earlier v0.5 ZIP object from the preceding staging commit; the current branch path is the corrected archive.

The BAT invokes only `-PreflightOnly`. Target Windows execution of v0.17.3 is still pending. Do not apply the repair or build/run the nightly queue until this new preflight passes. Following that, issue a separate BAT-first APPLY package with an explicit confirmation prompt; do not ask the user to run a raw PS1 command.
\n

## Latest launcher result — v0.5 line endings defective; v0.6 issued

## IP-018 — v0.5 BAT used LF-only line endings; v0.6 corrected (2026-12-24)

- **Observed target report:** The user double-clicked the v0.5 probe and reported the same brief CMD-sized window that immediately closed, with no visible preflight.
- **Root cause in the package created here:** The v0.5 BAT was generated with LF-only line endings (93 LF, zero CR). It should have used Windows CRLF. This was directly confirmed by fetching the exact staged BAT blob. This is a concrete packaging defect in our artifact, not evidence of user error or hostile interference. It is a plausible explanation for CMD's failure to process the batch file as intended; Windows execution of the corrected file remains the definitive test.
- **Correction:** v0.6 reuses the same read-only v0.17.3 preflight logic and companion engine, but the BAT is ASCII with 93 CRLF line endings and zero lone LF. The README explicitly warns not to convert line endings.
- **Current package:** `LocalAI_SamplerRepair_PreflightProbe_v0.6.zip`, staging branch `uploaderworkaround`, branch head `e7dce6edcd7ee5e4bf38fadc076ba7a7438fcc29`, ZIP blob `260d64dec5c53f817e43153622f044edc3b0d4b3`, size 31,642 bytes. BAT blob `023be9eee28435d28740cad44d592619a58a140b`. It contains the unchanged BOM-prefixed v0.17.3 engine blob `e9875e5f00393f2f21754318315b7d6e3f21c545`.
- **Package revalidation:** The staged BAT was fetched back and confirmed as CRLF (93 CR / 93 LF / 0 lone LF). The fetched ZIP was decoded and all three local and central records, offsets, sizes, CRCs, and EOCD were checked. The engine still has its BOM and UTF-8-with-BOM write policy. No target Windows execution has yet occurred.
- **Superseded artifact:** Do not use v0.5. Its BAT has LF-only line endings. Use only v0.6 for the next read-only check.
- **Safety:** v0.6 calls only `-PreflightOnly`; it does not apply changes, create backups, replace files, build/change the queue, load a model, or run inference. No LocalAI workspace files have been changed by these repeated probe launches.
- **Next step:** Run v0.6 once, then inspect its main log and child log. If the window still disappears, stop issuing new BATs and switch to a persistent, user-opened Command Prompt diagnostic so the console cannot vanish before the error can be read. Do not APPLY or run the benchmark queue.


## Latest status — v0.6 launch symptom persists; stop issuing wrapper variants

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
