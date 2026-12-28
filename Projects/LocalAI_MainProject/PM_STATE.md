# LocalAI Main Project — Rolling PM State

**Last updated:** 2026-12-28 (QC-ENG-ARCH-009-R1 reissued under PM20 after receipt hard stop; PR #9 rolling continuity reference removed from exact-pin gate; final architecture acceptance and implementation/target authorization remain withheld).
**Record type:** Live PM continuity / operational state  
**Repository:** `ianbencher-hash/localai`  
**Status:** Working state record on the continuity-document PR branch. This file is not a source-code change and grants no target-machine authorization.

## Current PM checkpoint — 2026-12-28 (PM Decision 20; QC-ENG-ARCH-009-R1 reissued)

**This is the controlling current PM checkpoint.** It supersedes older operational snapshots and stale next-action/await wording where they conflict. Earlier material remains historical evidence and provenance.

### Current authority and disposition

- **Latest PM authority:** PM Decision 20, Issue #5 [comment 8145711098](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145711098). PM authorizes the PM19 controlled documentary revision for independent QC review only. Final first-RC architecture acceptance remains **WITHHELD**.
- **QC-ENG-ARCH-009 original dispatch and stop:** [comment 8145723928](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145723928); QC correctly stopped before substantive review at receipt [8145881880](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145881880) because PR #9/PM_STATE moved.
- **QC-ENG-ARCH-009-R1 corrected dispatch:** [comment 8146023389](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146023389), reissued under PM Decision 20. It explicitly withdraws PR #9/PM_STATE from the mandatory exact-pin receipt set because this is mutable PM continuity material, not a technical source dependency. All primary PR #20/PR #18/PR #16/PR #19/main pins and the full documentary scope remain mandatory. QC must post a fresh exact-pin receipt before substantive review; no substantive assessment has yet been performed.
- **PM Decision 19:** [8145233225](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145233225). It accepts QC-008 as PARTIAL and governs the technical corrections integrated into PR #20.
- **PM Decision 18 predecessor:** [8144576273](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144576273), commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`.
- **QC-ENG-ARCH-008:** receipt [8144920683](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144920683), PASS; report [8145104792](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145104792), PARTIAL; exact report commit `77fff3f0144dc1ea5f5017f50f1dc28d6a4b1a63`, blob `fafc90273b89e22d5e623b11a5cdd7e5cc8ad185`.

### PM19 controlled architecture-document revision

- **PR #20:** [PM19 controlled first-RC process creation and recovery contract](https://github.com/ianbencher-hash/localai/pull/20); open/draft/unmerged, exactly three changed files.
- Branch: `pm19-architecture-reconciliation-2026-12-28`.
- Exact current head: `7a9894bbb47e8be62bbd84721971c38ac398b6c4`.
- Base: PR #18 branch `engineering-architecture-slate-2026-12-27` at `e77ed09c41971d3208715ead26d22c0dda7e1eba`.
- P6 specification blob: `4675ecbfe4556de669acca495d79bbf02ef1ad57`.
- ADR blob: `10d981dce550b1e46d6c68b05ddd26427224b537`.
- Engineering Rolling Slate blob: `c004fdc00082dd789fac615b76f31c42681161fd`.
- PR #20 is intentionally stacked on PR #18 so the original Engineering submission is unchanged. PR #18 remains open/draft/unmerged at its original head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`, five changed files.
- The PR #20 revision replaces separate post-return Job assignment with creation-time Job association using STARTUPINFOEX / PROC_THREAD_ATTRIBUTE_JOB_LIST and CREATE_SUSPENDED; preserves both no-breakaway constraints; keeps the in-flight CreateProcessW interruption explicitly CreationOutcomeUnknown/ChildStateUnknown; limits HGC recovery to a narrow read-only observation case; defines planned/unplanned session-loss behavior; preserves the five PM18 resource categories; and reconciles Broker ProcessFactory ownership and T30–T36/T43 in P6, ADR and Slate.
- Target Windows version/build, Job hierarchy compatibility, Broker/HGC runtime, actual resource state, and adapter behavior remain unverified. No test cases have been run. The revision is a documentary proposal only, not architecture acceptance.

### Current live refs and preserved inputs

- Canonical `main`: `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.
- PR #9: open/draft/unmerged, branch `project-continuity-context-2026-12-26`, 26 changed paths. It remains a mutable continuity record. PR #9 and PM_STATE are preserved but are deliberately excluded from the QC-009-R1 mandatory exact-pin receipt set; changes to them do not invalidate the technical PR #20 review. Re-fetch them for current PM continuity, not as a technical review gate.
- PR #16: open/non-draft/unmerged head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`, 30 paths.
- PR #18: open/draft/unmerged head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, five paths.
- PR #19: open/draft/unmerged head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, one path.
- PR #20: open/draft/unmerged head `7a9894bbb47e8be62bbd84721971c38ac398b6c4`, base PR #18 head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, three paths.

### Current ownership, next action and authorization

- **Next action:** QC independently re-fetches the mandatory QC-009-R1 source set and posts a fresh receipt, then performs the authorized read-only documentary assessment and reports directly to PM. Hard STOP on any primary-source mismatch; PR #9/PM_STATE movement alone is not a stop.
- **Engineering:** STOPPED. **Design:** STOPPED. **OM:** no new work order. **QC:** QC-ENG-ARCH-009-R1 active, but substantive review has not started; read-only documentary review only after fresh receipt.
- PM alone retains final architecture acceptance, implementation/target and release authority. PR #20 remains draft and unmerged pending QC/PM disposition.
- No implementation, prototypes, source/config/installer changes outside this document-only PM revision, test/harness/CI construction or execution, target/workstation/process/service/Open WebUI inspection, API/server/runtime/model operation, downloads/install/build/launch/inference/qualification, power/provisioning, RAG/`E:\\RAG`, benchmark/queue/campaign operation or modification, PR #16/#18/#19 edits, merge, release or Executioner work is authorized.
- Preserve PM14–PM20, QC-ENG-ARCH-007/008/009 records, PR #9/#16/#18/#19/#20 and pinned inputs, model/runtime identities and qualification history, Open WebUI data, `E:\\RAG` and the prepared 72-job campaign.

## Historical PM checkpoint — 2026-12-28 (PM Decision 19; superseded by PM Decision 20)

**Historical PM19 checkpoint.** This section records the status immediately before PM20 and is retained for provenance. It is superseded by the PM20 checkpoint above wherever authority, current status, pins or next action differ.

### Current authority and disposition

- **Latest PM authority:** PM Decision 19, Issue #5 [comment 8145233225](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145233225). It accepts QC-ENG-ARCH-008 as an independent **PARTIAL** review. PM18 remains the predecessor documentary proposal, read together with PM19's corrections. Final first-RC architecture acceptance remains **WITHHELD**.
- **QC-ENG-ARCH-008 receipt:** [Issue #5 comment 8144920683](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144920683), PASS exact-pin receipt.
- **QC-ENG-ARCH-008 report:** [Issue #5 comment 8145104792](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145104792), overall PARTIAL; report commit `77fff3f0144dc1ea5f5017f50f1dc28d6a4b1a63`, exact blob `fafc90273b89e22d5e623b11a5cdd7e5cc8ad185`.
- **PM18 predecessor:** [Issue #5 comment 8144576273](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144576273), commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`. PM18 is not silently rewritten; PM19 is a subsequent controlling decision.
- PM19 is documentary policy/architecture direction, not implementation evidence, target evidence, or final architecture acceptance.

### PM19 architecture decisions now controlling

1. **Creation-time Job association is the required replacement candidate.** The next controlled architecture revision must replace the old separate post-return `AssignProcessToJobObject` sequence with `STARTUPINFOEX` + `PROC_THREAD_ATTRIBUTE_JOB_LIST` and `CreateProcessW(EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED)`. Broker first creates the dedicated unnamed, non-inheritable Job and configures/read-backs `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`. No `JOB_OBJECT_LIMIT_BREAKAWAY_OK`, `JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK`, `CREATE_BREAKAWAY_FROM_JOB`, unsuspended start or old-sequence fallback is permitted. Following successful API return, Broker verifies exact process membership and Job limits before durable `ProcessStartedInJob`; the primary thread remains suspended through the established HGC resume-boundary acknowledgement.
2. **The in-flight CreateProcessW interruption remains explicitly unresolved.** PM19 does not claim a transactional/rollback guarantee if Broker dies while `CreateProcessW` itself is executing, before a durable result or usable `PROCESS_INFORMATION` exists. Record `CreationOutcomeUnknown / ChildStateUnknown`; do not infer no child, Job containment, or safety from absent process information or an empty Job list. No blind retry, fallback, new DispatchId, admission, policy restore, resource reuse or `InteractiveReady` while unresolved.
3. **HGC's recovery observation is narrow and read-only.** Only if same-session HGC remains alive, the exact Broker process object is signalled, durable `ProcessLaunchIntent` exists, exactly one candidate matches the full available launch identity, and the journal confirms no durable `ResumeThreadCallEntered`, may HGC perform recovery-only observation. Its process handle rights are limited to `SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION`; it receives no Job handle and no terminate/suspend/resume rights. This does not change Broker's sole normal ownership of ProcessFactory and process/thread/Job control.
4. **First-RC supervisor choice is unchanged.** No independent per-user Recovery Guardian and no Session 0 SCM service. Warm residency is not required; system stability and fail-closed recovery take priority.
5. **Planned session exit requires an explicit clean shutdown boundary.** While same-session HGC/Broker are alive: stop new admissions, drain/resolve attempts, gracefully stop/unload the persistent interactive server/model (outside the bounded CLI worker Job), wait on the exact retained server process handle, track descendants separately, and durably reconcile output, outcome, P6-A policy restoration and adapter/device/resource evidence. If incomplete, record `ShutdownBlocked / BlockedUnresolved`; an OS logoff before the clean boundary is unplanned loss.
6. **Unplanned session loss fails closed.** Unresolved attempt/server/resource state becomes `UnknownOrUnstable / BlockedUnresolved` unless fresh exact evidence narrows it. No post-logoff observer, automatic containment, process-name/PID kill, automatic VRAM purge or restart is assumed. No admission/generation, policy restore, reuse or `InteractiveReady` while unresolved. If exact safe state cannot be established after owner relaunch, require an owner-directed controlled Windows restart before further LocalAI work.
7. The five PM18 resource categories remain unchanged: `ExpectedWarmIdle`, `ObservedPassiveResidency`, `ActiveOrphanOrWork`, `UnknownOrUnstable`, and `ExitedButResourceStateUnknown`. Lifecycle substate `PreResumeSuspendedOrphan` does not create a sixth resource category.

### Required PM-owned follow-through

The next PM deliverable is a **controlled, document-only architecture revision** integrating PM19 through the exact dependent locations below. This is PM-owned follow-through, not a department order and not implementation authorization.

- PR18 P6 §§4.5–4.5.3.
- Process-start and no-handoff oracle.
- P6B-T30–T36 and T43.
- ADR §5.2.4.
- Engineering Rolling Slate §§17.4 and 18.

The revision must preserve PM18's valid decisions, integrate PM19's corrections, explicitly distinguish successful-return Job-list association from the undocumented in-flight interruption, carry the exact no-breakaway invariants, define the limited HGC observation and planned/unplanned session-loss states, and retain the existing five resource categories.

**After the controlled revision is prepared and exact-pinned, PM must separately decide whether to dispatch a targeted independent QC follow-up.** No post-PM19 QC order is currently issued or active. Do not describe a department as awaiting work, and do not treat the absence of a department order as cancelling PM's own required next deliverable.

### Live repository state re-fetched for this checkpoint

- Canonical `main`: `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.
- PM continuity PR #9: open, draft, unmerged; branch `project-continuity-context-2026-12-26`; head `651f7a292fe3a5cda03d51d078fd64a778e86785`; base `main@7e4764ae7cb26f31debb9ca440d52af37dd91248`; 26 changed paths. Pre-update `PM_STATE.md` blob: `f61cd49b7b620a6a14b7adfe560992ae6a7e816a`. This checkpoint is being recorded on PR #9 only; it does not update `main`.
- PR #16: open, non-draft, unmerged; head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`; 30 changed paths.
- PR #18: open, draft, unmerged; head `e77ed09c41971d3208715ead26d22c0dda7e1eba`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; five changed Markdown paths. Its architecture documents remain predecessor inputs; they are not changed by this checkpoint.
- PR #19: open, draft, unmerged; head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; one changed path (OM ledger).
- These are point-in-time source references. Re-fetch all relevant refs, complete changed-path sets and exact blob pins before any subsequent revision or QC dispatch. Stop on any mismatch.

### Authorization and preservation boundary

- PM19 issues no new Engineering, Design or QC department order. This checkpoint also issues none.
- No architecture edit to PR #18, no other PR edits, no source implementation, tests, CI, target/workstation/process/service inspection, runtime operation, model/API/inference start, target install, RAG/`E:\\RAG` modification, campaign activity, merge, release or Executioner work is authorized by this checkpoint.
- Preserve PM14–PM19, QC-ENG-ARCH-007/008, PR #9/#16/#18/#19 and their pinned inputs, model/runtime identities, qualification history, Open WebUI data, `E:\\RAG`, and the prepared 72-job campaign.

## Mandatory startup procedure for continuity chats

1. Read this file first from the live PM continuity branch, not an assumed copy on `main`.
2. Read [CONTINUITY_CONTEXT.md](./CONTINUITY_CONTEXT.md) second for stable architecture, rationale, governance and provenance.
3. Read [PROJECT_CONTINUITY_INDEX.md](./PROJECT_CONTINUITY_INDEX.md) third for the document map, ownership and source hierarchy.
4. Read the current Executioner-owned `EXECUTIONER_STATE.md` from branch `executioner-state-continuity`. Do not edit it from the PM role.
5. Verify live GitHub state: canonical `main`, PM-document branch and PR #9, relevant feature PRs and branch heads, PR diffs/comments/reviews, Issue #5's latest relevant comments, changed files, exact source identities, workflow runs and artifact identities where relevant.
6. Reconcile these records with the user's latest explicit decisions and target-machine evidence. Clearly label claims as confirmed, user-reported, inferred, planned, untested or superseded.
7. At the end of every materially relevant PM response, update this rolling record on GitHub with the changed fact, evidence, authorization status and next decision. Do not update it for unrelated conversational turns.
8. Verify every GitHub write by fetching the resulting file and confirming the returned blob/commit identity. Never claim an update succeeded before confirmation.

A handover, memory summary or previous chat's final response is a locator for this procedure, not an authority source.

## Historical PM checkpoint — 2026-12-27 (superseded by the 2026-12-28 PM19 checkpoint)

**Historical snapshot only.** This section records the PM state at its dated checkpoint. It is superseded by the current PM19 checkpoint above wherever status, authority, pins or next action differ. Retain the following text for provenance; do not treat dated 'current' labels inside it as live status.

### Current authority and document state

- This conversation is operating as the **Project Manager** workspace following the user's explicit reassignment. PM owns programme scope, priorities, sequencing, written orders, risk, acceptance and PM continuity records.
- The PM-owned continuity set is on branch `project-continuity-context-2026-12-26`, delivered through [PR #9](https://github.com/ianbencher-hash/localai/pull/9). PR #9 remains open, draft and unmerged. Do not use the older PM_STATE copy on `main` as the current operational state.
- [PROJECT_CONTINUITY_INDEX.md](./PROJECT_CONTINUITY_INDEX.md) has been added as a structural map explaining why the three established records remain separate. It does not replace PM_STATE or CONTINUITY_CONTEXT. Required session order is PM_STATE first, CONTINUITY_CONTEXT second, index third, current Executioner record fourth, then live GitHub verification.
- [CONTINUITY_CONTEXT.md](./CONTINUITY_CONTEXT.md) remains the durable architecture/rationale record. It has not been changed in this continuity repair.
- [EXECUTIONER_STATE.md](https://github.com/ianbencher-hash/localai/blob/executioner-state-continuity/EXECUTIONER_STATE.md) is Executioner-owned and must not be edited by PM. Latest live PR #11 is open/unmerged, non-draft, head `1dbd56763c590df8574ebe4521ab2df55500a212`, base `5e7c421f187f6e30abb4954e206c1718923e72b6`, with one changed file: root `EXECUTIONER_STATE.md`; current file blob `eafee06b4ea149daa8ecd6cd43873f007dccd070`. The newest section still predates the user's returned 56-path scan, so the Executioner owner must incorporate the scan result in its next update. PM must not edit this record.
- Canonical `main` was live-verified at `3315fc1c6925b48257605dc89e6c93b48e67915c`. PM branch, PRs and main are distinct sources; verify current refs before acting.

### Current implementation and target gate

- [PR #16](https://github.com/ianbencher-hash/localai/pull/16) remains open, non-draft and unmerged at `ef7af0047ca0c23a990b751e9de8eac1e32c6375`, based on `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`.
- Validation package `0.5.0-validation.6` has exact-head source/CI and package-integrity evidence: four Windows PowerShell 5.1 workflows passed; both package lifecycle runs report 502 assertions and zero failures; its 56 payload entries were independently matched to the archive. This proves the scoped source/CI/package checks only, not complete target preservation or target installability.
- The policy-specific `ExecutionPolicy.json` historical-baseline correction is technically sound. It did not resolve all existing-target preservation requirements.
- The user's reported target installer attempt stopped at `Config/Benchmarks/TaskScaleDrift/Scenes/TaskScaleLadder.json` with an unrecognized-existing-file refusal. The Executioner identified that the three existing TaskScale scene files were absent from the installer's historical baseline map and lifecycle fixtures. The refusal occurred during preflight, before backup creation and payload copy; the user's read-only checker reported no LocalAI files changed.
- The user supplied read-only, installer-normalized identities confirming all three local scenes match the accepted Phase 2.3 predecessors:
  - `TaskScaleLadder.json`: Git blob `b9f508479540024a6cbb786c3d68cc136ebbec70`; raw SHA-256 `93b15c535c8fd9665a411a45da4f002bd0d420c097c2737b143b5559ea2afb22`; 29,325 bytes.
  - `SequentialRpgDrift.json`: Git blob `d9b3e1c08f5a35654e9875c47cfb3f26f64f0430`; raw SHA-256 `b0c8da82391a4b38c4a5ba591f869224f715f840c11170e147bf38a3fef67908`; 8,482 bytes.
  - `RefusalCalibration.json`: Git blob `5eda7eda7eb3982dd0b650bbb5c02df127c49a10`; raw SHA-256 `2f3b1a23cbb67985b8e0db4a75da1fcfb4fff50175880eaaf8982424690290ee`; 11,312 bytes.
- The latest Executioner handoff is [Issue #5 comment 8111357651](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8111357651). It recommends adding only those exact path-specific baselines and immutable fixtures, exercising all three together with actual-installer positive and one-byte-tamper negative transactions, and auditing every pre-existing target file overlapping the full package manifest before another target attempt.
- **Bounded correction order ISSUED and source pin corrected:** [Issue #5 comment 8112393479](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112393479). The initial version contained an unresolvable commit SHA. Following Executioner's pre-edit stop report [comment 8112448970](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112448970), PM verified the accepted Phase 2.3 commit `33e64c7f977efaa61a9c301a954614da1c122264`, fetched all three scene files from that commit and confirmed the expected Git blob IDs. PM amended the controlling order in place and recorded the correction at [comment 8112469941](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112469941). Executioner may resume from the pre-edit provenance gate after re-fetching the amended order and independently confirming the source identities. All other scope, tests, audit requirements and exclusions remain unchanged. Stop for PM review. No target installation is authorized; any subsequent target retry requires separate user authorization after PM review of the replacement package.

### User-run scan delegation and evidence quality — 2026-12-27

The user explicitly prefers the PM to request focused, read-only workstation scans when local target state is the authoritative evidence source or when a user-run scan is materially faster and more reliable than extended GitHub crawling. Do not avoid asking the user to perform work merely on the assumption that users prefer not to be bothered. The user is willing to spend additional time and effort for the best result. Give precise scope, outputs and non-mutation boundaries; avoid duplicate scans and known-inferior routes.

The corrected `Check_LocalAI_ExecutionCampaign_56_Path_Identities.bat` report and the exact validation.6 manifest comparison have now been returned and reviewed:
- 50 of 56 package paths report PRESENT; six report MISSING.
- All six reported-missing paths are diagnostic scripts under `Launcher/Engine/Diagnostics`.
- No path reports NON_FILE or ERROR.
- All 50 present-file raw SHA-256 and byte-length pairs were compared against the exact PR #16 validation.6 artifact manifest. The three TaskScale scene SHA-256 identities match their accepted Phase 2.3 source.
- Both Git-blob columns incorrectly show `da39a3ee5e6b4b0d3255bfef95601890afd80709`, the SHA-1 of empty content, for every present path including non-empty files. These columns are invalid and must not be used for identity decisions. The checker defect's root cause remains unisolated. Do not repeat the scan merely to regenerate the same invalid columns.

### PM review — 56-path overlap audit and thermal predecessor decision

**Disposition: accept the audit as path-complete and the 56 path identities as classified. It is not target-install-ready.** PR #16 was live-verified open, non-draft and unmerged at head `ef7af0047ca0c23a990b751e9de8eac1e32c6375`, base `64e15eebab04608872ad076198a9189541f9000f`, with the same 30 changed paths required by the original order. The report identifies artifact `17951733696` from PR workflow `52050931835`; outer artifact length 371,211 bytes and SHA-256 `bfa0fb44db1033de7e8fa07b343cac826d05db8f47b3c8899e0dc1dcda345f20`; inner installer ZIP length 378,185 bytes and SHA-256 `a97ba63f086561ec0be61933b0d6fc1bf9cadca1f2488fb9d7a0228c7f1a4f4a`. The returned artifact audit reports 56/56 manifest payload paths, SHA-256 values and byte lengths matching the ZIP.

The complete path disposition is:
- **31** exact current-package matches.
- **5** established historical predecessors with existing baseline and fixture evidence: three TaskScale v0.1.3 module/runner/utility files, TaskScale ExecutionPolicy, and Qwen35Inference runner.
- **2** protected Standalone Workbench v0.17.0 files: preserve-only.
- **3** TaskScale scenes: exact predecessor identities pinned to accepted Phase 2.3 commit `33e64c7f977efaa61a9c301a954614da1c122264`, but required path-specific installer baselines and immutable workflow/lifecycle fixtures remain outstanding.
- **2** thermal-pacing files: exact historical predecessor identities independently established at immutable commit `145f7d706d20f2610c8daa61c9680f8f32737eea` (details below); CI fixture and actual-installer lifecycle coverage remain outstanding.
- **7** unrecognized/mismatched existing files: remain fail-closed. No new baseline is authorized for these paths.
- **6** diagnostic scripts: explicitly missing at scan time; they are new-file additions, not existing-file overwrite conflicts.

The thermal files' two existing path-specific SHA-256 baseline values in the exact installer are confirmed against the immutable source commit `145f7d706d20f2610c8daa61c9680f8f32737eea`. PM independently fetched each exact path and verified Git blob, raw SHA-256 and byte length:
- `LocalAI/Launcher/Engine/Compute/ThermalPacing.ps1`: Git blob `b0460c5374838ee17717d4821c785788aad359f3`; SHA-256 `380bba39a9f3d31bbf6b26a7b075ac537cc27691c6953774c4fbabc88cb0d2a7`; 6,723 bytes.
- `LocalAI/Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1`: Git blob `750573a0e693ab2ca6ad6b8dbf295ff8f9c335be`; SHA-256 `edc562d7cec5d7bf7f5a0b0e6808400e4d36720c2c7c75060cce50343273bf52`; 3,446 bytes.

**PM decision:** the existing collector-derived path-specific baselines, now corroborated by exact immutable Git source identities, are sufficient to establish these two files as known historical predecessors. They are not sufficient to close the installer-validation gate without reproducible workflow fixtures and actual-installer lifecycle tests. The existing validation workflow already checks out commit `145f7d...` for the Qwen35Inference runner, but its sparse checkout currently includes only `run.ps1`.

### Current Executioner follow-up and acceptance boundary

The original bounded scene-preservation and complete-overlap order remains at [Issue #5 comment 8112393479](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112393479), with the corrected Phase 2.3 source pin. PM reviewed the completed audit and issued a supplementary bounded fixture-coverage order at [Issue #5 comment 8113284334](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113284334). It directs Executioner to:
1. Revalidate PR #16 exact head/base/state/diff before any edit; stop on drift.
2. Extend the existing immutable commit `145f7d...` fixture checkout to include both thermal files, verifying exact Git blobs, raw SHA-256 and lengths.
3. Keep the two existing thermal path-specific baseline values unchanged; add source-provenance comments if needed.
4. Exercise both exact thermal predecessors in an actual-installer positive disposable transaction, and separately one-byte-tampered versions of each in fail-before-apply negative transactions with full workspace path/SHA-256 before/after equality.
5. Complete the original three-scene path-specific baselines, immutable fixtures, positive transaction and independent one-byte-tamper negative transactions.
6. Keep all seven unrecognized paths fail-closed, preserve the exact Workbench pair, add no speculative baseline, run the required exact-head Windows PowerShell 5.1 PR and package-push workflows, inspect the resulting artifact/inner ZIP, and stop for PM review.

No second full scan is needed. Use the existing scan and artifact evidence. No target installation/retry, target file modification, runtime/model/API/inference, smoke, telemetry, queue, benchmark, preset promotion, PR merge or workstation setting change is authorized. The audit's acceptance is not authorization to install.

PM review and supplementary scope are recorded in [Issue #5 comment 8113284334](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113284334).

### Validation.7 CI failure and PM correction order — 2026-12-27

**Current disposition: IMPLEMENTED, CI FAILED; do not accept or install validation.7.** PR #16 remains open, non-draft and unmerged at head `a03d6e09b49d5bad5aae4a48644000efaca67124`, on the original base `64e15eebab04608872ad076198a9189541f9000f`. Live PR metadata confirms the 30-path aggregate diff is unchanged. A compare against prior head `ef7af0047ca0c23a990b751e9de8eac1e32c6375` confirms this implementation delta is exactly one commit and exactly five authorized files: workflow, installer, lifecycle test, README and package handoff. No extra path or base drift.

All four exact-head Windows PowerShell 5.1 workflows completed:
- Integrated package PR [52066080814](https://github.com/ianbencher-hash/localai/actions/runs/52066080814): FAILED in installer lifecycle step 31.
- TaskScale orchestration PR [52066080821](https://github.com/ianbencher-hash/localai/actions/runs/52066080821): PASSED.
- Thermal pacing PR [52066080877](https://github.com/ianbencher-hash/localai/actions/runs/52066080877): PASSED.
- Integrated package push [52066074614](https://github.com/ianbencher-hash/localai/actions/runs/52066074614): FAILED in the same installer lifecycle step 31.

The two failed integrated jobs both pass the new thermal fixture extraction checks for raw Git blob, raw SHA-256 and length. They then fail at the thermal-specific assertion comparing the installer's CRLF-normalized Git-blob helper result with the raw Git blob. Upload step 32 is skipped, so neither failed run produced a replacement package artifact.

PM independently re-fetched the two exact files from immutable commit `145f7d706d20f2610c8daa61c9680f8f32737eea` and verified the distinction:
- `Launcher/Engine/Compute/ThermalPacing.ps1`: raw Git blob `b0460c5374838ee17717d4821c785788aad359f3`; normalized helper blob `0ef535018824bbb280d3b650a52a65eddafe233e`.
- `Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1`: raw Git blob `750573a0e693ab2ca6ad6b8dbf295ff8f9c335be`; normalized helper blob `07432fcdc81d5f71c133f04a3b75fd2ffb17fe15`.

The two source Git blobs contain CRLF line endings. The helper's deliberate CRLF-to-LF transformation therefore produces a different normalized Git blob identity. The raw Git blob IDs, raw SHA-256 values and lengths are consistent. This is a **lifecycle assertion defect**, not source provenance failure. The production installer baseline entries for these two paths are SHA-256 (64 hex characters); the installer only converts 40-character Git-blob baseline entries through the normalization helper. Thus these thermal upgrade decisions use direct raw SHA-256 comparison. No production baseline correction and no change to global normalization semantics is needed.

PM posted the bounded corrective order at [Issue #5 comment 8113451856](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113451856). It requires:
1. Revalidate PR #16 exact head/base/state/diff before edits; stop on drift.
2. Retain the pinned commit and exact raw fixture Git blob, SHA-256 and length verification.
3. Remove/correct thermal-specific checks that compare the normalized helper result to the raw Git blob. Do not alter the helper or global normalization.
4. Ensure thermal one-byte-tamper tests compare the modified raw SHA-256 against the accepted raw fixture hash; raw Git identity, if checked, must be compared with `git hash-object --no-filters`, not the normalized helper output.
5. Preserve the combined positive actual-installer transaction and five independent negative transactions with full workspace path/SHA-256 before/after equality.
6. Keep seven unrecognized target files fail-closed, Workbench preserve-only handling unchanged, all five fixture sources unchanged, and both thermal SHA-256 baselines unchanged.
7. Rerun all four exact-head Windows PowerShell 5.1 PR/push workflows, independently inspect the successful replacement artifact/inner ZIP and all 56 manifest entries, then stop for PM review.

No rerun of the current failed attempts without a code correction is useful. No target installation/retry, target modification, runtime/model/API/inference, smoke, telemetry, queue, benchmark, preset promotion, merge or workstation setting change is authorized. No replacement artifact exists yet. The 56-path audit and classification remain accepted; they do not waive the outstanding source/CI lifecycle gate.

### Validation.7 corrected thermal assertions — source review passed, CI queued (2026-12-27)

The corrective implementation is committed on PR #16 at head `bcbce8b7e471fad83eb4329d8b464f26e6dc9eaa`. Live PR metadata confirms open, non-draft, unmerged, original base `64e15eebab04608872ad076198a9189541f9000f`, and 30 aggregate changed files. Compare against previous head `a03d6e09b49d5bad5aae4a48644000efaca67124` confirms exactly one commit, one changed path: `Tests/InstallerLifecycle/Test-ExecutionCampaignInstallerLifecycle.ps1`.

PM independently inspected the exact commit, one-file patch and relevant source sections. **Narrow source review passes**:
- Thermal fixtures continue to verify exact raw Git blob using `git hash-object --no-filters`, raw SHA-256 and byte length.
- The invalid assertion comparing `Get-GitBlobSha1` CRLF-normalized output with the raw Git blob was removed. No production helper/global normalization logic was changed.
- Each of five independent tamper cases checks changed raw SHA-256, changed raw Git-blob identity, preserved original byte length, actual-installer nonzero rejection, and complete disposable-workspace path/SHA-256 equality after rejection.
- The combined positive actual-installer transaction remains present.
- All three TaskScale scene normalized-identity assertions remain unchanged.
- The one-file correction changes no installer, workflow, production baseline, README or package handoff.

Corrected-head runs were checked twice and remain queued:
- Integrated package PR [52066989264](https://github.com/ianbencher-hash/localai/actions/runs/52066989264).
- TaskScale orchestration PR [52066989474](https://github.com/ianbencher-hash/localai/actions/runs/52066989474).
- Thermal pacing PR [52066989226](https://github.com/ianbencher-hash/localai/actions/runs/52066989226).
- Integrated package push [52066983138](https://github.com/ianbencher-hash/localai/actions/runs/52066983138).

PM source review and current queued status are recorded at [Issue #5 comment 8113571875](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113571875).

**Current disposition: corrected source review passed; exact-head CI pending.** Do not claim the combined positive or five negative lifecycle transactions have passed until the integrated workflow runs complete. A validation.7 artifact does not exist until successful upload; after successful CI, independently inspect the archive and inner ZIP and verify all 56 manifest entries, paths, hashes and lengths, then stop for PM review. No target installation/retry, workstation modification, runtime/model/API/inference, smoke, telemetry, queue, benchmark, preset promotion or merge is authorized.

### Executioner bug-list / defect-record discovery — 2026-12-27

The user asked for the previously requested Executioner bug-list-style Markdown file. A focused search of the current repository records and the user's Library did not locate a separate, dedicated bug-list/defect-register file. The only located Executioner-owned Markdown record is the root `EXECUTIONER_STATE.md` on branch `executioner-state-continuity` (PR #11). It is a chronological continuity and handoff record containing prior defects, failed checks and repair history; it is not a concise, maintained bug register and should not be misrepresented as one. The latest file blob is `eafee06b4ea149daa8ecd6cd43873f007dccd070`.

The packer error-report filename/path mentioned in the latest Executioner handoff also remains unidentified. Do not invent a local Logs path or conflate the packer report with the defect register. A dedicated register and mandatory new-Executioner read/receipt should be considered as a separate PM process improvement; no new file or implementation scope is created by this checkpoint.

### Benchmark operating context and intent

- The current delivered benchmark capability is limited to a subset of working single-module benchmarks across four models. The user estimates roughly 48 possible runs in that fallback set; they require manual launches and another button press about every 30 minutes. Other benchmark lanes are not currently working.
- This manual intervention is a current operational burden arising in the context of earlier order-management mistakes, incomplete implementation and limited automation. Do not mischaracterize it as proof that the benchmark controller itself is fundamentally defective.
- The user's intended programme is to repair the underlying defects and deliver a functioning installer before moving to the newer benchmark capability. The user may still run some legacy single-module benchmarks as a fallback if the delivery does not land; this does not change the priority or authorize a target action.
- Preserve the intent that long benchmark sessions should be schedulable and resumable without requiring the user to press a button every half-hour. The design should support bounded sequencing, cooldowns, recovery and continuation, while preserving logs/evidence and thermal policy. Treat detailed implementation design and execution as separate scoped work, not as an invitation to improvise changes during a continuity repair.

### Immediate PM next actions and prohibitions

1. **DONE:** reconcile the PM continuity set on the PR #9 branch. The index, PM_STATE-first reading order, rolling operational checkpoint and removal of the raw pasted tail have been written and read back. CONTINUITY_CONTEXT remains unchanged because its durable architecture/rationale role did not change.
2. **ISSUED / CORRECTED:** controlling order [comment 8112393479](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112393479) was amended in place with the resolvable accepted Phase 2.3 source commit. PM correction is recorded at [comment 8112469941](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112469941).
3. **NEW READ-ONLY EVIDENCE RECEIVED:** the user-run 56-path scan reports 50 PRESENT, six MISSING, zero NON_FILE/ERROR. PM clarification [comment 8112976677](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8112976677) confirms raw SHA-256 plus byte length can directly match the PR #16 package manifest; the scan's repeated empty-file Git-blob hashes are invalid. Executioner may resume the original bounded order from the inventory-audit stop, compare every reported value and return the path-by-path classification. Do not repeat the full scan. Stop for PM review after exact-head CI and independent artifact inspection.
4. The standalone Executioner bug-list document was not located. Do not substitute `EXECUTIONER_STATE.md` for it; a separate defect-register/onboarding change requires a bounded PM decision.
5. Do not authorize target installation by implication. Re-review the replacement package and target-preservation evidence first; obtain the user's separate approval before retry. No target installation/retry, local file changes, runtime/model/API/inference start, smoke, telemetry, queue execution, benchmark launch, preset promotion or merge is authorized.

## Current governance and authorization

- **PM:** owns scope, priorities, sequencing, work orders, risk, acceptance and authorization gates.
- **Executioner:** implements and tests bounded tasks only after an issued PM order; does not change programme priorities.
- **Benchmark Reviewer:** independently assesses benchmark evidence; does not own implementation.
- **User:** retains the approval gates specified in the controlling order, including target installation/update, runtime/inference/benchmark execution, queue or lane release, preset promotion and merges where required.
- A document labelled **Proposed for PM issuance** is not automatically an issued order. Preserve this distinction until an explicit PM issuance or user decision resolves it.

## Current repository snapshot

The following is the last live snapshot available to this record; re-check before acting.

- Default `main` at the latest live check: `3315fc1c6925b48257605dc89e6c93b48e67915c`. This supersedes the earlier recorded `7e4764ae7cb26f31debb9ca440d52af37dd91248` as the current main HEAD; the latter remains the merge base for the open PR branches below.
- PR #7: open, unmerged, currently reported mergeable; head `8d164b4fb2d58fef83e7d5c836360f0c6932871d`, base SHA `7e4764ae7cb26f31debb9ca440d52af37dd91248`.
- PR #8: open, unmerged, currently reported mergeable; head `64e15eebab04608872ad076198a9189541f9000f`, base PR #7 head `8d164b4fb2d58fef83e7d5c836360f0c6932871d`. Its validated executable/test/workflow head is `89e7873abf1674c20df976b6f0329fd51e1074a7`; later PR head adds documentation only. CI run #116 completed successfully, with 244 installer lifecycle assertions, 43 payload hashes, historical upgrade coverage, unknown-variant fail-closed rejection, Workbench preservation, clean install/idempotence and rollback. Artifact SHA-256: `b0fcee024be105fcc2774d8221a6b3a461b807240e82c6b75addc7be623e62cf`.
- PR #9: open/draft, documentation-only continuity-context PR; branch `project-continuity-context-2026-12-26`, base SHA `7e4764ae7cb26f31debb9ca440d52af37dd91248`. Its changed-file list remains `CONTINUITY_CONTEXT.md` and `PM_STATE.md`. Its head advances with each PM_STATE update; re-fetch live PR metadata rather than retaining a supposedly current head SHA.
- PR #7 and #8 must not be merged, closed or rewritten without explicit authorization.

## Separate proposed task: legacy Workbench menu suppression (not the current Executioner assignment)

**Candidate work order:** “Preserve the Legacy Workbench Menu Suppression” (full text supplied by the user in the PM conversation on 2026-12-26).

**Status at this snapshot:** The order remains **Proposed for PM issuance / NOT ISSUED**. The Executioner has instead now received the separate read-only order **Phase One Audit Report (2)** (Issue #5 comment `8098159874`). Do not begin menu-suppression implementation until a later explicit PM issuance.

**Purpose:** Promote the verified user-local launcher behavior that hides the legacy Standalone Model Benchmark Workbench from ordinary launcher discovery while preserving installed files and evidence.

**Verified source identities from the five-file reconciliation:**
- Tracked repository path `LocalAI/Launcher/Core/Launcher.ps1` blob on current `main`, PR #7 and PR #8: `eed682bfc9f564fae95204145f4e55776704accf`. (The shorter `Launcher/Core/Launcher.ps1` path in the work order is relative to the `LocalAI/` project directory.)
- Authentic uploaded patched file at `AutomatedUploads/Launcher/Core/Launcher.ps1` on `uploaderworkaround`: `ce67ef38bca18732baa1c3719dd4634f4b5d0d27`.
- Local patched file SHA-256: `b6300b3ed447bfb55147d355eabe155587b17eb8e5b0367d2e1b722d8b741105`.
- The only substantive local change is a case-insensitive suppression of exact module ID `standalone-model-benchmarks` in `Get-DiscoveredModules`, with a log entry and `continue` before entry-point path resolution.
- These are reference identities only. Re-fetch current source and branch heads at task start; never overwrite later changes based only on these values.

**If issued, the scope is exactly the supplied work order:**
- Start from freshly verified canonical `main`, not PR #7/#8.
- Reapply the behavior only; do not copy the old full launcher file.
- Add regression coverage in a disposable synthetic workspace, including case-insensitivity, ordinary module preservation, no file/evidence mutation, logging, unchanged disabled/invalid-manifest/path-containment behavior, and Windows PowerShell 5.1 parse/behavior tests.
- Source-only branch and PR; stop for PM review.
- No target install, BAT execution, runtime, inference, benchmark, queue, preset, `E:\RAG`, OMEN/driver/fan/BIOS/power-setting changes.
- Do not alter PipelineRunner manifest or runner, installer/package/baselines, Workbench v0.17.0 files, PR #7 or PR #8.
- The separate PipelineRunner manifest synchronization remains a separate future decision and is not bundled.

## Five-file reconciliation findings

The 2026-12-26 reconciliation verified all five supplied files and classified them as follows:

1. Workbench v0.16.4 documentation: authentic historical snapshot; preserve as history.
2. Model inventory notes: authentic older inventory; preserve as history, not current inventory.
3. `Launcher/Core/Launcher.ps1`: authentic local menu-suppression patch; candidate for narrow tracked promotion.
4. `PipelineRunner/module.json`: authentic older manifest. The PR #7/#8 base manifest includes `SelectedModelConfiguration.ps1` and `ThermalPacing.ps1` in `RequiredPaths`; default main did not at the recorded snapshot. Separate manifest-only synchronization may be warranted.
5. `PipelineRunner/run.ps1`: matches the installer baseline after CRLF-to-LF normalization; existing Execution Campaign installer owns the executable update. No separate patch is justified by this archive.

Manifest blob identities at the recorded snapshot:
- default `main`: `998ef2fa42a3021b562fd71928b94337a01f7d5d`;
- PR #7/#8 base: `701cb6705240926ee3095d9878f5db126b23a232`;
- supplied older local manifest: `2075f2d37ab5fe8d5e54146121588f224dac3bfa`.

## Stable boundaries that must survive handoffs

- Standalone Workbench v0.17.0 is protected legacy infrastructure for the original model-centred KoboldCpp benchmark environment.
- Qwen3.6 and Qwen4 use separate RustingStrata paths. Do not add them to the legacy Workbench.
- Qwen4 must first work and be benchmarked through its existing RustingStrata route; general-launcher integration is later.
- Do not conflate repository source, PR branches, installer package, uploader intake, and the user's local `C:\LocalAI` installation.
- Do not modify `E:\RAG` without explicit authorization.
- Do not treat static checks or CI as proof of target installation or runtime qualification.
- Preserve exact source hashes, line endings, run IDs, artifact hashes and provenance when discussing discrepancies.

## Earlier campaign / runtime programme state

The previous PM recovery programme prioritized restoration of existing benchmark operability, not broad architecture expansion. Recorded work included shared JSON helper/RequiredPaths repair, option 9 legacy-core isolation from Qwen pilot-review state, CI invocation correction, historical installer compatibility allowlisting, and CI #116 validation.

Important boundaries from that programme:
- Legacy 42-request core remains independent of Qwen3.6 pilot-review state.
- Qwen3.6 accepted RustingStrata 1.8.9 API smoke RunId `20261225_064253_897_debbbe0a` is transport/completion smoke only, not semantic qualification; do not repeat unless invalidated or explicitly approved.
- Seven-request semantic pilot remains held; preserve its established context/token budgets. No silent budget reduction.
- Archived 80-run standalone suite is unqualified; do not rerun by default.
- Matched 18-cell screen was 12 complete / 6 failed; do not repeat unchanged.
- Original standalone 18 remains BlockedMissingAuthority.
- Conditional Nemotron +6 remains held.
- Deferred llama.cpp test/download entries were to be hidden from ordinary menus while preserving implementation and installs.
- Do not revive older phase proposals without checking the latest controlling PM order and live state.

These items are inherited from the prior PM handover and must be revalidated against the newest PM synopsis / GitHub evidence before being treated as current actionable tasks.

## Completed Executioner order — exact-pair preserve-only installer regression

**Status: DONE+VERIFIED at source/CI level on 2026-12-26.** The controlling PM order is Issue #5 comment [8098385408](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098385408).

Purpose: close the one remaining Phase One P0 qualification gap by exercising the actual extracted Execution Campaign v0.5 installer apply path in a disposable Windows PowerShell 5.1 workspace seeded with the authentic exact Standalone Workbench v0.17.0 pair.

**Authentic pair independently verified from GitHub:**
- Source commit: `uploaderworkaround@8dc2dd4d38faecaee1ab1bc4836ce5dbe08cba35`.
- `AutomatedUploads/Launcher/Modules/StandaloneBenchmarks/run.ps1`: SHA-256 `2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d`; Git blob `a407879711c0019b28fa79eb25b0820b6845c693`.
- `AutomatedUploads/Launcher/Modules/StandaloneBenchmarks/module.json`: SHA-256 `c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad`; Git blob `c6a30cc7a43d9c602811b26ff336d4ed86aa3a4b`.
- Both expected SHA-256 values were recomputed from the fetched GitHub contents and matched. The exact Git blob IDs were also checked at the pinned source commit.

**Execution constraints:**
- Create a new follow-up branch from freshly verified PR #8 head; do not commit to or alter PR #8. The stacked PR must target the PR #8 branch. At order issuance PR #8 head was `64e15eebab04608872ad076198a9189541f9000f`; re-fetch before branch creation.
- Add exact pair as labelled test fixtures or retrieve from pinned commit; never add them to production payload or substitute the repository mirror.
- Extend the current installer lifecycle suite to run the real installer apply in a disposable workspace containing the exact pair. Prove all other 41/43 payload entries install correctly while the pair stays present with unchanged hashes, lengths and timestamps and is not backed up/replaced.
- Add actual installer negative transaction with one pair member altered: installer must reject before apply and leave every workspace file path/hash unchanged.
- Keep existing direct selection, historical upgrade, unknown-variant, clean install, idempotence and rollback tests.
- Windows PowerShell 5.1 exact-head CI must pass. Report branch/base/head, changed files, fixture provenance/hashes, CI run and assertion count; then stop for PM review.

**Strict exclusions:** no production installer changes under this test order; no target install, BAT, reboot, runtime, inference, benchmark, queue, semantic pilot, matrix, preset promotion or merge; no edits to PR #7/#8/#9; no Workbench production files, PipelineRunner manifest/runner, installer baselines or payload modifications; no `E:\RAG` or machine-setting changes. If the production installer fails the positive or negative transaction, stop and report the exact failure for a separate PM decision.

The full issued scope and acceptance criteria are in Issue #5 comment 8098385408. This order does not declare Phase One closed in advance.


## Latest Executioner handover checkpoint (2026-12-26)

**Source:** User pasted the Executioner's complete reconciliation report, the full proposed menu-suppression work order, and all subsequent Executioner / PM checksum-correction messages into the current continuity conversation. Upload limit is currently blocking further file uploads; these pasted records are the available latest evidence. Do not ask the user to upload them again.

### Executioner status at the original 2026-12-26 handover (historical)

At that checkpoint, the Executioner explicitly acknowledged the menu-suppression work order as **proposed, not authorized** and was waiting. This remains a separate, non-current task. The later Phase One audit and exact-pair preserve-only regression order did not issue it.

No source implementation, tests, feature branch, new PR, target installation, BAT execution, runtime start/stop, model load, inference, benchmark, queue work, preset promotion, `E:\\RAG` access/write, OMEN/driver/fan/BIOS/power-setting change, or merge was performed as part of this handover.

### Checksum correction — settled, do not reopen without new contradictory evidence

The Executioner initially asserted an incorrect alternative Git blob SHA:
- Incorrect and withdrawn: `ce67ef38bca18732baa1c3719dd4634f4b5b0d27`.

The PM checked the live GitHub object and confirmed:
- **Correct blob:** `ce67ef38bca18732baa1c3719dd4634f4b5d0d27`.
- **SHA-256:** `b6300b3ed447bfb55147d355eabe155587b17eb8e5b0367d2e1b722d8b741105`.
- **Live path:** `AutomatedUploads/Launcher/Core/Launcher.ps1` on `uploaderworkaround`.

The Executioner then independently fetched that exact live GitHub file and confirmed the correct blob SHA. It explicitly withdrew its previous correction and acknowledged that the pasted work order contained the correct hash. This is now settled. Do not repeat the mistaken `...b5b0d27` value as a possible valid identity.

### Proposed work order identity and limits

- Title: **Preserve the Legacy Workbench Menu Suppression**.
- Prepared: 2026-12-26.
- Status: **Proposed for PM issuance**, still not issued.
- The full text is in the user-provided handout; its archive/ZIP SHA-256 is `6cc0ace3607c50ac8f499b822d56af583f3980045efa98b7f33188f7cc4c6e50`.
- If the PM later issues it, the Executioner must start from freshly verified current `main`, reapply only the narrow case-insensitive suppression for exact module ID `standalone-model-benchmarks`, and add real Windows PowerShell 5.1 behavior regression tests in a disposable synthetic workspace.
- It must prove normal modules remain discoverable with expected order/readiness; case-insensitive matching is limited to that exact ID; the hidden Workbench directory, manifest, entrypoint and representative evidence remain present with unchanged hashes; the hide action is logged; disabled-module, invalid-manifest and path-containment behavior is unchanged.
- Source-only feature branch and PR, then stop for PM review. Do not merge.
- Explicitly excluded: PipelineRunner manifest/runner, installer/package/baselines, Workbench v0.17.0 pair, target workspace, runtime/inference/benchmark/queue/preset activity, `E:\\RAG`, OMEN/driver/fan/BIOS/power settings, and any modification to PR #7/#8.
- The PipelineRunner manifest synchronization is a separate, later PM decision. Do not fold it into this task.

### Five-file source reconciliation remains unchanged

The five-file report confirms:
1. Workbench v0.16.4 documentation is historical and should be preserved as evidence.
2. Model inventory notes are an authentic older snapshot and should not replace newer reconciled notes.
3. The launcher file is a genuine local patch; it contains only the menu-suppression behavior difference.
4. The older PipelineRunner manifest is legitimate, not corrupt. A newer PR #7/#8 base manifest adds `SelectedModelConfiguration.ps1` and `ThermalPacing.ps1` to `RequiredPaths`; the existing Execution Campaign installer only checks manifest existence and does not own/update it.
5. PipelineRunner `run.ps1` matches the installer baseline after CRLF-to-LF normalization and is owned by the existing installer path.

The uploaded wrapper ZIP cited in the report has SHA-256 `ab4476cf4468324f17625be85c7ceb557d1919fdc3a0d177b66170b27ba11187`. The work-order handout package cited separately has SHA-256 `6cc0ace3607c50ac8f499b822d56af583f3980045efa98b7f33188f7cc4c6e50`. Do not confuse these two archives.

## Completed Executioner audit — Phase One Audit Report (2)

**Status: DONE+VERIFIED as a published read-only audit.** Report: Issue #5 comment [8098327420](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098327420). Controlling audit order: comment [8098159874](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098159874).

Audit disposition:
- Benchmark Campaigns option #4 wrapper dispatch: DONE+VERIFIED at source/CI.
- Shared JSON dependency/load order: DONE+VERIFIED at source/CI.
- Legacy 42-request option #9 independence from Qwen PilotReviews: DONE+VERIFIED at source/CI.
- Historical installer compatibility and altered-variant negative fail-closed test: DONE+VERIFIED at source/CI.
- Exact Workbench v0.17.0 preservation: HELD_FOR_REVIEW. Exact pair recognition/filtering is implemented and unit-tested, but a complete real installer apply transaction against a disposable workspace seeded with the authentic exact pair was not evidenced.
- CI #110 and #116 are successful exact-head Windows PowerShell 5.1 CI runs, not target installation or runtime proof. CI #116 validated code/test/workflow head 89e7873abf1674c20df976b6f0329fd51e1074a7 with 244 lifecycle assertions and artifact SHA-256 b0fcee024be105fcc2774d8221a6b3a461b807240e82c6b75addc7be623e62cf. The current PR #8 head 64e15e... is a documentation-only follow-on.
- Phase 2 target lifecycle remains unverified; Qwen semantic pilots/matrices remain held. Phase 3 active-path thermal reconciliation remains required; timer fallback is not temperature telemetry. Phase 4 menu deferral remains deferred. The separate Workbench menu-suppression proposal is still not issued.

The audit's recommended next task was accepted by the PM. This report does not authorize target activity or close Phase One until the preserve-only regression is completed and reviewed.

### Next chat sequence — corrected distinction (2026-12-26)

There are two separate chat tracks. Do not conflate them:

**Next continuity / PM chat:** `Review project overview (4)` (the series is currently at `Review project overview (3)`, with (4) expected next). This is the next chat that should read this GitHub synchronization record.

Its startup procedure:
1. Read this `PM_STATE.md` first, then `CONTINUITY_CONTEXT.md`.
2. Verify live `main`, PR #7/#8/#9, relevant branch heads, PR comments/diffs and exact source blobs.
3. Reconcile the user's opening instructions and latest synopsis against the saved handover. Do not assume older assistant proposals were adopted.
4. The exact-pair Workbench v0.17.0 preserve-only installer regression is accepted at source/CI level. The current issued Executioner assignment is Phase 2.1 Qwen3.6/RustingStrata 1.8.9 automatic cleanup under Issue #5 comment `8100855701`; verify live refs and scope before acting. Do not authorize target/runtime execution.
5. Do not revive the stale Phase 2A proposal.
6. Continue updating this PM record after every materially relevant response, and verify each GitHub write succeeded before reporting it.

**Next Executioner assignment:** Phase 2.1 Qwen3.6/RustingStrata 1.8.9 automatic cleanup, issued under Issue #5 comment `8100855701`. This is an implementation/test/CI task on a follow-up branch stacked on the current PR #8 head. No target runtime or inference activity is authorized.

The legacy Workbench menu-suppression order remains **proposed / awaiting PM issuance** as a separate implementation candidate. It is not part of the Phase One audit and is not authorized by that audit.


## Fixture-source decision — exact-pair Workbench installer regression (2026-12-26)

**Status: APPROVED / controlling amendment published.** The fixture-source blocker from Issue #5 comment [8098570709](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098570709) is resolved. PM decision/amendment: [Issue #5 comment 8098955312](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8098955312).

Pinned support-fixture source: `uploaderworkaround@c77ad4d450c90c1aee0bde65f6fdce3dfbdbd7ac`. Verified tree blob identities:
- `AutomatedUploads/Launcher/Engine/Compute/ThermalCooldownGate.ps1` → workspace `Launcher/Engine/Compute/ThermalCooldownGate.ps1`; blob `5eae7cc9abaf16c81641aacefd96746194e85378`, 3,992 bytes.
- `AutomatedUploads/Launcher/Engine/Benchmarks/NightlyQualification.ps1` → workspace `Launcher/Engine/Benchmarks/NightlyQualification.ps1`; blob `40083634eaccad1143dd9eb3650dd2328dd91f69`, 87,354 bytes.
- `AutomatedUploads/Launcher/Engine/Benchmarks/StandaloneBatchDisposition.ps1` → workspace `Launcher/Engine/Benchmarks/StandaloneBatchDisposition.ps1`; blob `9491591d1813b31ea12ee0157febaec3ac7ff5cf`, 2,324 bytes.
- `AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/NightlyExperimentPlan.json` → workspace `Config/Benchmarks/Standalone/NightlyExperimentPlan.json`; blob `630479163cbb3d5fc432bfb314a2b5522e82c6f9`, 18,524 bytes.

The plan parses as valid JSON: SchemaVersion 1, PlanId `Nightly_SingleModel_Launch_Qualification_v2_80_TraceSeparated`, TargetRunCount 80, four ordinary model conditions (Phi-4-mini-instruct, Nemotron-3-Nano-4B, Gemma-4-26B-A4B, L3-8B-Stheno-v3.2), and a separate DeepSeek reasoning-trace-only policy. The active NightlyQualification script's configured paths match these destinations.

The order amendment requires checking out the exact pinned commit, verifying all four Git blob IDs, extracting raw blob bytes to avoid Windows line-ending conversion, and computing SHA-256 from those extracted bytes. Stage the four files only into each disposable positive/negative target after copying canonical main. Do not modify canonical baseline. Preserve baseline Registry, Scenes, TemporaryProcessorCeiling and StandaloneBenchmarkUtilities; specifically do not substitute archived StandaloneBenchmarkUtilities blob `e4ba5dd530b0dd492f085a820b3dda563bb964d5` for canonical baseline blob `4e75a7de153a998c44c3967e577c90d4e0f2a7a5`.

These files are fixture-only: no production payload/manifest/source/module additions, no NightlyQualification execution, queue release, runtime, model job or benchmark. Resume existing PR #10/branch only after re-fetching refs. All original CI, positive/negative transaction, changed-file, no-merge and stop-for-PM acceptance requirements remain. If either PR #10 or PR #8 head moved, stop rather than silently rebase/retarget. If actual installer behavior fails after the completed fixture is staged, stop for a separate PM decision; no production installer edit is authorized.

PR #10 at decision time: head `1fe46b62a1ef4135fa695111964483b28e3e5869`, base PR #8 branch at `64e15eebab04608872ad076198a9189541f9000f`. PR #7/#8/#9 remain unchanged at the last verification. Phase One is not closed.


## PM acceptance — exact Workbench v0.17.0 preserve-only installer regression

**Status: DONE+VERIFIED for Phase One P0 source/CI acceptance.** PM review: Issue #5 comment [8100298348](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8100298348). The completed Executioner report is Issue #5 comment [8099175520](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8099175520).

Verified live PR #10:
- Branch `workbench-v017-preserve-only-regression-v0.1`, head `5e7c421f187f6e30abb4954e206c1718923e72b6`.
- Base branch `qwen36-semantic-pilot-readiness-v0.1`, base SHA `64e15eebab04608872ad076198a9189541f9000f`.
- Open, unmerged, non-draft; exactly two changed files: the integrated installer test workflow and `Tests/InstallerLifecycle/Test-ExecutionCampaignInstallerLifecycle.ps1`.
- No production installer, baseline, package payload/manifest, Workbench production file, canonical main file, or PR #7/#8/#9 changes in its diff.

Independently re-fetched exact-head CI and job logs:
- Push run #124: `51983289164`, job `160724497979`, success.
- PR run #125: `51983293939`, job `160724515396`, success.
- Both Windows PowerShell 5.1 lifecycle suites ended with 345 assertions passed.
- Positive actual installer apply: exit 0; all 41 remaining manifest payload entries individually matched SHA-256; authentic pair remained byte-identical and was not backed up.
- Negative actual installer transaction: one-byte partial pair rejected before apply, exit 1; full disposable workspace path/hash inventory unchanged.
- Historical upgrade, unknown variant, clean install, idempotence and rollback retained and passed.

This closes the fifth and final listed Phase One P0 criterion at source/CI level. Combined with the four previously accepted items, all five Phase One P0 acceptance criteria are DONE+VERIFIED at source/CI. It does **not** establish target-machine installation, runtime lifecycle, inference, semantic qualification or benchmark readiness. PR #10 remains unmerged and open; Phase 2 runtime lifecycle, Phase 3 thermal reconciliation and Phase 4 menu deferral remain separate. No target/queue/runtime activity or merge was performed.

## Completed Executioner continuity order — explicit PM-state locators and separate ownership

**Status: DONE+VERIFIED on 2026-12-26.** Controlling order: Issue #5 comment [8100303014](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8100303014).

Purpose: clarify the already-created Executioner continuity record and prevent another round of 404/path ambiguity. This is a documentation-only amendment to the existing PR #11, not a request to create another Markdown file.

Authoritative current locations:
- Executioner-owned record: repository-root `EXECUTIONER_STATE.md`, branch `executioner-state-continuity`, current head at issuance `f6de67fdbc248bbb8443095275721e7b62d152e7`, file blob `3ebcbaacad40ea28aea3c7930af1387f3c5d1921`, PR #11.
- PM-owned rolling state: `Projects/LocalAI_MainProject/PM_STATE.md`, branch/ref `project-continuity-context-2026-12-26`, current file blob `794e0264db972220f085cd733f742998b18f15a2`.
- PM-owned stable reference: `Projects/LocalAI_MainProject/CONTINUITY_CONTEXT.md`, same PM branch/ref, current file blob `64efc64f9cc94885bb929d9d13fa57745ec59966`.

The PM files currently live on the PR #9 continuity branch, not the default `main` branch, PR #10 branch or Executioner branch. Default-branch fetches and lookups against other branches may return 404; the correct retrieval must specify both the nested path and ref. PR #9 is still open/draft. Do not duplicate either PM document and never edit them from the Executioner role.

Required future startup order: read the existing `EXECUTIONER_STATE.md` from `executioner-state-continuity`; read PM_STATE and CONTINUITY_CONTEXT from `project-continuity-context-2026-12-26` using the exact paths above; then re-fetch latest controlling Issue #5 comments and verify live PR/branch/CI state. Update only the Executioner-owned file on its existing branch/PR, using the current fetched blob SHA and verifying the result. The order also calls for consolidating the duplicated Update discipline heading in the current file.

Live PR #11 at order issuance: open and unmerged; head `f6de67fdbc248bbb8443095275721e7b62d152e7`; base PR #10 branch at `5e7c421f187f6e30abb4954e206c1718923e72b6`. Its only changed path remains `EXECUTIONER_STATE.md`. The branch is behind the advanced PR #10 base relative to common ancestor `1fe46b62a1ef4135fa695111964483b28e3e5869`; do not rebase, force-push, retarget or merge under this documentation-only order. The Executioner completed the requested update and verification; PM acceptance is recorded below. PR #11 remains open/unmerged for the user's integration decision.

## Current PR snapshot — 2026-12-26

- PR #7 open/unmerged: head `8d164b4fb2d58fef83e7d5c836360f0c6932871d`, base main at `7e4764ae7cb26f31debb9ca440d52af37dd91248`.
- PR #8 open/unmerged: head `64e15eebab04608872ad076198a9189541f9000f`, based on PR #7.
- PR #9 open/draft at live head `531496d89a64f43f444ef512780b5520ddb9997f`, based on `main` at `7e4764ae7cb26f31debb9ca440d52af37dd91248`; branch `project-continuity-context-2026-12-26` holds PM_STATE and CONTINUITY_CONTEXT. Each PM_STATE write advances this branch; fetch PR #9 live metadata at startup.
- PR #10 open/unmerged: head `5e7c421f187f6e30abb4954e206c1718923e72b6`, Phase One P0 preserve-only regression source/CI accepted.
- PR #11 open/unmerged/non-draft: head `e097c6165901cb77e4a7cbef592c9910df8c7b07`, base PR #10 at `5e7c421f187f6e30abb4954e206c1718923e72b6`, one changed file (`EXECUTIONER_STATE.md`); PM acceptance recorded in PR comment `8100855148`. Five commits ahead/two behind; branch divergence intentionally preserved. No further Executioner documentation work is assigned.
- PR #12 open/unmerged/non-draft: head `decce80f937dddb32c536e4bc69ef866420d6a01`, based on PR #8 at `64e15eebab04608872ad076198a9189541f9000f`; three changed files (Qwen3.6 runner, focused synthetic auto-cleanup regression and existing CI workflow). Phase 2.1 accepted at source/CI level; PM acceptance comment `8101317826`.



## PM acceptance — Executioner continuity PR #11 (2026-12-26)

**Disposition: DONE+VERIFIED.** Controlling documentation maintenance order: Issue #5 comment [8100303014](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8100303014). PM acceptance comment: PR #11 comment [8100855148](https://github.com/ianbencher-hash/localai/pull/11#issuecomment-8100855148).

Verified live PR #11:
- Open, unmerged and non-draft; head `e097c6165901cb77e4a7cbef592c9910df8c7b07`.
- Updated `EXECUTIONER_STATE.md` blob: `fd32f3611745d66c9903e29bc965c06661d7c890`.
- The correction commit changed exactly one line in the requested paragraph relative to `73b39b9d338f102037ec83d6fc08f83586c15008`: `688a407…` is now labelled as a prior verified checkpoint, `73b39b9…` is identified as the subsequent continuity update, and future sessions are told to fetch live branch/PR state.
- The PR's base remains `workbench-v017-preserve-only-regression-v0.1` at `5e7c421f187f6e30abb4954e206c1718923e72b6`; changed files remain exactly `EXECUTIONER_STATE.md`.
- Compared with the PR #10 base, PR #11 remains intentionally diverged: five commits ahead, two behind; merge base `1fe46b62a1ef4135fa695111964483b28e3e5869`. No rebase, force-push, retarget or merge occurred.
- The required explicit PM file paths/ref, ownership boundaries, startup sequence and single Update discipline heading remain present. PR #11 is not merged; PM acceptance is not merge authorization.

**Priority decision:** Documentation maintenance is complete. No further Executioner documentation assignment is open. The next work returns to actual LocalAI defects, following the existing recovery order rather than inventing a new programme.

## Completed Executioner order — Phase 2.1 Qwen3.6/RustingStrata automatic cleanup

**Status: DONE+VERIFIED for source/CI acceptance.** Controlling source programme: Phase 2 item 4 in Issue #5's recovery-order comment [8083978967](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8083978967). Issued assignment: Issue #5 comment [8100855701](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8100855701). PM acceptance: PR #12 comment [8101317826](https://github.com/ianbencher-hash/localai/pull/12#issuecomment-8101317826).

Purpose: fix the reported lifecycle defect where the Qwen3.6/RustingStrata 1.8.9 accepted-smoke/start path leaves the server running until a separate manual unload/stop selection. The operator's manual unload is only a workaround; the requested behaviour is automatic cleanup.

At order issuance:
- PR #8 is open/unmerged at `64e15eebab04608872ad076198a9189541f9000f`, based on PR #7 head `8d164b4fb2d58fef83e7d5c836360f0c6932871d`.
- `LocalAI/Launcher/Modules/Qwen35Inference/run.ps1` at PR #8 has blob `0c222d3ae5af5adda98f5c108aeb03e0aac072c9`.
- `LocalAI/Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1` at PR #8 has blob `4f597c656ad7f2f5200605161d8c20335f1069f2`.
- `Start-RustingStrata189Qwen36` starts Qwen3.6 through `Start-Qwen36Server` using accepted smoke RunId `20261225_064253_897_debbbe0a`; it returns without invoking `Stop-Qwen36Server`. Menu option 20 remains a separate manual stop.
- The existing stop adapter performs the API unload handshake, exact-owner checks and post-unload process/port verification. The new wrapper must preserve PID plus process-start identity checks and must never kill by process name, guessed PID or port occupancy alone.

Implementation is limited to automatic cleanup around the 1.8.9 accepted-smoke/start wrapper, with a disposable Windows PowerShell 5.1 regression. Success and post-launch failure paths must attempt the exact release-1.8.9 stop adapter; cancellation before launch must perform no lifecycle action; primary and cleanup failures must both remain visible; failed ownership validation must preserve state and refuse foreign/reused process termination. Reuse the accepted smoke record; do not repeat inference. Keep the explicit manual stop menu option for recovery. The one-shot CLI technical benchmark and thermal policy are outside this order.

Branch/PR requirements: re-fetch PR #8 before branching; start a separate follow-up branch from its exact then-current head and target a new PR at the PR #8 branch. At issuance, the suggested branch is `qwen36-rustingstrata-auto-cleanup-v0.1`. If PR #8 or its base moved, stop and report rather than silently rebase/retarget. Do not modify PR #7/#8 or PR #11. Stop after exact-head source/test/CI evidence for PM review.

**Not authorized:** target installation/update, runtime start/stop, model load, inference, semantic pilot, benchmarks, queue/lane release, preset promotion, BAT execution, `E:\\RAG`, OMEN/GPU driver/fan/BIOS/power changes, merge, or Phase 2.2/2.3 work.


### Phase 2.1 independent review evidence

PR #12 is open, unmerged and non-draft at `decce80f937dddb32c536e4bc69ef866420d6a01`, targeting PR #8 branch `qwen36-semantic-pilot-readiness-v0.1` at base SHA `64e15eebab04608872ad076198a9189541f9000f`. Its exact changed files and blobs:
- `.github/workflows/test-execution-campaign-v0.5.yml`: `198d6941cf4497131969ba91df914e751483c898`.
- `LocalAI/Launcher/Engine/Diagnostics/Test-Qwen36RustingStrataAutoCleanup.ps1`: `65e712b22018852d6aa5b0669552b56c435b7afd`.
- `LocalAI/Launcher/Modules/Qwen35Inference/run.ps1`: `e102fd7d55a97cd5393cc160a16c6a0bf0dc7627`.
- `RustingStrataLifecycle.ps1` was not changed; blob remains `4f597c656ad7f2f5200605161d8c20335f1069f2`.

Exact-head Windows PowerShell 5.1 runs:
- Push run #140 `51995348462`, job `160762810406`: success.
- PR run #141 `51995354776`, job `160762830659`: success.
- Both logs and step summaries independently fetched. Each reported 35/35 focused auto-cleanup assertions and 244 installer lifecycle assertions; all other workflow stages passed. Artifact uploads succeeded: push artifact `17929044917`, PR artifact `17929648539`. These artifacts are CI-built installer outputs, not a final consolidated LocalAI release and not target installation.

PM accepted this as source/CI work only. It does not qualify target runtime, inference, semantic pilot or benchmark readiness. No merge or target operation occurred.

## Recovery sequence — preserve the controlling plan

The user explicitly confirmed that the existing recovery plan must not be reorganized: complete the known bug-fix sequence first, then prepare one coherent functioning update. Do not split intermediate engineering PRs into separate user-facing updates or start the final assembly/package stage early.

The current known sequence, derived from recovery order [8083978967](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8083978967), is:
1. **Phase 2.1 — Qwen3.6/RustingStrata 1.8.9 automatic cleanup:** DONE+VERIFIED at source/CI in PR #12; target lifecycle remains untested.
2. **Phase 2.2 — Qwen4/RustingStrata route:** ISSUED under Issue #5 comment [8101323965](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8101323965). It wires the already-present Qwen4-owned lifecycle adapter into a distinct visible menu route; no Qwen4 runtime or inference is authorized.
3. **Phase 2.3 — KoboldCpp orchestration:** next after Phase 2.2, from recovery order item 6. Task Scale and Sequential Drift Qualification must use RuntimeManager for verified start/port ownership/clean stop, without conflating KoboldCpp and RustingStrata.
4. **Phase 2 item 7 — legacy 42-request option-9 isolation:** already accepted at source/CI in PR #8 under PM acceptance [8087927534](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8087927534); do not reopen absent contradictory evidence.
5. **Phase 3 — workload-aware thermal pacing:** **ACCEPTED at source/CI level only** under PR #15 PM re-review comment [8106759840](https://github.com/ianbencher-hash/localai/pull/15#issuecomment-8106759840) and Issue #5 PM re-review comment [8106760394](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8106760394). The original source/CI-only order is [8106074256](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8106074256). PR #15 remains open and unmerged; no merge authorization is given.
6. **Controlled TaskScale / Sequential Drift target validation and queue execution:** **USER-SELECTED FULL SCOPE; user-operated.** On 2026-12-27 the user chose to rerun the applicable smoke screens, monitor actual machine telemetry alongside them, and start each eligible in-scope queue as it becomes available once its smoke and health gates pass. The user operates the workstation and dispatches workloads; PM owns the plan, evidence review and subsequent scope decisions. Before dispatch, verify the exact installed source/package state, runtime/model identity, profiles/configuration fingerprints, available queue inventory, prerequisites and stop criteria. Run only the existing approved TaskScale / Sequential Drift scope, one generation at a time, with KoboldCpp and RustingStrata kept mutually exclusive. Telemetry must be time-correlated with each smoke/queue run; missing sensors are recorded as unavailable, not interpreted as healthy. Use established user/system thermal limits; pause/stop affected work on smoke failure, identity/configuration mismatch, unexpected resource/thermal behaviour, or loss of the telemetry needed to judge safety. Capture actual RunIds, logs, fingerprints, queue outcomes, pauses/failures and telemetry for review. Refusal Calibration remains manual-review-only and non-promotable. This decision does not assign target execution to the Executioner or assistant, and it does not authorize unrelated Qwen matrices, next-batch execution or workstation setting changes. The user later separately authorized the validation package recorded below; that package is for this current target-validation gate and is not the final consolidated delivery. Analyse results before defining the next major batch.
7. **Next major benchmark batch and Campaign Generator — definition first; implementation deferred:** use current target results and the Benchmark-chat assessment to define the next workload, evidence and acceptance requirements. The Campaign Generator/Controller design v0.1 is accepted in principle with PM amendments, but its first implementation (local manifest compiler plus existing-runner adapter) must not start until the current TaskScale/Sequential Drift validation and analysis are complete. Issue separate scoped PM orders for the evidence/manifest foundation and Generator MVP. Keep benchmark engine/configuration implementation separate from menu cleanup, and do not duplicate existing scene IDs or execution engines.
8. **Phase 4 — menu decluttering:** **DEFERRED** until after the controlled benchmark/analysis gate and definition of the next batch's approved entrypoints. Coordinate the menu inventory and navigation design with the approved next-batch routes to avoid an immediate second menu rewrite. Keep menu cleanup as a separate implementation/PR from benchmark-engine changes; verify actual visibility, selectability and dispatch without launching workloads.
9. **Final integration and one-update delivery:** only after the approved bug-fix, benchmark-batch and menu work has passed PM review. Assemble approved changes in dependency order into one coherent update/package, run final package/install lifecycle regressions, and prepare the practical Windows handover. Any earlier target-validation package or release boundary requires an explicit PM/user decision; do not bypass the existing no-interim-installer constraint.

This is the current known recovery backlog, not a promise that no new defect will be found while testing. If new defects emerge, add them to the sequence through evidence-backed PM triage; do not silently reorder existing work.

## User delivery requirement — consolidated update and practical test handover

After all scheduled bug fixes are complete and accepted, prepare one coherent final functioning update for the user rather than asking them to install/test every engineering PR separately. Separate engineering branches/PRs are for review and test isolation; they are not separate end-user deliveries. A later, explicitly user-authorized validation package is a bounded exception for the current target-validation gate; it does not replace or cancel the eventual consolidated final delivery.

At that final delivery gate:
- Reconcile the accepted source branches, installer/package manifest and payload in dependency order. Verify the resulting complete update with the existing Windows PowerShell 5.1 installer tests, preservation rules, historical compatibility and rollback coverage.
- Do not merge PRs, install/update the target machine or begin runtime/benchmark execution without the applicable user authorization.
- Provide a brief, concrete change summary: exact modules/menus/runtime paths fixed and user-visible behaviour changed.
- Include a short software test checklist. It must explicitly cover that intended menu entries are visible and selectable, that menu actions dispatch to the correct runtime/feature (not merely that an entry appears), return/error handling works, owner-aware cleanup completes, and the intended benchmark entry points can launch/complete and write their expected records. Also list any features still held or not authorized.
- Distinguish what CI/package tests proved from what the user must verify in their installed software. Do not call the update fully validated until the user-side checks are actually completed.

The user specifically called out menu accessibility as **menus actually functioning**, not merely being present. Preserve that wording and test expectation in the final handover.

## PM acceptance — Phase 2.2 Qwen4 + RustingStrata route (2026-12-26)

**Status: ACCEPTED at source/CI level.** PM acceptance comment: PR #13 comment [8102145891](https://github.com/ianbencher-hash/localai/pull/13#issuecomment-8102145891).

Verified PR #13:
- Open, unmerged, non-draft, mergeable.
- Branch `qwen4-rustingstrata-menu-routing-v0.1`, exact head `bf647bfa046b952e49e5148ef8d02050da124521`.
- Base PR #8 branch `qwen36-semantic-pilot-readiness-v0.1`, exact base SHA `64e15eebab04608872ad076198a9189541f9000f`.
- Exactly five changed paths:
  1. `.github/workflows/test-execution-campaign-v0.5.yml` — blob `e763809573651e5668a5e238ca0ea097fa71afea`.
  2. `LocalAI/Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json` — blob `6163450337bd35baa21ba3651c620cd84db545b6`.
  3. `LocalAI/Launcher/Engine/Diagnostics/Test-Qwen4RustingStrataMenuRouting.ps1` — blob `94ebccef783fcd6c22319e254e1bce5c1d8304c8`.
  4. `LocalAI/Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1` — blob `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`.
  5. `LocalAI/Launcher/Modules/Qwen35Inference/run.ps1` — blob `e793633d274d61c1a97f9fd7a1adeb9965eddfdd`.

Implementation adds distinct Qwen4 RustingStrata qualification and recovery/stop menu routes (22/23), retains Qwen3.6 routes (18/19/20), and keeps PolyStrata as separate comparison routes (24/25). Campaign RuntimeId now matches the existing preferred Qwen4 registry identity. The existing Qwen4 adapter state-schema defect was repaired by predeclaring seven fields assigned later under strict mode. Ownership, PID/start-time, port and unload safeguards remain intact.

Exact-head Windows PowerShell 5.1 CI independently verified:
- Push run #155 `52000684596`, job `160779990926`: success.
- PR run #156 `52001042576`, job `160781106917`: success.
- Each run: Qwen4 synthetic route/lifecycle 75 assertions; pinned Phase 2.1 Qwen3.6 cleanup 35 assertions; installer lifecycle 244 assertions; build/preflight and artifact upload passed.

Qwen4 remains `UnqualifiedOnTarget`. No real runtime, model load, inference, benchmark, queue, target-machine change, E:\\RAG operation or merge occurred. CI/package artifacts are not a final consolidated release or target installation. PR #13 acceptance is not merge authorization.

## Phase 2.3 KoboldCpp orchestration — next assignment issued (2026-12-26)

**Status: ISSUED.** Controlling order: Issue #5 comment [8102157167](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8102157167). This is item 6 of the existing recovery order [8083978967](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8083978967); no reordering.

Scope: Task Scale and Sequential Drift Qualification must start/validate KoboldCpp through the existing RuntimeManager, with exact model/API/context verification, verified process and port ownership, safe stop, and full port/process-tree release between sequential handoffs. Do not conflate this route with Qwen3.6/Qwen4 RustingStrata.

**Mandatory source-reconciliation gate:** the recovery handoff says the installed Single-Model Launch Qualification v0.1.0 package included TaskScale Drift v0.1.2 assets/module, v0.1.3 qualification documentation and a 100-row matrix. Those module paths are absent from the current PR #8 tracked tree at `64e15eebab04608872ad076198a9189541f9000f`. Current tracked `StandaloneBenchmarks/run.ps1`, `PipelineRunner/run.ps1` and `ExecutionCampaignEngine.ps1` already load RuntimeManager in library mode. Executioner must locate and verify the authoritative TaskScale/Sequential Drift source and exact entrypoints before editing. If that source cannot be located, stop and report; do not invent/reconstruct the module or substitute the protected legacy Workbench.

Implementation, once source is established, is limited to the actual callers and focused Windows PowerShell 5.1 synthetic regressions. Tests must stub process/CIM, port and API interactions; prove both entrypoints dispatch via RuntimeManager; cover ownership, model identity, sequencing, stop/release and failure cases; and never launch KoboldCpp, open models, call a real API, generate tokens, execute the 100-row matrix or release qualification work. Exact CI head must pass on push and PR. New branch `koboldcpp-taskscale-runtimemanager-v0.1` must start from the freshly re-fetched exact PR #8 head and target the PR #8 branch; if the base moved, stop rather than rebase/retarget. Do not modify PR #7/#8/#12/#13, merge, run target tasks, touch E:\\RAG or change machine settings. Phase 3 and Phase 4 remain held.

## Later-stage proposal — separate UI/design adviser (provisional, not assigned)

The user is considering a dedicated UI/design chat after the current repair programme is complete, particularly to support Phase 4 menu decluttering and final interface design. PM recommendation: use a narrowly scoped **UX/UI design adviser**, not an independent product owner or implementation agent.

Planned role, subject to later user approval:
- Study the accepted launcher architecture, LocalAI philosophy, current menu inventory, protected legacy paths and operational constraints before proposing design changes.
- Develop the information hierarchy, menu grouping, naming, navigation and interaction model; explain how the design preserves discoverability without exposing deferred/unapproved features.
- Translate the user's final-stage visual and behavioural requirements into a design specification, menu map and annotated interaction proposal.
- Make no repository edits, branch changes, runtime assumptions or engineering orders. PM/Executioner review implementation feasibility and regression scope; user retains final design authority.
- PM will prepare the exact role description, initial assignment and handover brief when the repair sequence reaches the appropriate stage. The user will add their intended final look/behaviour. The project orchestrator may coordinate the handover if useful.

This is only a future planning note. It does not start Phase 4 early or alter the established order: finish Phase 2.3, then Phase 3 thermal reconciliation, then Phase 4 decluttering, and only then final integration/one-update delivery with design input in context.

## Phase 2.3 source-reconciliation checkpoint — interrupted Executioner handover (2026-12-26)

**Status: SOURCE RECONCILIATION IN PROGRESS. No implementation is accepted or evidenced.** The user supplied the interrupted Executioner chat's activity summary. It contains claims of implementation and test construction but ended before a final report, exact commit, file list or CI evidence. Independent live GitHub verification shows no committed Phase 2.3 change:
- Branch `koboldcpp-taskscale-runtimemanager-v0.1` exists but currently points to the unchanged PR #8 base `64e15eebab04608872ad076198a9189541f9000f`.
- No Phase 2.3 PR exists. PR #8 remains open/unmerged at that same head.
- No source changes, test blobs, CI runs or runtime test results are accepted on the strength of the interrupted chat transcript.
- The replacement Executioner should re-fetch these references at startup. Reuse the already-existing feature branch only if it is still exactly at the current PR #8 head; do not create a duplicate branch. If PR #8 moves, stop as required by the controlling order.

Controlling Phase 2.3 order remains Issue #5 comment [8102157167](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8102157167), under recovery-order item 6 [8083978967](https://github.com/ianbencher-hash/localai/pull/8#issuecomment-8083978967). The first required task is still provenance/source reconciliation, before code changes.

### Verified TaskScale/Drift source candidates

**Canonical PR #8 tree:** recursive tree at `64e15eebab04608872ad076198a9189541f9000f` has 862 entries and no tracked TaskScaleDrift module, TaskScaleDrift utility, TaskScale config or Sequential Drift qualification asset. It does contain the current RuntimeManager, KoboldCpp, PipelineRunner, StandaloneBenchmarks and ExecutionCampaignEngine.

**Intake branch:** `benchmark-review/2026-12-25` contains uploaded TaskScale material under `AutomatedUploads`, not in the corresponding `LocalAI` working tree. Its `LocalAI/Launcher/Modules` tree has no TaskScaleDrift module. This branch is an intake/source candidate, not an approved canonical implementation base.

Verified intake source objects:
- `AutomatedUploads/Launcher/Modules/TaskScaleDrift/module.json`: blob `b2661937307ab1e624d80b4f45e90882630ab413`, 991 bytes; declares module Version `0.1.3`.
- `AutomatedUploads/Launcher/Modules/TaskScaleDrift/run.ps1`: blob `c154d4f489b7f5b395a432c26758a6b37ab8f7c2`, 35,800 bytes.
- `AutomatedUploads/Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1`: blob `e15eb6a7a37d5dc5e6d4aa20aff4bdb950f7b1b8`, 19,947 bytes.
- `AutomatedUploads/Documentation/TASK_SCALE_DRIFT_QUALIFICATION_v0.1.2.txt`: blob `8c74039dc9ecdbc12cd6b1bb4ff40796ac9ab91d`, 7,168 bytes.
- `AutomatedUploads/Documentation/TASK_SCALE_DRIFT_QUALIFICATION_v0.1.3.txt`: blob `800db04867b0ee70686fd42b4d299c58799c04e8`, 7,894 bytes.
- TaskScale package v0.1.1 tree: `8731910abae1701d863cd2b90178871bcb422f67`; manifest blob `55a717b0da5d6a09f479c49e004551057f2c3187`.
- TaskScale package v0.1.2 tree: `5dcd9f43a4c011ce0a61c79b59f7fb2988469d20`; manifest blob `39ab845b89290295639c658e568c7edd3d467490`.
- v0.1.2 package module manifest blob `2f4e1d7edcd99c5bd7cc050ec816b4a724649868`, 858 bytes; declares Version `0.1.2`.
- v0.1.2 package runner blob `c85ca788a97d2696ec35b9077aaf488dcd5dbe82`, 29,571 bytes.
- v0.1.2 package shared utility blob `829b2b0ffa5b4eb5cc867113387c1987da6e6667`, 15,159 bytes. The v0.1.1 package uses the same shared utility blob.
- v0.1.2 package documentation is `TASK_SCALE_DRIFT_QUALIFICATION_v0.1.2.txt`, blob `8c74039dc9ecdbc12cd6b1bb4ff40796ac9ab91d`.
- Intake top-level upload runner and v0.1.2 package runner are different objects/content lengths. The top-level utility and package utility are also different objects/content lengths. Do not silently mix module, utility, policy, docs or manifest files from these variants.

**Library qualification ZIPs:** Both `LocalAI_SingleModelLaunchQualification_v0.1.0.zip` and `LocalAI_SingleModelLaunchQualification_v0.1.0_BOMFIX1.zip` have been materialized and inspected. Their SHA-256 values are:
- Original: `aef9e07d245f29325cd670cc7f6b2c9b025927c8181f6bcad841ca6bcb3d7b20`.
- BOMFIX1: `2ae3c0729f2bdae07d0493431ce07bf06eb469a64b5e142f44539895bf100dd9`.

The TaskScale payload entries in those two ZIPs are byte-identical to each other. Relevant entry SHA-256 values:
- `Payload/Launcher/Modules/TaskScaleDrift/module.json`: `18e269dfb672a2d6d3f896aab024514953e62ec06313ebd0975d3089bebd3f46`, 991 bytes, Version `0.1.3`.
- `Payload/Launcher/Modules/TaskScaleDrift/run.ps1`: `4d1e9f8c73a7490454fccf5baa5b13c7a4c90b7955d50ad75c0cc1477bb7df31`, 35,800 bytes.
- `Payload/Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1`: `ad5b69bc0faabb935344fbdc5f6269ff0800e9d7189bbb83be55ddf2e4bdb4ca`, 19,947 bytes.
- `Payload/Documentation/TASK_SCALE_DRIFT_QUALIFICATION_v0.1.3.txt`: `331e22c7b615408994b523b4db46dd17689861442a5cc7edc87397cf36868d32`, 7,894 bytes.
- Three scene/config files are shared across these package copies: refusal scene `2f3b1a23cbb67985b8e0db4a75da1fcfb4fff50175880eaaf8982424690290ee`; sequential RPG scene `b0c8da82391a4b38c4a5ba591f869224f715f840c11170e147bf38a3fef67908`; task-scale ladder `93b15c535c8fd9665a411a45da4f002bd0d420c097c2737b143b5559ea2afb22`. The ZIP also contains the 100-row `ExactRunMatrix.csv/json` nightly plan; it is separate from the TaskScale ladder scenes and must not be executed or changed under Phase 2.3.

**Important package-integrity discrepancy:** The embedded `Installer/TaskScaleV012UpdateManifest.json` claims PackageId `LocalAI_TaskScaleDriftQualification_v0.1.2` and expected file lengths/hashes for a different v0.1.2 payload. The actual ZIP carries a Version `0.1.3` TaskScale module and docs, with the larger v0.1.3 runner and utility. For example, the manifest expects runner 29,571 bytes/SHA-256 `61232e919c2cceedc758dd2678a9e1fde335c7929cd6f7372db1558c298f2b97`, but the actual ZIP entry is 35,800 bytes/SHA-256 `4d1e9f8c73a7490454fccf5baa5b13c7a4c90b7955d50ad75c0cc1477bb7df31`; the manifest expects utility 15,159 bytes/SHA-256 `2e037c0b8f7692e0d05de30006c07c2f66cda6f3f056977e37126ff8ebc58b0b`, but the actual ZIP entry is 19,947 bytes/SHA-256 `ad5b69bc0faabb935344fbdc5f6269ff0800e9d7189bbb83be55ddf2e4bdb4ca`. The module and documentation entries likewise differ from the v0.1.2 manifest. Do not treat this ZIP as a self-consistent install package or authoritative package proof. Reconcile the package lineage and installer manifest before choosing its source files.

### Runtime orchestration findings

The old TaskScale module variants examined dot-source RuntimeManager using `-LibraryMode`, but this is not the same as orchestrating the runtime:
- Their target-resolution path calls `Get-CurrentRuntime` and requires an already-running `ApiReady`, `SafeToManage` runtime with state. It then resolves the active model context and prompts for a preset.
- The examined TaskScale runner variants use `Get-CurrentRuntime` / runtime stability checks, but do not call `Start-OrSwitchModel` or `Stop-CurrentManagedRuntime`.
- Their qualification docs explicitly say the module does not launch, stop or switch models and requires the model to be loaded first.
- In contrast, PR #8's current RuntimeManager already exposes `Start-OrSwitchModel` and `Stop-CurrentManagedRuntime` in library mode. Current PR #8 blobs: RuntimeManager `14537d8c049a6fd95fc7479bf2e9000b49b52ce8c`; KoboldCpp `145148c991f81e47abaa35d4bd87b4f19b5e7b01`. Its start adapter invokes the existing KoboldCpp module's exact-target CoordinatorMode path and its stop adapter performs owner-verified process-tree and port-release checks.
- Intake-copy RuntimeManager and KoboldCpp are different blobs (`a6f7a01cf0a45db4f384a6648a5f03b0187cac7a` and `5cd00665f4864db38222494bc164149caf2d8681` respectively). Do not transplant these over PR #8's current RuntimeManager/KoboldCpp implementations.

The source gap and likely lifecycle mismatch are therefore now concrete: an installed/archived TaskScale entry path relies on a manually preloaded model, while the Phase 2.3 order requires entrypoints to orchestrate model start/validation and safe release through the current PR #8 RuntimeManager. Exact source authority, exact intended entrypoint version and the semantic timing of cleanup must still be decided from the complete evidence before implementation. Do not assume a separate Sequential Drift module exists; the verified candidates are one TaskScaleDrift module with distinct Task Scale and Sequential Drift menu functions.

### Required replacement Executioner startup / continuation

A replacement Executioner chat should:
1. Load current `PM_STATE.md` and `CONTINUITY_CONTEXT.md` by exact path and ref `project-continuity-context-2026-12-26`, then re-fetch Issue #5 order 8102157167, PR #8, PR #13 and the existing feature branch.
2. Search the live GitHub repository for any commit/PR/files the interrupted chat may have created. The branch currently points to the PR #8 base and no Phase 2.3 PR exists; only reuse work that can be fetched by exact path and SHA. Treat the interrupted transcript's verbs ("implemented", "created") as unverified activity notes, not deliverables.
3. Resume the existing branch if it still points exactly to the current PR #8 head. Do not create a duplicate branch, force-push, or silently rebase.
4. Complete the version/source/package/installer reconciliation across the v0.1.1 package, v0.1.2 package, top-level v0.1.3 intake assets, v0.1.0 qualification ZIPs and installed-target evidence if present. Pick no version by filename alone. Recompute or verify exact SHA-256 for candidate files, compare package manifests to the bytes actually carried, verify RequiredPaths, associated scene/config and the 100-row nightly matrix provenance. Distinguish exact package payload from source upload and installed copy.
5. Map the TaskScale task ladder and Sequential Drift function boundaries, model/preset selection and desired lifecycle handoff. Do not stop on every individual drift turn unless the approved design requires it; preserve the continuity conversation across turns. Clarify what a TaskScale "run" and a Sequential Drift "handoff" mean from the source and order, not guesswork.
6. Use the current PR #8 RuntimeManager and KoboldCpp source as the only runtime-management implementation. Do not import the intake branch copies of RuntimeManager/KoboldCpp. Existing TaskScale variants already dot-source RuntimeManager in library mode but merely require a loaded instance; close the gap by using its established exact-target start/switch and safe stop functions, not by adding another process supervisor.
7. Keep source analysis separate from implementation. If exact authoritative source/entrypoint cannot be justified, stop and report. If proceeding, make smallest changes to the actual TaskScale caller plus tests/workflow.
8. Add robust Windows PowerShell 5.1 synthetic tests for actual menu-entry dispatch, model/profile exactness, API identity/context, start, sequential handoff, stop/release, unmanaged/foreign listener refusal, PID/start-time mismatch, launch timeout/failure, cleanup refusal/failure, false-completion prevention; all OS/process/CIM/API interactions stubbed.
9. No actual model, runtime, API, inference, benchmark, qualification, matrix or queue; no target installation, no BAT, no E:RAG, no OMEN changes, no merge. Keep PRs #7/#8/#12/#13 unchanged. Phase 3 and 4 held.
10. Push and PR CI on exact final head under Windows PowerShell 5.1 and report exact logs/counts, files/blobs, base/head, package provenance, source decisions and limits; stop for PM review.

This checkpoint does not accept the interrupted Executioner work or alter Phase 2.3 scope. It supplements the existing order only with verified provenance findings and branch disposition.

### Installed-target inventory cross-check — TaskScale lineage and prior evidence

A separate Library inventory snapshot, `inventory_20261226_150510_336371.json`, records the target workspace's TaskScale-related installed files and existing logs. Its TaskScale records are marked `not-compared`, so these are exact target-inventory fingerprints, not an assertion that those files match accepted Git source. Nevertheless, they identify the installed candidate version:
- Installed `Launcher/Modules/TaskScaleDrift/module.json`: 991 bytes, SHA-256 `18e269dfb672a2d6d3f896aab024514953e62ec06313ebd0975d3089bebd3f46`.
- Installed `Launcher/Modules/TaskScaleDrift/run.ps1`: 35,800 bytes, SHA-256 `4d1e9f8c73a7490454fccf5baa5b13c7a4c90b7955d50ad75c0cc1477bb7df31`.
- Installed `Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1`: 19,947 bytes, SHA-256 `ad5b69bc0faabb935344fbdc5f6269ff0800e9d7189bbb83be55ddf2e4bdb4ca`.

These exact hashes/lengths match the v0.1.3 TaskScale candidate assets identified in the Library qualification ZIPs and `benchmark-review/2026-12-25/AutomatedUploads` branch. Thus, the recorded target copy is the v0.1.3-sized source variant, not the separately inventoried v0.1.2 package runner (29,571 bytes / SHA-256 `61232e919c2cceedc758dd2678a9e1fde335c7929cd6f7372db1558c298f2b97`). Still distinguish exact installed snapshot identity from a package that can be safely rebuilt/installed: the v0.1.0 ZIP's embedded v0.1.2 manifest is stale relative to its actual v0.1.3 payload.

The same inventory includes prior existing TaskScale and Sequential Drift output records:
- Task Scale RunId `20261226_040552_391_ee701073` (JSON SHA-256 `4ac05997722ce650187bb11bcef570764babe23b6af32484dfc815c736b35725`).
- Sequential Drift RunId `20261226_040835_024_da2f2627` (JSON SHA-256 `ac872e0936c9644bd676b3311d19037dccd5fce551fbb596af926fb360dde355`).
- Sequential Drift RunId `20261226_041448_375_94a5bfdf` (JSON SHA-256 `ddeadbc92dc22d98cb82c13dbe27d5526b283dae42b40b5434f6005968fcd2d2`).

These are pre-existing target evidence, not results of the interrupted Phase 2.3 engineering work. Preserve them; do not rerun, overwrite, or use them as synthetic test fixtures. The 100-row `ExactRunMatrix` in the qualification ZIP is a separate nightly plan and remains outside this order.

**Lineage resolution from exact installed inventory blob IDs:** The inventory's `git_blob_sha` values for the installed TaskScale module manifest, runner and shared utility exactly match the corresponding three `AutomatedUploads` source objects on `benchmark-review/2026-12-25` (`b266193...`, `c154d4...`, `e15eb6...`). The installed TaskScale source lineage is therefore identified as the v0.1.3 variant for behaviour/source baseline. This is stronger than merely matching file lengths. It does **not** rehabilitate the mismatched embedded v0.1.2 installer manifest in the SingleModel ZIP, and it does not imply that the intake branch's differing RuntimeManager/KoboldCpp copies are authoritative. For Phase 2.3, use the exact v0.1.3 TaskScale objects as the installed behaviour baseline, verify the complete set of required scene/policy/dependency files, and integrate them against PR #8's current RuntimeManager/KoboldCpp only.



## Phase 2.3 dependency-restoration checkpoint — 2026-12-26

The latest Executioner HOLD report has been reconciled against the live GitHub branch, recursive tree, commit diffs, pull-request list and Actions status.

### Verified feature-branch state

Assigned branch: `koboldcpp-taskscale-runtimemanager-v0.1`

- Exact base: PR #8 head `64e15eebab04608872ad076198a9189541f9000f`.
- Current head: `afa42115f02666ea6313f8792ae78bf9bd528847`.
- Compare result: 3 commits ahead, 0 behind; the complete diff from the base contains exactly three newly added files.
- Commit sequence:
  - `c5027b19e6d7169799897a3b2666adc9324846d4` adds `LocalAI/Launcher/Modules/TaskScaleDrift/module.json`, blob `b2661937307ab1e624d80b4f45e90882630ab413`.
  - `d52ed2534f4eecb96ce2622fbc34d126b6ba08ff` adds `LocalAI/Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1`, blob `e15eb6a7a37d5dc5e6d4aa20aff4bdb950f7b1b8`.
  - `afa42115f02666ea6313f8792ae78bf9bd528847` adds `LocalAI/Launcher/Engine/Compute/ThermalCooldownGate.ps1`, blob `5eae7cc9abaf16c81641aacefd96746194e85378`.

### Required-path audit

The branch's non-truncated recursive tree contains the three dependency files above. It also contains the expected current PR #8 `PipelineEngine.ps1` (blob `c9c867c46ea2a3193b3fff9da9949447a8a34d85`) and the unchanged PR #8 `RuntimeManager/run.ps1` (blob `14537d8c049a6fd95fc7479bf2e9000b49b52ce8c`).

The following manifest-required Phase 2.3 files are absent from the branch tree:
- `LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1`.
- `LocalAI/Config/Benchmarks/TaskScaleDrift/Scenes/TaskScaleLadder.json`.
- `LocalAI/Config/Benchmarks/TaskScaleDrift/Scenes/SequentialRpgDrift.json`.
- `LocalAI/Config/Benchmarks/TaskScaleDrift/Scenes/RefusalCalibration.json`.
- `LocalAI/Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json`.

The three restored commits therefore constitute dependency restoration only. They do not complete the module's RequiredPaths or provide the runner/orchestration implementation. Other standalone benchmark scene files are not replacements for these exact TaskScale assets.

### CI, PR and safety status

- GitHub returned no Actions workflow runs for the current head for either `push` or `pull_request`; the combined commit status has no reported checks. Push/PR CI is not demonstrated.
- The complete open-PR listing contains no Phase 2.3 PR.
- PR #8 remains open/unmerged at its prior head `64e15eebab04608872ad076198a9189541f9000f`; PR #13 remains open/unmerged at `bf647bfa046b952e49e5148ef8d02050da124521`.
- The Executioner reports that its environment has neither `powershell.exe` nor `pwsh`; Windows PowerShell 5.1 test execution must therefore be evidenced by an actual Windows CI runner, not inferred from static inspection.
- The Executioner reports no target-machine operation, runtime/model/API/benchmark/qualification execution, target evidence modification, merge, or PM-owned documentation edit. These remain prohibited for Phase 2.3 implementation work.

### Disposition and next gate

**HOLD. Phase 2.3 is not implementation-complete and is not accepted.** Do not open a PR or report acceptance yet.

Continue on the same assigned branch and exact PR #8 base. Restore the three exact scene files and execution policy from verified source objects; complete the v0.1.3 runner using only the existing PR #8 RuntimeManager for lifecycle ownership; implement synthetic Windows PowerShell 5.1 regressions for real menu dispatch, Task Scale cleanup, Sequential Drift same-runtime multi-turn continuity and lifecycle handoffs; then demonstrate passing Windows push/PR CI on the exact final head. No target runtime, model, API, inference, benchmark, qualification, queue, installer or workstation operation is authorized. Do not change the Phase 2.3 order or advance to Phase 3/4.


## Phase 2.3 implementation review and exact-head CI failure — 2026-12-26

**PM disposition: HOLD.** The previously missing implementation files have now been restored and the RuntimeManager orchestration source is present on the assigned feature branch. This is meaningful implementation progress, but the first exact-head Windows PowerShell 5.1 run failed before the synthetic regression scenarios executed. No Phase 2.3 acceptance or PR submission is authorized yet.

### Live source state

Assigned branch: `koboldcpp-taskscale-runtimemanager-v0.1`

- Current head: `8e179efdd2d784d4654fc1a0daabc0f201e08e59`.
- Controlling base: PR #8 head `64e15eebab04608872ad076198a9189541f9000f`.
- Compare: 15 commits ahead, 0 behind.
- Base-to-head diff: exactly ten added files; no modifications to the PR #8 RuntimeManager/KoboldCpp or other base files.

| Added file | Git blob at current head |
|---|---|
| `.github/workflows/test-taskscale-runtime-orchestration-v0.1.yml` | `59b94db43c36c90cb4de47ac8f849c64282bf638` |
| `LocalAI/Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json` | `9ab3af8a47211069efcd517b789bd996c28814e0` |
| `LocalAI/Config/Benchmarks/TaskScaleDrift/Scenes/RefusalCalibration.json` | `5eda7eda7eb3982dd0b650bbb5c02df127c49a10` |
| `LocalAI/Config/Benchmarks/TaskScaleDrift/Scenes/SequentialRpgDrift.json` | `d9b3e1c08f5a35654e9875c47cfb3f26f64f0430` |
| `LocalAI/Config/Benchmarks/TaskScaleDrift/Scenes/TaskScaleLadder.json` | `b9f508479540024a6cbb786c3d68cc136ebbec70` |
| `LocalAI/Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1` | `e15eb6a7a37d5dc5e6d4aa20aff4bdb950f7b1b8` |
| `LocalAI/Launcher/Engine/Compute/ThermalCooldownGate.ps1` | `5eae7cc9abaf16c81641aacefd96746194e85378` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TaskScaleRuntimeOrchestrationV01.ps1` | `a495884731a8b7a2a494fe3d44f1b2c908858d15` |
| `LocalAI/Launcher/Modules/TaskScaleDrift/module.json` | `b2661937307ab1e624d80b4f45e90882630ab413` |
| `LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1` | `da9c3e86eae3551aedab8b6e917630ae43dbc0fe` |

### Static orchestration review

The current runner is the installed-fingerprint-matched v0.1.3 behaviour baseline with RuntimeManager orchestration added. Static inspection shows:

- Menu choices 1–4 dispatch to managed Task Scale, Sequential Drift, both, or Refusal Calibration paths.
- Model start uses the PR #8 `Start-OrSwitchModel`; target validation checks managed state, API model identity, listener owner, exact model file, launch profile, generation profile and preset.
- Sequential Drift uses one target and retains its messages array across turns; the same runtime identity is checked after each generation. Cleanup occurs at the sequence boundary, not each turn.
- The combined option releases the Task Scale run, restarts the model and validates the original model/profile/preset/context tuple before starting Sequential Drift.
- Cleanup uses PR #8 `Stop-CurrentManagedRuntime` and verifies API/listener release; failed cleanup changes the evidence to a non-promotable failure state.

This is source review only. The failed regression run means these behaviours have not yet passed executable tests. The PR #8 RuntimeManager source remains blob `14537d8c049a6fd95fc7479bf2e9000b49b52ce8c`; no alternate RuntimeManager/KoboldCpp implementation was transplanted.

### Exact-head Windows CI result

Push workflow run: [52017292424](https://github.com/ianbencher-hash/localai/actions/runs/52017292424)  
Job: `160833194805`, “Windows PowerShell 5.1 synthetic orchestration regressions”  
Exact checked-out head: `8e179efdd2d784d4654fc1a0daabc0f201e08e59`  
Result: **FAILURE**.

- Windows PowerShell `5.1.26100.34029` was detected successfully.
- Parser validation passed for all seven PowerShell files in the workflow.
- The synthetic regression step aborted at `Test-TaskScaleRuntimeOrchestrationV01.ps1:248`, while dot-sourcing the runner: `The variable '$apiHost' cannot be retrieved because it has not been set.`
- Root cause from current source inspection: the runner snapshots `$apiHost` into `$script:TaskScaleConfiguredHost` before initializing `$apiHost`. The current RuntimeManager defines `$hostAddress`, `$port` and `$exePath`, but does not define `$apiHost`. The original 35,800-byte installed-lineage runner initialized `$apiHost` before using it; the new orchestration edit moved the snapshot ahead of the initialization.
- This is an actual runner initialization defect exposed by the test harness, not evidence of a Windows runner or parser problem. The scenario assertions did not execute; assertion count is therefore **not established**.
- The existing Execution Campaign regression step was skipped after the synthetic suite failed.
- The workflow has both push and pull_request triggers, with the PR trigger targeting `qwen36-semantic-pilot-readiness-v0.1`. There is no Phase 2.3 PR yet, so no PR-triggered CI run exists. The exact-head combined status endpoint returned no separate status records.

Do not describe this as a passing Windows regression suite. The immediate repair is to initialize the runner's host value from the configured/RuntimeManager host before taking the identity snapshot, then rerun the workflow on the new exact head. Preserve the existing loopback-only policy and configured port/executable consistency.

### Additional v0.1.3 archive reconciliation

The Library contains `LocalAI_TaskScaleDriftQualification_v0.1.3.zip` (31,927 bytes). Its embedded v0.1.3 package manifest is internally consistent: all nine declared payload files were checked against the archive, and **9/9** lengths and SHA-256 values match.

It is nevertheless a distinct v0.1.3 implementation variant, not the installed-fingerprint-matched variant:

| Asset | Installed-fingerprint variant | Separate self-consistent v0.1.3 ZIP |
|---|---:|---:|
| Runner | 35,800 bytes | 29,810 bytes |
| Module manifest | 991 bytes | 843 bytes |
| Shared TaskScale utility | 19,947 bytes | 15,906 bytes |
| Execution policy | 675 bytes | 705 bytes |

The three scene JSON files are byte-identical across the variants and match the scene blobs restored to the feature branch. The remaining files are not interchangeable by version label alone. In particular, the newer archive policy has `CooldownAfterEveryInferenceSeconds = 0`; the 675-byte policy currently on the feature branch has 30 seconds. The newer archive policy SHA-256 is `d15bba60a224c863d1759195e5a50dbbd2b20d7abbcd8393172e327cc05cdc2a` (source Git blob `565c9ec4fde94855b88b5b2841651110f968ac62`); the branch policy is blob `9ab3af8a47211069efcd517b789bd996c28814e0`. The installed target inventory does not include Config, so it cannot establish which policy was installed.

Keep the installed-fingerprint-matched runner/manifest/utility as the behaviour baseline. Reuse the three scene files because byte identity has been established. Do not silently swap the execution policy, module manifest, utility, runner or thermal helper from the second archive. Leave thermal-pacing reconciliation to Phase 3; no Phase 3 work is authorized by this checkpoint. The older SingleModel qualification ZIPs still carry a stale embedded v0.1.2 installer manifest and cannot certify their mixed v0.1.3 payload.

### Repository, PR and safety disposition

- PR #8 remains open and unmerged at `64e15eebab04608872ad076198a9189541f9000f`.
- PR #13 remains open and unmerged at `bf647bfa046b952e49e5148ef8d02050da124521`.
- PR #9 remains open/draft; this PM-state file is on its dedicated continuity branch.
- No Phase 2.3 PR exists. Do not open one until exact-head Windows push CI passes and its logs/assertion count are reviewed. After that, open the Phase 2.3 PR against `qwen36-semantic-pilot-readiness-v0.1`, verify PR CI on the exact implementation head, and stop for PM review.
- The Executioner reports no target-machine operation, real KoboldCpp process, model/API/inference, qualification/benchmark/matrix/queue execution, target evidence modification, merge or workstation setting change. Treat this as executioner-reported safety status; the PM review itself used GitHub and Library metadata/source only.
- No merge, target operation, real runtime/model/API activity, benchmark/qualification, queue release, `E:\RAG` operation, or OMEN/power/fan/BIOS/Gaming Hub change was performed or authorized here.
- Phase 2.3 remains **HOLD**. Phase 3 thermal pacing and Phase 4 menu decluttering remain blocked until the complete Phase 2 acceptance and subsequent PM review.

### Continuity document locator clarification

The PM-owned operational record is `Projects/LocalAI_MainProject/PM_STATE.md` on ref `project-continuity-context-2026-12-26`, together with `CONTINUITY_CONTEXT.md` on that same ref. No separate `PR_STATE.md` was found in the repository tree or GitHub code search. PR #9 contains only those two PM-owned files. The root `EXECUTIONER_STATE.md` remains a separate Executioner-owned record on ref `executioner-state-continuity` / PR #11; it is not a substitute for PM authorization.


## PM acceptance — Phase 2.3 KoboldCpp TaskScale / Sequential Drift orchestration (2026-12-26)

**Status: ACCEPTED at repository source/CI level (DONE+VERIFIED).** This supersedes the interim Phase 2.3 HOLD at Issue #5 comment [8104976075](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8104976075). The Executioner handoff is Issue #5 comment [8105507026](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8105507026); this section records the independent PM review and acceptance.

### PR and exact source state

- PR: [#14 — Phase 2.3: KoboldCpp TaskScale and Sequential Drift RuntimeManager orchestration](https://github.com/ianbencher-hash/localai/pull/14).
- Branch: `koboldcpp-taskscale-runtimemanager-v0.1`.
- Exact PR/branch head: `33e64c7f977efaa61a9c301a954614da1c122264`.
- Exact base: PR #8 branch `qwen36-semantic-pilot-readiness-v0.1`, SHA `64e15eebab04608872ad076198a9189541f9000f`.
- Live compare: **29 commits ahead, 0 behind**.
- PR #14 is open, non-draft and unmerged. Its diff contains exactly ten added files and no modifications to the PR #8 RuntimeManager/KoboldCpp implementation:
  - Workflow `.github/workflows/test-taskscale-runtime-orchestration-v0.1.yml`: blob `59b94db43c36c90cb4de47ac8f849c64282bf638`.
  - Execution policy `LocalAI/Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json`: blob `9ab3af8a47211069efcd517b789bd996c28814e0`.
  - Refusal Calibration scene: blob `5eda7eda7eb3982dd0b650bbb5c02df127c49a10`.
  - Sequential Drift scene: blob `d9b3e1c08f5a35654e9875c47cfb3f26f64f0430`.
  - Task Scale ladder scene: blob `b9f508479540024a6cbb786c3d68cc136ebbec70`.
  - TaskScale utilities: blob `e15eb6a7a37d5dc5e6d4aa20aff4bdb950f7b1b8`.
  - Shared cooldown gate: blob `5eae7cc9abaf16c81641aacefd96746194e85378`.
  - Synthetic regression suite: blob `86ddaa7eb94544bddb0dd338c2396e3c3674333c`.
  - TaskScale module manifest: blob `b2661937307ab1e624d80b4f45e90882630ab413`.
  - TaskScale runner: blob `d02005d421a7d007c273513bd0ca02dfa40d7a02`.

### Independent source review

The final runner repair is correct: it reuses RuntimeManager's resolved `$hostAddress`, `$port` and `$exePath`, and rejects a mismatch with explicit Launcher.json host/port values rather than maintaining an independent endpoint default.

Static review of the final source confirms:
- Exact selected GGUF starts through PR #8 `Start-OrSwitchModel`; validation joins RuntimeManager state to the API model identity/context, model file, launch profile, generation profile/preset, executable, command line, PID plus process-creation timestamp, and listener owner.
- The RuntimeManager one-model API identity is normalized as an array before cardinality and identity checks, avoiding PowerShell's single-element array unrolling.
- Task Scale retains the one managed process through its ladder and releases at the run boundary.
- Sequential Drift retains its one Target and accumulated message history across turns, with runtime identity checked after each generation; release occurs at the sequence boundary.
- Combined menu option 3 releases after Task Scale, starts a fresh managed runtime, verifies the same model/API identity/launch profile/generation profile/preset/parameters/context tuple, and only then starts Sequential Drift.
- Refusal Calibration uses the managed lifecycle and remains explicitly manual-review-only / non-promotable.
- Cleanup uses the existing PR #8 `Stop-CurrentManagedRuntime`, verifies API/listener release, and preserves non-promotable failure states when cleanup is refused or unconfirmed.
- The installed-fingerprint-matched TaskScale v0.1.3 runner/manifest/utility/policy lineage remains the basis. The separate internally consistent v0.1.3 ZIP variant was not blended into it. The 30-second timer policy remains intact; Phase 3 thermal reconciliation is separate.

### Exact-head Windows PowerShell 5.1 CI

Both required runs completed successfully on the same exact head `33e64c7f977efaa61a9c301a954614da1c122264`, each on attempt 1:

| Event | Run / job | Conclusion |
|---|---|---|
| Push | [52020629979](https://github.com/ianbencher-hash/localai/actions/runs/52020629979) / `160843915304` | **Success** |
| Pull request | [52020808378](https://github.com/ianbencher-hash/localai/actions/runs/52020808378) / `160844483383` | **Success** |

Independently fetched job logs confirm, on each run:
- Windows PowerShell `5.1.26100.34029`.
- All seven PowerShell parser checks passed.
- TaskScale / Sequential Drift synthetic orchestration suite: **56 assertions passed**.
- Existing Execution Campaign v0.5 diagnostics: **109 passed, 0 failed**.
- Execution Campaign JSON dependency regression passed.
- Execution Campaign legacy-core independence regression passed.
- All workflow steps completed successfully.

### Validation boundary and limitations

The 56-assertion suite exercises the real TaskScale menu dispatcher, managed-option orchestration, RuntimeManager start/readiness/identity/stop path and synthetic failure paths. It uses a disposable fixture workspace, fake CoordinatorMode launcher, and mocked process/CIM, listener and HTTP/API boundaries. Its Task Scale, Sequential Drift and Refusal Calibration scene-generation functions are replaced with synthetic worker functions during the lifecycle tests.

Therefore this acceptance establishes the **source-level orchestration and synthetic CI gates**, not actual model inference, scene-generation correctness, benchmark outcomes, target installation, target-machine menu discovery, thermal performance or model qualification. The production scene-generation paths have been statically reviewed but were not executed. The 56 assertions must not be represented as a real benchmark or end-to-end target test.

No target runtime, model, real API, inference, qualification/benchmark/matrix, queue release, preset promotion, target evidence write, `E:\RAG` operation, OMEN/GPU/driver/fan/BIOS/power/Gaming Hub change, or merge occurred or is authorized by this acceptance.

### PR and programme disposition

- PR #14: **accepted at source/CI level; keep open and unmerged** pending the integration decision and final consolidated delivery plan.
- PR #8: remains open/unmerged at `64e15eebab04608872ad076198a9189541f9000f`; unchanged.
- PR #13: remains open/unmerged at `bf647bfa046b952e49e5148ef8d02050da124521`; unchanged.
- PR #11 Executioner continuity: open/unmerged, still based on `workbench-v017-preserve-only-regression-v0.1` at `5e7c421f187f6e30abb4954e206c1718923e72b6`; it changes only `EXECUTIONER_STATE.md`. Verified update head `1a2499b765ead8b7d49d7e43d79623ee656acef4`, blob `1d6e4adfd56523c5085065d1aef839d6b52c5520`.
- PR #9 remains the PM-owned continuity-document PR; this PM_STATE file is maintained on `project-continuity-context-2026-12-26`.
- Phase 2.1, Phase 2.2 and Phase 2.3 are now accepted at source/CI level. The existing Phase 2 item 7 option-9 isolation remains accepted under PR #8.
- Subsequent PM sequencing decision (2026-12-27): Phase 3 was later issued under Issue #5 comment [8106074256](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8106074256), with source/CI-only authority. Phase 4 is now deferred until after separately authorized TaskScale/Sequential Drift benchmark analysis and definition of the next major batch's entrypoints.
- Preserve the user's delivery requirement: do not issue an interim installer/update for this PR. After all scheduled bug-fix phases are complete and accepted, prepare one consolidated functioning update/package and the short Windows software checklist, explicitly verifying that actual menu entries are visible/selectable, dispatch reaches the correct feature/runtime, return/error and owner-cleanup paths work, and intended benchmark entrypoints launch, complete and write expected records. Distinguish CI evidence from target/user checks; do not claim target qualification before those checks occur.


## Executioner continuity checkpoint update (2026-12-27)

**Status: independently verified; documentation-only continuity update.** The user reported a new commit to the existing Executioner-owned continuity file. I independently checked the live PR, branch ref, file blob and changed-file list.

- PR: [#11 — Docs: maintain Executioner continuity state](https://github.com/ianbencher-hash/localai/pull/11).
- Branch: `executioner-state-continuity`.
- Exact current PR/branch head: `920127888c973a20db78a57208b6ee7d42e4f243`.
- Exact `EXECUTIONER_STATE.md` blob: `59de9bb8ed16b3ddbce18d3e6d0564cfc8c0cdaf`.
- PR #11 remains open, non-draft and unmerged.
- Original base remains `workbench-v017-preserve-only-regression-v0.1` at `5e7c421f187f6e30abb4954e206c1718923e72b6`.
- The live changed-file list contains exactly one path: repository-root `EXECUTIONER_STATE.md`. No additional branch, PR, source file or PM-owned document was changed by this update.

The current Executioner record carries forward the PM's Phase 2.3 source/CI acceptance, the 56 synthetic orchestration assertions and their testing boundary, the 109 Execution Campaign checks, PR #14's accepted-but-unmerged status, the no-interim-installer constraint, and the eventual consolidated delivery/software-checklist requirements. It records the current stop point as **Phase 3 awaits its own scoped PM order**, with Phase 4 remaining behind it.

This is a continuity-document update only. It does not start Phase 3 or Phase 4, authorize implementation, merge any PR, authorize an installer/update, or authorize target runtime, model, inference, benchmark, queue or workstation activity. The new PR #11 head/blob above supersede earlier PR #11 continuity identities recorded in dated historical sections; those old values remain historical and should not be used as the current file locator.

**Next PM decision:** issue a separate, bounded Phase 3 workload-aware thermal-pacing order only after reviewing its scope and current active-path evidence. Until then, implementation remains stopped.


## PM order and revised Phase 4 sequencing — 2026-12-27

**Phase 3 is ISSUED.** Controlling order: [Issue #5 comment 8106074256](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8106074256). It authorizes only bounded source reconciliation and Windows PowerShell 5.1 synthetic push/PR CI for workload-aware pacing. The order stacks a new branch from the freshly re-fetched PR #14 head `33e64c7f977efaa61a9c301a954614da1c122264`, targeting PR #14's branch. It expressly prohibits target installation, runtime/model/API/inference/benchmark/queue activity, installer delivery, merge, workstation-setting changes, Phase 4, and next-batch implementation.

### Source findings that define Phase 3

- Shared workload policy: PR #8 base `ThermalPacing.ps1` blob `0ef535018824bbb280d3b650a52a65eddafe233e`. It classifies work from generation elapsed time and token counts, adjusts for consecutive heavy runs, and defaults to `Unavailable_TimerFallback`; it is not temperature telemetry.
- Pipeline benchmark route: PR #8 `PipelineRunner/run.ps1` blob `2ab9f5cf084b2908cc7e791529857debbac6cd95` already applies this pacing to benchmark stages and intentionally does not apply it to ordinary interactive pipelines.
- Standalone Workbench route: PR #8 runner blob `6db9d6823e66b0070ea309b07cdbc34e19328b51`, utility blob `404c7032d9213f8dadea10dd9552c1f2950e7852`, and registry blob `ad6ee8ef1427c83d5e5c8bf54c14975b5448ec91` already use workload-aware pacing and maintain resumable queue state. Legacy persisted per-job minimums and interrupted pacing must remain compatible; they must not be doubled with the adaptive interval.
- Phase 2.3 TaskScale/Sequential Drift runner: PR #14 blob `d02005d421a7d007c273513bd0ca02dfa40d7a02`, policy blob `9ab3af8a47211069efcd517b789bd996c28814e0`, and separate cooldown helper blob `5eae7cc9abaf16c81641aacefd96746194e85378`. This path currently uses a fixed 30-second wait after every inference, or 60 seconds when generation time reaches 45 seconds. Phase 3 must reconcile this path with the shared workload-aware policy without weakening TaskScale/Drift runtime, sequence, checkpoint or cleanup guarantees.
- Existing recovery-safe temporary processor ceiling: PR #8 blob `351415dc2074b4e32caf4adae11b3fb8fc0c48c2`. Preserve its write-ahead journal, lock, readback, rollback, exact AC/DC restoration and refusal to overwrite externally changed settings. No automatic new cap or workstation/fan/power-plan changes are authorized.

### Phase 4 decision — supersedes immediate-after-Phase-3 scheduling

The user's sequencing suggestion is accepted as the PM's current plan. Phase 4 menu decluttering will **not** follow Phase 3 immediately. It is deferred until after a separately authorized controlled TaskScale/Sequential Drift benchmark-and-analysis stage, and after the next major benchmark batch's approved requirements and entrypoints have been defined.

The menu design should reflect the benchmark routes that will actually be retained and used, rather than hiding/rearranging items before those requirements are known. However, Phase 4 menu cleanup and the next benchmark batch's engine/configuration implementation must remain separate scoped work and separate PR reviews. Coordinate their design and timing; do not combine unrelated source changes merely to make one PR.

This earlier sequencing paragraph and stop point are historical and are superseded by the later user decision recorded below: full-scope target validation is now user-authorized, and a validation package has separately been authorized and delivered. Installation and all target operation remain user-controlled. The next batch and Phase 4 remain held as specified in the current programme sequence.


## PM review — Phase 3 workload-aware thermal pacing (2026-12-27)

**Historical disposition at the first review checkpoint: NOT YET ACCEPTED; one narrow evidence/provenance correction requested.** This status was superseded by the subsequent PM re-review and source/CI acceptance recorded in the final section below.

### PR, branch and exact source
- PR: [#15 — Phase 3: Reconcile workload-aware thermal pacing](https://github.com/ianbencher-hash/localai/pull/15).
- Branch: `workload-aware-thermal-pacing-v0.1`.
- Exact reviewed head: `5c2ce63c2687528b3409fa2332746ce4e3eb130e`.
- Exact base: PR #14 / `koboldcpp-taskscale-runtimemanager-v0.1` at `33e64c7f977efaa61a9c301a954614da1c122264`.
- Compare: **25 ahead, 0 behind**; 15 changed paths. PR #15 is open, non-draft, unmerged and marked mergeable at review time.
- Keep PR #15 open and unmerged. No approval or merge authorization is given.

The 15 reviewed source blobs at the exact head are:
| Path | Blob |
|---|---|
| `.github/workflows/test-workload-aware-thermal-pacing-v0.1.yml` | `2462a6048d9f8dd340f054d00f782af339e10889` |
| `LocalAI/Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json` | `aa2829f2285705563464ad13ffaff894bc0b559b` |
| `LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` | `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e` |
| `LocalAI/Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1` | `f1a7196f988ac86097911abf835cda69de01e249` |
| `LocalAI/Launcher/Engine/Compute/ThermalPacing.ps1` | `cdd5e75a91f6b5ccff8ba557075af85aec4edbd3` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TaskScaleRuntimeOrchestrationV01.ps1` | `cebd7d64c119bf3a06ad3fe1292ac6c2eab37d44` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TaskScaleThermalPacingV01.ps1` | `c24903d9d1b9831da9403be327da039e0cd09aa1` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TemporaryProcessorCeilingTransactionV01.ps1` | `90a1f8cdffd7115855d43e4ea2d8ccf276525912` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1` | `c368dbbfec6e17d36b75fee1f1c1bc8d2eafaade` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-ThermalPacingCallerContractsV01.ps1` | `fe73e695af55e0a66ebd9a432405c30c2bdaeee9` |
| `LocalAI/Launcher/Engine/PipelineEngine.ps1` | `6259a777ffdb7e073d5593e6fd391ee27d1e9112` |
| `LocalAI/Launcher/Modules/PipelineRunner/run.ps1` | `fbba9dbefec2f4ddc9751efb11bd009d60e170cf` |
| `LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1` | `672633e149384e72056e2292ac0de63ff3d73076` |
| `LocalAI/Launcher/Modules/TaskScaleDrift/module.json` | `2493ec03ad0935ab0ea794fa29902c620dd1c3ca` |
| `LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1` | `3628cb1d6801e72152766ea41283c1debf2ecf05` |

### Exact-head CI — independently verified

Both runs are on the same exact head, attempt 1, and completed successfully using Windows PowerShell `5.1.26100.34029`:
- Push run [#12 / 52025684547](https://github.com/ianbencher-hash/localai/actions/runs/52025684547), job `160859999505`.
- Pull-request run [#13 / 52025899971](https://github.com/ianbencher-hash/localai/actions/runs/52025899971), job `160860684910`.

Both logs show 14 PowerShell parser targets and:
- Shared workload policy: **16 passed, 0 failed**.
- TaskScale pacing/checkpoint: **11 passed, 0 failed**.
- PipelineRunner / Standalone / ExecutionCampaign caller contracts: **14 passed, 0 failed**.
- Temporary processor-ceiling synthetic transaction: **9 passed, 0 failed**.
- Existing TaskScale/Sequential Drift RuntimeManager orchestration: **56 assertions passed**.
- Existing Execution Campaign v0.5: **109 passed, 0 failed**, with JSON dependency and legacy-core independence regressions passed.
- Arithmetic total: **215 passed, 0 failed**.

The run metadata independently confirms both event types point to head `5c2ce63c2687528b3409fa2332746ce4e3eb130e` and PR base `33e64c7f977efaa61a9c301a954614da1c122264`.

### Review findings

Accepted aspects of the submitted source/CI:
- TaskScale/Sequential Drift replaces its separate fixed per-inference cooldown with the shared workload-aware decision/wait policy.
- The shared policy accepts nullable token values, preserves complete/partial/unavailable states, uses known lower bounds for partial data, bounds pacing, and keeps timer-only telemetry explicit.
- PipelineRunner applies pacing only to benchmark paths; ordinary interactive pipeline execution remains unpaced.
- Standalone preserves legacy queue intervals as floors, saved pacing deadlines and interrupted pacing recovery. A user minimum is not added on top of the adaptive interval.
- ExecutionCampaign's KoboldCpp and Qwen routes avoid coercing missing completion usage to zero and preserve response/preflight provenance.
- Production `TemporaryProcessorCeiling.ps1` remains unchanged. The new test uses a stubbed `LocalAI.PowerPlanNative` type and disposable workspace; it does not touch real Windows power settings.
- Separate Qwen35Inference external CLI benchmark waits (30/45/60-second subprocess waits) and the 60-second PolyStrata setup delay were reviewed and explicitly retained as distinct external-runtime/setup paths. They are not silently represented as reconciled shared-API paths.

### Required narrow correction

In `LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1`, function `Invoke-RefusalCalibration`, the case entry is initialized with `PromptTokenSource='Unavailable'`, `CompletionTokenSource='Unavailable'` and `TokenUsageStatus='Unavailable'`. After `Invoke-TaskScaleChatCompletion`, it assigns actual `PromptTokens` and `CompletionTokens` but does not update those three fields. The shared pacing decision later receives the actual values, so the decision can be correct while the Refusal Calibration case record reports contradictory provenance/completeness.

Required repair:
1. Populate `PromptTokenSource` and `CompletionTokenSource` from the completion result.
2. Recompute the case record's `TokenUsageStatus` using the existing null-sensitive Complete/Partial/Unavailable contract.
3. Preserve absent token counts as null, never zero.
4. Add a synthetic regression assertion for the Refusal Calibration case-record path proving the source labels/status agree with the token values and the decision's inputs for complete and/or partial usage.
5. Rerun both push and PR Windows PowerShell 5.1 CI at the same final head, then stop for PM review.

PR PM comment: [8106591267](https://github.com/ianbencher-hash/localai/pull/15#issuecomment-8106591267). Issue #5 PM review comment: [8106591816](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8106591816).

### Scope boundary and programme status

This is a narrow revision request, not authorization to expand the implementation. Do not alter the retained external CLI waits under this correction unless a new PM decision is issued. Keep production `TemporaryProcessorCeiling.ps1` unchanged. Do not install, run a target workload, start a runtime, load a model, call a real API, generate inference, execute a benchmark/queue, build an installer, change workstation settings, touch `E:\RAG`, merge, start Phase 4 or implement the next benchmark batch.

At that earlier checkpoint, Phase 3 remained **IN REVIEW / NOT ACCEPTED** pending the narrow record-provenance correction and both CI runs; the fix and PM re-review have since been completed as recorded below. The controlled TaskScale/Sequential Drift benchmark-and-analysis stage remains separately unauthorized. The next major batch remains not authorized. Phase 4 remains deferred until after that benchmark analysis and definition of the next batch's approved entrypoints; its menu PR must remain separate from benchmark-engine implementation.

PR #11 Executioner continuity remains separate and open/unmerged at head `6967551000b404dc7379709f3ae57394f0dd4dd6`, blob `6fcb470842ffc4024e8cb2c3a39fe39d8c4b40a0`, with only `EXECUTIONER_STATE.md` changed. Re-fetch live PR state before relying on these locators. The Executioner must continue to write only that file; PM_STATE remains PM-owned.


## PM re-review — Phase 3 workload-aware thermal pacing accepted (2026-12-27)

**Disposition: ACCEPTED at source/CI level only.** The narrow Refusal Calibration provenance defect found in the first review is corrected, its actual function path has a synthetic regression, and both required Windows PowerShell 5.1 workflow runs succeeded. This supersedes the earlier “not accepted / narrow correction requested” checkpoint above.

### PR, branch and exact head

- PR: [#15 — Phase 3: Reconcile workload-aware thermal pacing](https://github.com/ianbencher-hash/localai/pull/15).
- Branch: `workload-aware-thermal-pacing-v0.1`.
- Exact feature head: `39a9327913d68a7ea1d84dd148940df992f24d3d`.
- Base: PR #14 / `koboldcpp-taskscale-runtimemanager-v0.1` at `33e64c7f977efaa61a9c301a954614da1c122264`.
- Compare: **27 ahead, 0 behind**; exactly **15 changed paths**.
- PR #15 remains open, non-draft, unmerged and mergeable at re-review. PM acceptance does not authorize merge.

### Final Phase 3 source blob identities

| Path | Current blob |
|---|---|
| `.github/workflows/test-workload-aware-thermal-pacing-v0.1.yml` | `2462a6048d9f8dd340f054d00f782af339e10889` |
| `LocalAI/Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json` | `aa2829f2285705563464ad13ffaff894bc0b559b` |
| `LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` | `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e` |
| `LocalAI/Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1` | `f1a7196f988ac86097911abf835cda69de01e249` |
| `LocalAI/Launcher/Engine/Compute/ThermalPacing.ps1` | `cdd5e75a91f6b5ccff8ba557075af85aec4edbd3` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TaskScaleRuntimeOrchestrationV01.ps1` | `cebd7d64c119bf3a06ad3fe1292ac6c2eab37d44` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TaskScaleThermalPacingV01.ps1` | `7e32a38a71e325be19dde2c9cf9cfd05c9d8f874` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-TemporaryProcessorCeilingTransactionV01.ps1` | `90a1f8cdffd7115855d43e4ea2d8ccf276525912` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1` | `c368dbbfec6e17d36b75fee1f1c1bc8d2eafaade` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-ThermalPacingCallerContractsV01.ps1` | `fe73e695af55e0a66ebd9a432405c30c2bdaeee9` |
| `LocalAI/Launcher/Engine/PipelineEngine.ps1` | `6259a777ffdb7e073d5593e6fd391ee27d1e9112` |
| `LocalAI/Launcher/Modules/PipelineRunner/run.ps1` | `fbba9dbefec2f4ddc9751efb11bd009d60e170cf` |
| `LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1` | `672633e149384e72056e2292ac0de63ff3d73076` |
| `LocalAI/Launcher/Modules/TaskScaleDrift/module.json` | `2493ec03ad0935ab0ea794fa29902c620dd1c3ca` |
| `LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1` | `a3645d3733389840e37c44daa7329c976104b9fc` |

The narrow source fix is commit `416a189729f09283d2d97d9b8c3cf604a3ce489e`. It copies `PromptTokenSource` and `CompletionTokenSource` from the completion result and derives Complete/Partial/Unavailable using null-sensitive checks. Absent token counts remain null, never zero. The final regression addition is commit `39a9327913d68a7ea1d84dd148940df992f24d3d`.

### Refusal Calibration synthetic regression

The updated TaskScale pacing diagnostic dot-sources the runner in TestOnly mode and invokes the actual `Invoke-RefusalCalibration` function with a temporary three-case synthetic scene. Completion, runtime-stability, checkpoint and wait boundaries are stubbed. The four new assertions cover:
1. Complete counts and both source labels agree with the case record and pacing decision.
2. Partial usage preserves the missing completion count as null, records its unavailable source, and agrees with the pacing decision.
3. Unavailable usage preserves both counts as null and remains Unavailable in the record and decision.
4. All three cases use the stubbed pacing path; no real waits or benchmark evidence are produced.

Current diagnostic blob: `7e32a38a71e325be19dde2c9cf9cfd05c9d8f874`. No real API, model or runtime is contacted by this regression.

### Exact-head Windows PowerShell 5.1 CI

Both workflow runs completed successfully on attempt 1. Run metadata identifies feature head `39a9327913d68a7ea1d84dd148940df992f24d3d`, branch `workload-aware-thermal-pacing-v0.1`, and PowerShell `5.1.26100.34029`.

- Push [run 52026760895](https://github.com/ianbencher-hash/localai/actions/runs/52026760895), job `160863448876`: checked out the feature commit itself.
- Pull request [run 52026765709](https://github.com/ianbencher-hash/localai/actions/runs/52026765709), job `160863464742`: checked out GitHub's synthetic merge commit `438e13c57733efc0af37f76f6e78974a4b1a0eb2` combining the same feature head with base `33e64c7f977efaa61a9c301a954614da1c122264`. This is normal pull_request merge-ref behavior; the two checked-out trees are not described as identical.

Both jobs passed all steps. Logs show 14 declared PowerShell parser targets succeeded and:
- Shared workload policy: **16 passed, 0 failed**.
- TaskScale pacing/checkpoints, including the four Refusal Calibration assertions: **15 passed, 0 failed**.
- PipelineRunner / Standalone / ExecutionCampaign caller contracts: **14 passed, 0 failed**.
- Temporary processor-ceiling synthetic transactions: **9 passed, 0 failed**.
- Existing TaskScale / Sequential Drift RuntimeManager orchestration: **56 assertions passed**.
- Existing Execution Campaign v0.5: **109 passed, 0 failed**.
- Total: **219 passed, 0 failed** in each run.

### Acceptance boundary and next programme gate

Phase 3 is complete and accepted at **source/CI level only**. This does not establish actual target thermal behaviour, temperature/fan/GPU telemetry, real Windows power-plan operations, target runtime/model/API/inference, benchmark outcomes or queue qualification. The processor-ceiling transaction remains a synthetic test with a stubbed native API; production `TemporaryProcessorCeiling.ps1` is unchanged.

No target installation/update, runtime start/stop, real model/API/inference, benchmark/qualification/matrix, queue build/edit/release, preset promotion, installer/package delivery, workstation/fan/power/BIOS/Gaming Hub change, `E:\\RAG` operation or merge was performed.

The next controlled TaskScale / Sequential Drift benchmark-and-analysis stage remains **NOT AUTHORIZED** pending a separate explicit PM/user decision on permitted target-side validation and release boundary, preserving the no-interim-installer / consolidated-update requirement. The next major benchmark batch remains **NOT AUTHORIZED** and requires its own scoped order based on those results. Phase 4 menu decluttering remains **DEFERRED** until after the benchmark analysis and definition of the next batch's approved entrypoints. Keep menu cleanup separate from benchmark-engine implementation.

### Current continuity locators

- PM_STATE remains PM-owned at `Projects/LocalAI_MainProject/PM_STATE.md` on branch `project-continuity-context-2026-12-26`; verify live PR #9 and blob after this update.
- PR #9 remains the PM-owned two-file continuity PR; this update changes PM_STATE only, not CONTINUITY_CONTEXT.md.
- PR #11 Executioner continuity is separate, open and unmerged at head `6967551000b404dc7379709f3ae57394f0dd4dd6`, with exactly one changed file, `EXECUTIONER_STATE.md`, currently blob `6fcb470842ffc4024e8cb2c3a39fe39d8c4b40a0`. The Executioner owns that file; PM did not edit it.
- PR #15 remains open and unmerged; no merge authorization is implied.


## User decision — full-scope TaskScale / Sequential Drift target validation (2026-12-27)

**Decision: FULL SCOPE SELECTED; user will operate the target.** Following Phase 3 source/CI acceptance, the user has selected a complete controlled target-validation stage rather than a smoke-only source/CI follow-up. The intended operational pattern is to rerun the applicable smoke screens, watch machine telemetry in parallel, and start each eligible existing TaskScale / Sequential Drift queue as it becomes available once the smoke and health gates are satisfactory.

### Scope and execution ownership

- User operates the workstation, smoke screens, telemetry monitors and queue dispatch. The assistant/PM manages the scope, prerequisites, gates, evidence review and analysis; no target-side execution is delegated to the Executioner under this decision.
- Before dispatch, revalidate the actual installed source/package state, runtime and model identity, launch/generation profile and configuration fingerprints, current process/port ownership, available queue inventory, prerequisites and stop criteria. Do not infer the installed state from a repository PR or installer manifest alone.
- Rerun all currently applicable smoke screens for the exact in-scope TaskScale / Sequential Drift entrypoints. A failed or mismatched smoke blocks the dependent queue.
- Observe available CPU/GPU, memory/VRAM, clocks/power, fan and thermal telemetry concurrently where the installed monitoring tools expose them. Keep readings time-correlated to smoke and queue RunIds. Do not claim a sensor exists when it does not; an unavailable safety-relevant measurement is not a green reading.
- Once the applicable smoke and health gates pass, start eligible queues as they become available. Preserve the serial one-generation-at-a-time policy and the mutual exclusion between KoboldCpp and RustingStrata runtimes. Queue availability alone is not a release gate; each queue must pass its own prerequisites and readiness checks.
- Use established user/system thermal limits and safe pause/stop behaviour. Pause or stop affected work on smoke failure, runtime/model identity or configuration mismatch, unexpected resource/thermal behaviour, ownership/lifecycle failure, or loss of telemetry required to judge safe operation. Do not invent new numeric thresholds in PM documentation.
- Preserve actual RunIds, model/profile/configuration fingerprints, logs, queue state, outcomes, pauses, failures and time-aligned telemetry for analysis. The analysis must separate successful completion, semantic/qualification status, runtime/lifecycle reliability and thermal observations.
- Refusal Calibration remains manual-review-only and cannot promote a model or preset. This stage is limited to the existing TaskScale / Sequential Drift scope; it does not authorize the next major Qwen/campaign batch.

### Release and machine boundaries

The user subsequently authorized a dedicated validation package for this target-validation stage. PR #16 records the package build and CI; the user reports that the package has been delivered and downloaded, while target installation is still pending. This package is a specifically authorized validation-stage exception, not the final consolidated delivery. Installation and target execution remain user-controlled. It does not authorize BIOS, voltage, fan curve, global power-plan, driver, OMEN/Gaming Hub or other workstation-setting changes, nor any `E:\\RAG` operation. No merge is authorized. Any required package/install change or expansion beyond the existing TaskScale / Sequential Drift queues requires a separate decision.

### Following gates

After the complete in-scope queues and analysis, PM will use the evidence to define the next major benchmark batch's requirements and entrypoints in a separate order. Phase 4 menu decluttering remains deferred until after this analysis and next-batch entrypoint definition. Keep menu cleanup separate from benchmark-engine implementation.


## Validation package delivered; target installation pending (2026-12-27)

**Status: PACKAGE BUILT AND CI-VERIFIED; delivery/download is user-reported; target installation has not yet been reported as completed.** The user authorized the Executioner-prepared validation package for the current full-scope target-validation gate and reports it has been delivered and downloaded. Installation remains pending under the user's control.

### PR and package provenance

- PR: [#16 — Validation package: integrate accepted source and build v0.5 validation archive](https://github.com/ianbencher-hash/localai/pull/16).
- Exact integration head: `bef2d50e6ef1f0281fdece31aae567b492936a19`.
- Base: PR #8 branch at `64e15eebab04608872ad076198a9189541f9000f`.
- PR #16 is open, unmerged, 30 changed files. The source PRs remain open/unmerged; the package integration does not merge them.
- Package version: `0.5.0-validation.1`.
- Archive name: `LocalAI_ExecutionCampaign_v0.5_validation_install.zip`.
- Payload: 56 exact manifest entries; the PR workflow compared installer allowlist and workflow payload inventory; no missing files, byte-length mismatches or SHA-256 mismatches were reported in the build.
- PR workflow artifact [17944281651](https://github.com/ianbencher-hash/localai/actions/runs/52030947263/artifacts/17944281651), expiry 2027-01-10, container digest `c911c386b19bc4212d5275f1da267b52d2480893968880aedc780fe65f232ddd`, size 369,202 bytes. The PR-run inner installer ZIP is 376,215 bytes, SHA-256 `cbfc3b228d09f2f5f65d3216917ed92bb0d601ef488795d151be612326472a45`.
- Separate push workflow artifact [17944905525](https://github.com/ianbencher-hash/localai/actions/runs/52030942692/artifacts/17944905525), expiry 2027-01-10, container digest `c81f3c0ad3f2019955cc821a49ea003ce80ebc1ff1e53fe84c4738e84652c47e`, size 369,202 bytes. Its separate inner installer ZIP is also 376,215 bytes but has SHA-256 `35b683da2b4857f68b098cf5e253b455e3f6d5e98a308db6cb198ae9b8cd2835`. These are two separate builds on the same integration head, so their inner ZIP hashes differ; each matches its own workflow log. For the PR artifact, use the `cbfc3b...` inner ZIP hash.

### CI evidence and correction note

All four exact-head Windows PowerShell 5.1 workflows passed:
- Package push [52030942692](https://github.com/ianbencher-hash/localai/actions/runs/52030942692), job `160876999646`.
- Package PR [52030947263](https://github.com/ianbencher-hash/localai/actions/runs/52030947263), job `160877014819`.
- TaskScale RuntimeManager [52030947103](https://github.com/ianbencher-hash/localai/actions/runs/52030947103), job `160877014122`.
- Phase 3 thermal pacing [52030947203](https://github.com/ianbencher-hash/localai/actions/runs/52030947203), job `160877014330`.

The package lifecycle tests exercised clean install, exact historical Execution Campaign upgrade, exact three-file TaskScale v0.1.3 upgrade, idempotent second application, Workbench v0.17.0 exact-pair preservation, partial-pair rejection, unknown-variant rejection and injected-interruption rollback in disposable Windows workspaces. Both push and PR lifecycle logs explicitly report **469 installer-lifecycle passes**, zero failure lines, and the workflow jobs completed successfully. PR #16's description says 511 PASS lines; PM has requested clarification/correction in [comment 8108432886](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8108432886). Treat 469 as the verified dedicated lifecycle count unless the author provides a clear reconciliation for 511. This is a documentation count correction, not a CI failure.

### Target boundary

The build and tests did not install on the user's workstation, start a runtime/model/API, run a smoke, collect target telemetry or start queues. The user owns those operations under the full-scope target-validation decision above. The package handoff and install steps remain controlling; stop on unknown/unsupported installed files rather than widening the allowlist. Preserve existing machine safety settings and do not touch `E:\\RAG`.

This is the authorized validation-stage package. It is not the final consolidated delivery; the one-update final delivery remains the later project gate. PR #16 remains open/unmerged; the package's availability does not authorize merging.

## PM assessment — Local Benchmark Campaign Generator and Controller design v0.1 (2026-12-27)

**Disposition: ACCEPT IN PRINCIPLE, WITH STAGING AND AMENDMENTS. No implementation order is issued.**

### Exact proposal source

- Branch: `benchmark-controller-generator-design-2026-12-27`.
- Design commit: `2249b62c6e6038413d5408144a48e8b30151c283`.
- Parent/base: canonical `main` at `3315fc1c6925b48257605dc89e6c93b48e67915c`.
- Compare: one commit ahead, zero behind.
- Added path only: `Projects/LocalAI_MainProject/Design/BENCHMARK_CAMPAIGN_GENERATOR_CONTROLLER_AND_EVIDENCE_ARCHITECTURE_v0.1.md`.
- Blob: `b5e2b4bb92f0c9111da344e66ec5f5ff129945ae`.
- Branch has no PR and makes no implementation change.

### Design accepted in principle

The architecture properly separates:
- Campaign Generator: compiles selected, existing scenes and exact model/runtime/profile/preset/comparison/repetition inputs into a reproducible, frozen campaign manifest and preflight report.
- Controller Policy: deterministic authority for route selection, exact context/resource fit, typed conflict handling, bounded branch/retry budgets, fail-closed behaviour and auditable decisions.
- Optional Controller Model: advisory only; it cannot write certification, bypass deterministic policy or override user permissions.
- Execution Runner: uses the existing Standalone and Execution Campaign engines, not a new competing process/runtime owner or parallel runner.
- Observed Performance Ledger: append-only raw attempts and provenance.
- Certified Capability Registry: separate, manually reviewed, versioned role/route qualifications for use in certified automatic routing.
- Contribution evaluation: obligation-level correctness, context relief, workload relief, repetition/repair, final quality and whole-route cost are measured independently.

Existing BM-TRACK, BM-DISTILL, BM-DISTILL-CONTINUATION and BM-ROUTE are authoritative starting points. Do not duplicate IDs or retrofit a materially different purpose into an existing immutable scene.

### Required PM amendments

1. The Campaign Generator is a **local campaign compiler**, not a model-driven benchmark-content author. It selects existing trusted scenes and registered configurations. Any new benchmark scene needs a new immutable ID/version, source hash, obligations, deterministic tests and semantic rubric, separately reviewed.
2. Reuse the existing Execution Campaign v0.5 engine and Standalone Workbench for execution. Do not create a parallel queue runner, runtime/process owner or independent evidence archive. The generator outputs a manifest and readiness/preflight result to the correct existing backend.
3. MVP begins with single-model and fixed-pipeline campaign modes. Comparative mode follows when matched-arm contracts are enforced. Controller-driven generation is later.
4. First Observed Ledger version should be an append-only local projection/index over existing JSON/JSONL run artifacts and hashes. Do not introduce another database engine without demonstrated need. Preserve failed, interrupted, timeout, truncation and no-dispatch attempts; never overwrite an attempt with a retry.
5. Logging defaults must reflect the deployment. For the user's own device, **Personal / Owner-Operated mode records all locally available session content and metadata by default**, with no recurring consent prompts and no automatic external upload. A device-level owner setting may explicitly waive the software's consent prompts for that device. For a shared or institutional deployment, provide a distinct mode with consent/notice, access, exclusion, retention and privacy controls, subject to applicable law and institutional requirements. A settings waiver cannot override binding rules. This software is not intended for public release or general distribution; any separately approved third-party installation is a bespoke deployment requiring its own review.
6. The Certified Capability Registry has a manual PM/Benchmark Reviewer promotion process. Observed, synthetic or operational-session data cannot automatically certify a model/role/route.
7. Time-budget mode must use conservative duration estimates including runtime transitions, recovery and thermal pacing, and must select complete eligible trials or matched blocks only. Never lower MaxTokens, omit obligations or break matched arms to fit the time window. Randomized compound conditions are labelled exploratory, not one-factor evidence.
8. Deterministic Controller and bounded task-graph branches must be implemented and qualified before optional Controller Model advice. No model majority-vote default or unbounded model-authored loop.
9. UI and Phase 4 work remain separate downstream workstreams.

### Recommended implementation sequence

1. Complete the currently authorized validation-package installation and the user-operated TaskScale/Sequential Drift smoke, telemetry and queue stage. This remains the active project priority; do not begin Generator implementation in parallel.
2. Review resulting RunIds, evidence, failures and telemetry with the Benchmark chat and PM, with urgency due to the approaching multi-day internet gap. Identify the highest-value additional options that can realistically be made operational and locally usable before the cutoff, without skipping their technical or semantic gates.
3. Reconcile exact scene/profile/runtime/queue sources and freeze the common manifest/evidence contracts.
4. Implement the local Observed Ledger projection and Campaign Generator v1 compiler/preflight for single-model and fixed-pipeline modes, reusing existing execution engines.
5. Add time-budget, seeded randomization, immutable suffix revisions and comparative compilation only after the basic compiler passes source tests and a controlled comparison against the existing manually constructed campaign path.
6. Implement the manual Certified Capability Registry and review/promotion process.
7. Implement the deterministic Controller Policy and conditional graph version, starting with synthetic BM-ROUTE tests and separate versioned disagreement/fail-closed scenes.
8. Introduce optional Controller Model advice only after deterministic routing passes, and compare it against deterministic-only and human-supervised controls.
9. UI integration remains a separate reviewed workstream; menu cleanup and benchmark-engine implementation must not be bundled.

This is a PM-approved planning sequence, not an implementation authorization. Do not assign work to the Executioner until the current target validation and Benchmark-chat assessment are complete and a separate bounded order is issued.

### Current status and governance

The user-operated validation stage is active once installation proceeds. Campaign Generator/controller implementation is **DEFERRED** pending that stage and its analysis. The next benchmark batch and Phase 4 remain under their existing gates. The proposal branch is design-only; do not merge it or use it as an implementation baseline without fetching the latest project source and exact hashes again.

PM assessment was recorded in [Issue #5 comment 8108432085](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8108432085). PR #16 package count clarification is recorded in [PR #16 comment 8108432886](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8108432886).


## User clarification — logging, non-release boundary and offline readiness (2026-12-27)

### Product boundary

**LocalAI is a private, local software project and will never be publicly released, generally distributed or commercialized.** A possible future installation on another device or at another organization (the Foodbank idea is hypothetical at this point) is not a public release. It is a separate, purpose-specific deployment decision requiring its own suitability assessment and applicable local/national legal, privacy, institutional and operational review. Do not design the project roadmap around a public product launch.

The existing continuity context already establishes the local-first/private design and the confidentiality of the historical conversation archive. The explicit no-public-release boundary is now recorded here as the controlling PM requirement.

### Session logging modes

The user's own device uses **Personal / Owner-Operated** mode:
- Full local logging is on by default, not opt-in.
- Record all locally available session material: prompts, model responses, metadata, stage/handoff artifacts, tool/retrieval references, request settings, validation outcomes, failures, benchmark outputs and decision traces.
- Do not show recurring consent/content-capture prompts in this mode.
- Keep logs and evidence local. No automatic external upload or telemetry transmission.
- Preserve records by default. Any retention/deletion policy is an explicit owner-controlled setting, not a hidden automatic discard.

A device-level setting exposes:
- `Personal / Owner-Operated`: local owner authorizes comprehensive local logging and waives the software's consent prompts for that device.
- `Shared / Institutional`: configurable notice/consent, access, exclusion, retention and privacy behaviour for a genuinely shared or third-party deployment.

A settings override only waives the software's own prompts where the local device owner/operator has authority. It does not waive applicable law, institutional policy or other binding obligations. A Foodbank or other third-party installation is not authorized by this note and requires its own deployment review.

This explicitly supersedes the earlier opt-in recommendation in the Campaign Generator PM assessment. That recommendation was too restrictive for the primary personal-device operating model.

### Near-term offline-readiness constraint

The user expects to be without internet access for several consecutive days in the near future. The exact outage start/end is not yet specified. The project now has an explicit scheduling goal: **make as many useful, already-authorized LocalAI options operational and locally available as can be safely completed before connectivity is lost.**

The user's immediate sequence is user-directed:
1. Run the first applicable smoke.
2. Take the planned coffee/news-ingestion break.
3. Reboot.
4. Continue the remaining smoke and validation work.

Do not interrupt this sequence with new implementation activity or unnecessary questions.

PM priorities during the remaining online window:
- Finish validation-package verification/installation under the existing handoff.
- Complete post-install diagnostics and applicable smoke screens, observing available telemetry concurrently.
- Continue the already authorized TaskScale / Sequential Drift queues as each individual smoke, identity, resource and readiness gate passes. Maintain one generation at a time and exact runtime ownership.
- Preserve complete local logs, actual RunIds, package/configuration fingerprints, queue state, failures/pauses and resumable checkpoints so work can continue offline.
- Once the current results are available, have Benchmark chat and PM rapidly identify the highest-value additional existing options that can realistically be made usable before the outage. Prioritize by value, technical readiness, availability of local dependencies and validation effort. Do not expand queue scope, bypass semantic/runtime gates or implement speculative architecture simply to increase the number of visible menu choices.
- Inventory dependencies and internet-dependent steps while connectivity remains. Any new downloads or system changes still need a specific technical justification and approval.
- Prepare a local evidence/handoff bundle so the work can continue during the outage and be reconciled with remote GitHub state when connectivity returns.

The Campaign Generator/Controller design remains accepted in principle but implementation is deferred until the current validation evidence is reviewed. The approaching offline window may justify a small, high-value offline-readiness tranche after that review; it does not authorize skipping the current benchmark sequence or building the full architecture prematurely.

### Current stop point

The user's next action is the first smoke, followed by the stated break, reboot and remaining validation. PM's next project action is evidence review and rapid offline-readiness prioritization after the user provides results. No exact outage date or target installation result is yet confirmed.

PM clarification comment: [Issue #5 comment 8108733643](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8108733643).

## User decision - usable offline target and adaptive orchestration destination (2026-12-27)

### Operating assumption and practical success criterion

The user expects to retain access to the laptop for most of the approaching multi-day internet gap, potentially with substantial idle periods. Offline readiness should therefore aim to leave a genuinely usable local assistant and its supporting tools operational, not merely a benchmark harness. Idle periods are a useful opportunity for reliable, sequential benchmark-generation work, provided existing thermal/resource controls, single-generation ownership, pause/stop conditions and resumable evidence capture remain in force. This is not authority to change workstation power settings, run indefinitely, or bypass target safety gates.

The exact internet-outage dates remain unspecified.

### Staged usable-system target

1. **Reliable single-module Campaign Generator first.** A dependable single-module generator with a useful range of variations should be sufficient to create a substantial evidence base. Additional modules and breadth are desirable but should not delay the first reliable, useful generator. It should be able to make safe use of laptop idle time through deterministic campaign compilation, sequential execution on the existing backend, durable logging and recovery/resume behaviour. It remains a compiler over trusted scenes and registered configurations, not a model-authored benchmark authority.
2. **Small, fixed, user-facing pipelines next.** Establish a few compact, validated pipelines as ordinary user functions for designated operating modes such as RPG and Research. They should be useful offline without waiting for the full adaptive controller. Preserve the existing exact source/runtime/profile gates and manual qualification boundaries.
3. **Long-session logging and retrieval.** Provide external, local logging and retrieval over those records for long RPG and other sessions, so a session can be continued with reliable chronology, state and provenance rather than relying on an ever-growing prompt. The complete locally available history remains preserved under Personal / Owner-Operated logging policy. A compact retrieval projection should normally combine the recent five rounds with the most relevant older chunks; the retrieval window is not a replacement for or deletion of the full log.
4. **Standalone Qwen chat surface.** Provide a user-accessible single-model Qwen chat/overlay outside pipeline execution. It should use the existing launcher and preset/configuration database to expose suitable model/runtime/preset combinations for different purposes. If the adaptive controller is not ready, the standalone surface should still expose the currently strongest evidence-backed settings available, with qualification status made clear. This must remain a separate user function, not a forced pipeline-only entry point.
5. **Adaptive controller as the eventual integrated destination.** The controller's scope is general orchestration, not merely a special-purpose conflict-resolution mode. It should use qualified model/role/preset/runtime and route evidence to choose suitable components and construct or revise a route as the session evolves.

### Controller behaviour envisaged by the user

The future controller should be able to reason over the component and pipeline performance data, including questions such as:
- Which models or roles are the most promising participants for resolving a particular disagreement?
- Is a two-model or three-model approach more suitable for this case?
- Which model should independently analyse or audit the resulting resolution?
- What bounded alternative should be tried when one or more resolution approaches fail?
- How many resolution/recovery attempts are allowed for this session or pipeline? This should be a user-selectable, clearly defined budget at the entry point of end-user-accessible pipelines.
- Has the current prompt/context/task become too large or complex for the present model/route to produce a reliable result? If so, can the controller delegate distillation, independent checking or bounded subtasks to better-suited components?

Examples include distilling a large session state with one or two models, checking the distilled state with another, then delegating narrow authoritative tasks such as money and inventory tracking. The controller should preserve source obligations, authoritative state and handoff provenance while changing the route. It must be able to select alternatives from the broader qualified component database, rather than assuming one fixed resolution workflow.

The existing design governance remains controlling: deterministic policy owns route eligibility, bounds, resource/context preflight, retries, user permissions and fail-closed behaviour; an optional Controller Model is advisory and cannot certify itself, bypass policy or create unbounded loops. Route selection, delegation, attempts and fallback decisions must be auditable. The precise scoring, conflict taxonomy, attempt semantics and orchestration schema require the later integrated design review; these examples are intended destination behaviour, not a frozen implementation contract.

### Durable context and modular RAG direction

The user envisages substantial local storage capacity (approximately 100 GB as a planning-scale example) for durable session logs and externally stored context. This is a design target, not a verified statement about current free disk capacity or a fixed hard quota.

The user proposed writing the complete session context into two concurrent log files with different starting points, allowing retrieval to draw from a bounded recent window (normally the last five rounds) plus the most relevant historical chunks without loading the entire accumulated history into the active prompt. Preserve this as a design requirement to evaluate, not a finalized storage schema. The design review must establish integrity, ordering, checkpoint/replay, recovery and indexing semantics so the concurrent records do not create silent gaps or contradictory state.

RAG and the wider system should remain modular so further capabilities and task-specific modules can be added without rebuilding the whole application. Do not prematurely bind this direction to a specific database, log rotation scheme or storage implementation.

### Agreed decision sequence and authorization boundary

The user explicitly set the next sequence:
1. Complete the currently active target smoke and validation work.
2. Analyse the resulting benchmark and operational evidence with the Benchmark Reviewer and PM.
3. Use a separate UI/design review chat to design how the generator, fixed user-facing modes, Qwen standalone surface, logging/retrieval, RAG and eventual adaptive controller fit together.
4. Return to PM with the combined design for reconciliation, prioritization and a bounded Phase 4 plan.

This clarification does not interrupt or replace the immediate user-operated smoke / break / reboot / remaining-validation sequence recorded above. It does not authorize implementation before the benchmark analysis, broaden the active validation queues, promote unqualified presets, alter the execution engines, or authorize Phase 4 by itself. The earlier Campaign Generator architecture remains accepted in principle with staged implementation; the practical user-facing offline functions and the broader controller destination are now explicit acceptance goals for the later integrated design review.

## Validation package v0.5.0-validation.2 CI failure and PM correction order (2026-12-27)

**Status: HOLD.** The attempted compatibility correction for the inventoried Qwen35Inference runner has not passed its exact-head lifecycle suite. No new package artifact was produced; target installation and validation remain paused.

- PR #16 current head at review: `5f5b36f0c632c75a4d764c7a4305bdab71c347a9`.
- Integrated package workflow [52043921786](https://github.com/ianbencher-hash/localai/actions/runs/52043921786): failed at job `160918892361`, step 27, `Execute Windows PowerShell 5.1 installer lifecycle tests`. Package upload step was skipped; no artifact was produced.
- TaskScale RuntimeManager [52043921788](https://github.com/ianbencher-hash/localai/actions/runs/52043921788): passed on the same head.
- Phase 3 thermal pacing [52043921720](https://github.com/ianbencher-hash/localai/actions/runs/52043921720): passed on the same head.
- The failure occurs at the new Qwen35Inference fixture Git-identity assertion, before the positive installer upgrade or negative tamper-rejection transaction executes.

### Exact cause independently established

The immutable source fixture from commit `145f7d706d20f2610c8daa61c9680f8f32737eea` is verified by the workflow as:
- raw Git blob SHA-1: `b7a5b16d3eb20e2a233f761461332715329ffc95`;
- raw SHA-256: `bed63d37a91b642ee320bfb7d26b1d4aaaff2a332cfc644f7b29efa280dc82b2`;
- byte length: 48,614.

The installer and lifecycle test's `Get-GitBlobSha1` helper normalizes CRLF to LF before calculating a Git blob hash. Applying that exact transformation to the pinned fixture yields normalized Git blob SHA-1 `0c222d3ae5af5adda98f5c108aeb03e0aac072c9`, not the raw source blob `b7a5...`. The workflow's raw source checkout verification succeeds, then the lifecycle test compares the helper's normalized result with the raw hash and fails.

This is also a production compatibility issue, not merely a test assertion: production installer preflight uses the same helper to resolve Git SHA-1 baselines into the local SHA-256. Adding only the raw `b7a5...` value does not make the user's CRLF local file an accepted baseline. The user's prior installer rejection therefore remains unresolved.

### PM correction order

PM review was posted to PR #16 as [comment 8110142438](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8110142438).

Executioner is directed to:
1. Preserve the existing CRLF-normalizing helper semantics.
2. Add/document the exact normalized compatibility hash `0c222d3ae5af5adda98f5c108aeb03e0aac072c9` for this one exact path, retaining independent immutable-source verification of raw Git blob, raw SHA-256 and length.
3. Correct lifecycle assertions to distinguish raw source identity from normalized installer compatibility identity.
4. Execute the full positive actual-installer upgrade and one-byte-tamper fail-closed transaction. The negative case must prove no disposable-workspace path or bytes changed.
5. Rerun all three required exact-head PR workflows. Inspect the final package artifact and inner ZIP hash only after all required workflows pass and the upload exists.
6. Stop for PM re-review.

No global hash semantics changes, other baseline additions, weakening of unknown-variant rejection, target installation/rerun, target file edits, runtime/model/API/smoke/telemetry/queue activity, workstation changes, or PR merge are authorized by this correction order.

### Target validation disposition

The previously authorized user-operated target validation is **temporarily held** until a corrected package is independently reviewed and the user explicitly decides to retry installation. The user's machine remains untouched by this CI work. Do not represent the earlier package as installed, target-tested or validated.

## PM acceptance — validation package v0.5.0-validation.3 source/CI gate (2026-12-27)

**Disposition: ACCEPTED at source/CI and package-integrity level. Target installation remains held pending the user's separate explicit decision to retry. PR #16 remains open and unmerged.**

I independently reviewed the corrected PR head, exact-head workflow records and job logs, installer baseline/source diff, lifecycle transactions, downloaded GitHub artifact, inner installer ZIP and all payload manifest entries. The Executioner handoff is supported by the retrieved evidence.

### Corrected compatibility identities

The exact inventoried Qwen35Inference runner is distinguished correctly:
- Raw source Git blob SHA-1: `b7a5b16d3eb20e2a233f761461332715329ffc95`.
- Raw SHA-256: `bed63d37a91b642ee320bfb7d26b1d4aaaff2a332cfc644f7b29efa280dc82b2`.
- Raw length: 48,614 bytes.
- Existing installer's unchanged CRLF-normalizing compatibility hash: `0c222d3ae5af5adda98f5c108aeb03e0aac072c9`.

The production installer baseline retains the previous historical identity and adds only the normalized compatibility hash for `launcher/modules/qwen35inference/run.ps1`. The raw blob remains independently checked in the immutable fixture; it is not inserted as a production compatibility baseline. No global hash behaviour or unrelated historical baseline was changed.

### Installer lifecycle evidence

The actual installer was run by the Windows PowerShell 5.1 lifecycle suite against disposable workspaces:

1. **Positive transaction:** the exact inventoried runner was staged. Raw Git identity, normalized compatibility identity, SHA-256 and byte length all matched. The installer exited 0, upgraded the runner and installed the exact package-manifest hash and length.
2. **Negative transaction:** one byte was changed in the historical runner. The installer rejected it before apply (exit 1). The before/after workspace comparison confirmed every disposable-workspace file path and SHA-256 remained unchanged.
3. Existing clean-install, TaskScale v0.1.3 upgrade, idempotence, Workbench exact-pair preservation/partial-pair rejection and interrupted-install rollback cases also passed.

The exact integrated PR workflow log prints **485 installer-lifecycle assertions, 0 failures**. These are disposable GitHub Windows PowerShell 5.1 workspace tests, not tests on the user's laptop.

### Exact-head workflow verification

PR #16 head: `162cf6cd0896aa44678fbc30ba0ebe697c944a36`.

All three required PR workflows and the separate push package workflow completed successfully:
- Integrated package/lifecycle/upload PR run [52046715954](https://github.com/ianbencher-hash/localai/actions/runs/52046715954), job `160927953323`.
- TaskScale RuntimeManager PR run [52046715818](https://github.com/ianbencher-hash/localai/actions/runs/52046715818), job `160927952722`.
- Phase 3 thermal pacing PR run [52046715992](https://github.com/ianbencher-hash/localai/actions/runs/52046715992), job `160927953223`.
- Separate push package run [52046710564](https://github.com/ianbencher-hash/localai/actions/runs/52046710564), job `160927938204`.

### Independent package-artifact verification

Downloaded PR artifact [17950053611](https://github.com/ianbencher-hash/localai/actions/runs/52046715954/artifacts/17950053611):
- Outer artifact: 370,381 bytes.
- Outer SHA-256: `a00b03d279fb53fe4f3e12be518a1de5624f3725904563a2d25fe05e270292c0`, matching GitHub's artifact digest.
- Inner ZIP: `LocalAI_ExecutionCampaign_v0.5_validation_install.zip`, 377,382 bytes.
- Inner ZIP SHA-256: `5ae983c9ce762bae26d737837fb675a3c5d3d49b5745659b6ece0519cbca3bb1`.
- Manifest version: `0.5.0-validation.3`.
- All 56 payload entries independently matched actual ZIP content, SHA-256 and byte length: zero missing, zero hash mismatches, zero length mismatches.
- Packaged Qwen35Inference runner SHA-256: `d4861efffe9775671f960600e324f82add825189712961aeace4152dd07c3807`.

The separately built push artifact is a distinct build and is not substituted for the inspected PR artifact.

### Repository and ownership state

- PR #16 remains open, non-draft and unmerged at `162cf6cd0896aa44678fbc30ba0ebe697c944a36`, based on `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`. The five-commit correction from validation.2 changes only the workflow fixture handling, production installer compatibility entry, lifecycle test, README and package handoff.
- The existing Executioner continuity PR #11 remains open and unmerged at head `d1ce8a5646e808aaa4a9e1f3c26befb6f5a19914`, base unchanged at `5e7c421f187f6e30abb4954e206c1718923e72b6`, with exactly one changed path: root `EXECUTIONER_STATE.md`. Its latest file blob is `5adeaac88853758f276b0a6e0d67fed94cd74206`. PM-owned continuity files were not changed by the Executioner update.
- PM review acceptance is not merge authorization. No PR was merged.

### Target gate and remaining authorization

The validation package v0.5.0-validation.3 is accepted as a source/CI-verified validation package. **This does not itself authorize or perform another target installation.** The earlier validation.1 preflight rejection was non-modifying; validation.2 was superseded by this corrected package. The user's laptop remains unmodified by these CI operations.

The previously selected user-operated TaskScale / Sequential Drift target-validation scope remains in place but is paused at the package-install gate. The user must explicitly decide whether to retry installation using the exact inspected PR artifact and its inner ZIP SHA-256 above. If the user authorizes retry, resume the existing install handoff and prior target checks; do not expand scope, skip target preflight, start runtime/queues prematurely, change workstation settings, touch `E:\\RAG`, or merge PRs.

Phase 4 and the next benchmark batch remain deferred. No target installation, runtime/model/API/inference, smoke, telemetry, queue, benchmark or workstation operation occurred during this PM review.

PM acceptance comments: [PR #16 comment 8110310011](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8110310011) and [Issue #5 comment 8110310443](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8110310443).



## Continuity reconciliation note — 2026-12-27

The unstructured conversation excerpts previously appended below this point have been incorporated into the current checkpoint above and the role-authored Issue #5 handoffs. They are removed from this rolling PM file to avoid duplicating raw dialogue and leaving contradictory status statements at the end of the record. The GitHub issue comments and PR history remain the historical source.

This update adds the continuity index, restores the mandated PM_STATE-first reading order, supersedes the stale validation.3 header, records validation.6's target-preservation blocker and the three user-verified scene identities, and records the corrected benchmark operating context. It does not authorize implementation, installation, runtime activity, inference, benchmark execution, queue release, preset promotion or merge.


## PM action — validation.7 lifecycle negative-fixture path correction (2026-12-27)

**Current gate: REJECTED pending corrected exact-head CI.** PR #16 remains open, non-draft and unmerged at `bcbce8b7e471fad83eb4329d8b464f26e6dc9eaa`, base `64e15eebab04608872ad076198a9189541f9000f`.

Both integrated package workflows failed at lifecycle step 31 and skipped artifact upload: PR run [52066989264](https://github.com/ianbencher-hash/localai/actions/runs/52066989264), job `160992792546`; push run [52066983138](https://github.com/ianbencher-hash/localai/actions/runs/52066983138), job `160992772001`. TaskScale orchestration PR run [52066989474](https://github.com/ianbencher-hash/localai/actions/runs/52066989474) and thermal pacing PR run [52066989226](https://github.com/ianbencher-hash/localai/actions/runs/52066989226) passed on the same head.

PM independently fetched both integrated job logs and the exact lifecycle source. Both logs confirm the same test-fixture defect: the first one-byte-tamper case creates a directory name containing the entire relative file path; the nested path exceeds the Windows runner limit; `git hash-object --no-filters` cannot open the file; the test then throws on `.Trim()` of the missing result. The installer is never invoked for the first negative case, so none of the five new negative transactions is verified. The prior positive combined transaction did complete: the actual installer accepted all three TaskScale scene and both thermal predecessors together, and the five installed replacements were checked against package SHA-256 and lengths. No artifact was produced.

**New bounded PM order issued:** [Issue #5 comment 8113791949](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113791949). Executioner may edit only `Tests/InstallerLifecycle/Test-ExecutionCampaignInstallerLifecycle.ps1` on the existing PR #16 branch/base. Required correction: use short deterministic per-case workspace directory names; preserve original relative paths in diagnostics; enforce a conservative 240-character fully qualified tampered-file path ceiling before file access; check Git exit status and nonempty/valid output before trimming; retain all five independent actual-installer rejection/no-change transactions and the combined positive transaction.

All four exact-head Windows PowerShell 5.1 workflows must pass on one final commit. Both integrated jobs must complete lifecycle tests and upload the package. Only then may the artifact be handed to PM for independent outer/inner ZIP and all 56 manifest-entry verification. No production installer/baseline/allowlist/workflow/package metadata or unrelated test changes are authorized. No target install/retry, workstation change, runtime/model/API/inference, smoke, telemetry, queue, benchmark, preset promotion, or PR merge is authorized.

## PM acceptance — validation package v0.5.0-validation.7 (2026-12-27)

**Disposition: ACCEPTED at source/CI and package-artifact integrity level.** PR #16 remains open, non-draft and unmerged at `6a7925396c758904fcec0db9c40927fb9f2910d0`, branch `validation-package-integration-2026-12-27`, based on `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`. The branch ref matches the PR head.

Compared with the previously PM-reviewed head `bcbce8b7e471fad83eb4329d8b464f26e6dc9eaa`, the two-commit correction changes exactly one path: `Tests/InstallerLifecycle/Test-ExecutionCampaignInstallerLifecycle.ps1` (+23/-5). PM independently reviewed both commit diffs and the final source. It uses deterministic `01`–`05` workspace labels, checks the fully qualified tampered-file path against the 240-character ceiling before fixture I/O, validates captured Git output and exit status (including a single 40-hex object ID) before trimming, and preserves all five independent negative transactions and their complete workspace no-change checks. No production installer, workflow, baseline, allowlist, package metadata or unrelated path changed.

All four exact-head workflows passed:
- Integrated PR [52068794610](https://github.com/ianbencher-hash/localai/actions/runs/52068794610), job `160998578425`.
- TaskScale orchestration PR [52068794618](https://github.com/ianbencher-hash/localai/actions/runs/52068794618).
- Thermal pacing PR [52068794612](https://github.com/ianbencher-hash/localai/actions/runs/52068794612).
- Integrated push [52068789899](https://github.com/ianbencher-hash/localai/actions/runs/52068789899), job `160998563268`.

PM independently fetched both integrated logs. Each completed lifecycle step 31 and artifact-upload step 32 and reported **626 Windows PowerShell 5.1 installer lifecycle assertions passed**. The combined actual-installer positive transaction accepted all three TaskScale scene and both thermal predecessors together and verified their five installed package hashes/lengths. Each of the five independent negative cases passed raw SHA-256 change, raw Git-blob change, preserved byte length, actual-installer rejection before apply (exit 1), and complete disposable-workspace path/SHA-256 no-change verification. PM counted five passing instances of each assertion class in each integrated log.

PM downloaded and independently inspected the exact PR-run artifact [17959279941](https://github.com/ianbencher-hash/localai/actions/runs/52068794610/artifacts/17959279941):
- Outer ZIP: 372,603 bytes; SHA-256 `7e1b0e1d3eeca56735dac2b1254b147d16207eb72104760acfbc1f95581b8719`, matching GitHub's artifact digest; one inner-ZIP entry; CRC/integrity passed.
- Inner installer ZIP: 379,583 bytes; SHA-256 `6fcd633236df393c8b6e181ae00cb422614fd0d060966b4e1965262ea36391e1`; CRC/integrity passed.
- Manifest Package ID `LocalAI_ExecutionCampaign_v0.5`, version `0.5.0-validation.7`, 15,778 bytes, SHA-256 `f93187c672349bdec5434005c9ed5b6c226a53d40d18a7d716771c12469e7384`.
- Exactly 56 unique manifest entries and 56 actual payload files. All paths, SHA-256 values and byte lengths match; zero missing, extra, duplicate, hash-mismatched or length-mismatched payload entries. No unsafe paths or unexpected file types. The expected four root-level installer/README/handoff files and directory entries are separate from the 56-file payload manifest.

Validation.7 is therefore accepted at source/CI and archive-integrity level only. This is not target installability or workstation operation evidence. **Target installation/retry is not ready for separate user authorization yet** because the prior 56-path workstation overlap audit still identifies seven existing unrecognized/mismatched files that remain fail-closed. Resolve those first under a separate bounded PM order, then obtain the user's separate explicit authorization before retry. No merge, target operation, runtime/model/API/inference, smoke, telemetry, queue, benchmark, preset promotion or Phase 4 work is authorized. No merge or target operation occurred during PM review.

Full PM acceptance: [Issue #5 comment 8113959580](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113959580); PR #16 review note: [comment 8113960021](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8113960021).


## PM clarification — target preservation gate remains blocked after validation.7 (2026-12-27)

Validation.7 is accepted only at source/CI and package-artifact integrity level. The previous path-complete 56-path workstation overlap audit remains relevant: it classified 31 exact current-package matches, 5 historical predecessors, 2 protected Workbench files, 3 TaskScale scene predecessors, 2 thermal predecessors, **7 existing files that remain unrecognized/mismatched and fail-closed**, and 6 missing diagnostic scripts that are new-file additions rather than overwrite conflicts.

The final validation.7 correction changed only `Tests/InstallerLifecycle/Test-ExecutionCampaignInstallerLifecycle.ps1`; installer production logic, baselines and allowlists were unchanged. The new scene/thermal lifecycle fixtures prove those five exact predecessors are accepted/rejected as intended in disposable CI workspaces. They do not resolve the other seven target-file identities. **Target installation is NOT READY**, even for a separate user authorization decision, until those seven exact existing-file identities are reconciled using the already-returned scan and source provenance under a bounded PM order. Do not repeat the full 56-path scan by default: it was path-complete, and its raw SHA-256/byte-length values are usable; its Git-blob columns remain a known auxiliary checker defect. After the seven identities are resolved and PM re-reviews the target-preservation gate, a separate explicit user authorization is still required before any target retry.

Clarification recorded at [Issue #5 comment 8113969630](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8113969630) and [PR #16 comment 8113970070](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8113970070). No target operation occurred.

## PM follow-up — seven unrecognized target files: evidence recovery plan (2026-12-27)

The user's working hypothesis is that the seven remaining present-but-unrecognized files may be incomplete or abandoned fragments from interrupted prior Executioner work. This is plausible but **unverified**; no file is to be treated as obsolete or safe to replace on that assumption.

PM located and inspected the Library copy of `Check_LocalAI_ExecutionCampaign_56_Path_Identities.bat`. Its embedded read-only scanner checks the same 56 package paths and writes a timestamped `ExecutionCampaignPackageOverlapAudit-YYYYMMDD-HHmmss.txt` report **beside the BAT**. The Library contains the checker BAT but not the generated TXT report. GitHub Issue #5 comments 8112976677 and 8113284334 preserve only the aggregate counts and accepted path classifications, not the seven individual raw SHA-256/byte-length rows. Therefore the exact seven identities cannot yet be reconstructed from the durable PM record. No full scan rerun is requested; recover and upload the existing TXT report.

Once the exact rows are available, PM's proposed evidence sequence is path-specific:
1. Assess structural completeness, file ending, PowerShell parser result where applicable, and differences from the validation.7 package candidate.
2. Trace imports, dot-sourcing, function calls, configuration references and test dependencies across the accepted PR #7, #8 and #10 source trees.
3. Compare the package candidate's actual functions and behaviour with the required implementation, not just filenames or superficial similarity.
4. Classify each path as obsolete, safely replaceable by the existing package candidate, or requiring recovery of unique logic.

Only after this review may PM consider a narrow production installer change. Any accepted predecessor must be bound to the exact target path and exact raw SHA-256 plus byte length; other variants remain fail-closed. The resulting installer behaviour must be tested in disposable workspaces for verified backup, replacement, rollback and tamper rejection. No broad path-level bypass or speculative baseline is authorized.

**Current boundary:** no source edit, installer allowlist/baseline change, target installation/retry, runtime activity, queue, benchmark, or merge is authorized by this assessment. The validation.7 source/CI and archive-integrity acceptance remains separate from target-preservation readiness.


## PM correction — seven overlap-audit identities: six already supported, one missing (2026-12-27)

**This checkpoint supersedes the earlier statement that all seven present-but-mismatched target files remained unrecognized.** The user supplied the missing seven raw SHA-256/byte-length rows. The auxiliary checker’s Git-blob columns remain unusable (all reported the empty-content blob), but PM independently reconstructed the correct source identities from immutable repository commits. Windows CRLF-compatible raw hashes and lengths were verified against the user's rows.

### Exact predecessor disposition

Six of the seven exact target identities already have matching, path-specific Git blob SHA-1 entries in the current PR #16 installer `$baselineHashes` map. The installer's existing `Get-GitBlobSha1` normalizes CRLF to LF and compares these entries; when it matches, the installer derives the exact local raw SHA-256 for its subsequent fail-closed comparison. Do not add duplicate baselines or change the helper.

| Path | Workstation SHA-256 / bytes | Source Git blob | Existing installer mapping |
|---|---|---|---|
| `Launcher/Engine/PipelineEngine.ps1` | `81231719f2fa602c019d082394946129309e2d29e86c37d9c4d02dff6b2a0541` / 74,745 | `c9c867c46ea2a3193b3fff9da9949447a8a34d85` | Present |
| `Launcher/Modules/PipelineRunner/run.ps1` | `a7d76f1fb9b05146009f5aeac01fd317b0c533fa999c722231248ce398340429` / 125,807 | `fd1263277428be3d3031586f3304b32995aff27f` | Present |
| `Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` | `bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5` / 211,053 | `281487d1d0374e0b439e5598e30d6d43a5097a08` | Present |
| `Launcher/Modules/ExecutionCampaign/run.ps1` | `a28abfd5a12c41a031f7011d3e7b2b8494bd5432a4266ea8def449e7dfcf1b34` / 12,741 | `bcf1a9686f44297115ffc21aeb8acce434a19071` | Present |
| `Launcher/Modules/ExecutionCampaign/module.json` | `cafa18b91fa4e9e6172dfc1f6eb7cd8bd966951b2e55ce6c46b200526e0a94ea` / 1,217 | `738847053200c15f6de6118e1850b69d8c74f441` | Present |
| `Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json` | `644de90c5cbf8c664638dde25a79501f911794c6f98b9ecd6a496df20dfbc894` / 31,921 | `feb1f668f3f07290a6dd48766245f1b488fd288f` | Present |

The remaining Qwen4 lifecycle predecessor is exact source, not an unidentified fragment, but has no matching installer map entry:
- Path: `Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1`
- User raw SHA-256: `9f1dcecc67eab0d21faa76a39b3938ce1c08a35ec3e12c92f03ba22a3b7e73a9`
- Length: 30,938 bytes
- Immutable commit: `0e2882bc8e95bf1ad192ef18b41c02557b2d0b0f`
- Git blob: `d3a92ebb667892de0437c2d51597a56192d48ea0`
- Current validation.7 package candidate: 31,054 bytes, raw SHA-256 `aba571599c76d4e660bd9f71f07f699de68ab1563f0e1a9525e767a6bd943478`.

All seven target bytes resolve to complete committed source revisions. No evidence supports the earlier working theory that these are incomplete/truncated fragments from interrupted Executioner work. The newer package versions retain the implementation and add documented corrections: shared JSON helper dependency, decoupled legacy dispatch, prompt/completion token-usage provenance, Qwen4 lifecycle state fields, and corrected Qwen4 runtime identity. The older Qwen4 lifecycle file is a complete adapter snapshot.

The existing lifecycle suite already covers the historical ExecutionCampaign engine/runner pair from immutable commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08` in a positive actual-installer transaction and a modified-engine negative transaction. The Qwen4 menu/lifecycle diagnostic exercises adapter parsing, synthetic start/stop, API unload confirmation, PID ownership refusal and menu dispatch, but does not prove installer backup/replacement of the exact 30,938-byte old adapter.

### New bounded PM order

PM issued [Issue #5 comment 8114338675](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8114338675), correcting the original seven-file disposition. PR #16 remains verified open, non-draft and unmerged at `6a7925396c758904fcec0db9c40927fb9f2910d0`, base `64e15eebab04608872ad076198a9189541f9000f`, existing 30-path aggregate scope.

Authorized scope is limited to the installer, lifecycle test, workflow, package README and validation handoff. It:
1. Adds only the exact raw SHA-256 baseline for the Qwen4 lifecycle path, with immutable commit/blob provenance; leaves the six existing entries unchanged.
2. Pins and validates all seven exact source fixtures (PR #7 head `8d164b4fb2d58fef83e7d5c836360f0c6932871d` for five, existing `ee71e65...` checkout for engine/runner) including source commit/blob, CRLF-compatible raw SHA-256 and length.
3. Adds one combined actual-installer positive transaction for all seven. It verifies exact original backup SHA/length and exact package replacement SHA/length for every path.
4. Adds seven independent one-byte-tamper negatives. Each must be rejected before apply and leave the full disposable-workspace path/SHA-256 inventory unchanged.
5. Preserves all existing lifecycle tests, including the five scene/thermal negatives, historical engine/runner pair, Workbench preserve-only and the 626 existing assertions.
6. Advances package metadata consistently to `0.5.0-validation.8`, runs all four exact-head Windows PowerShell 5.1 workflows on one final SHA, and hands the exact PR artifact to PM for independent 56-entry manifest and archive review.

No duplicate historical baseline is authorized for the six already-supported files. No wildcard/path-only bypass or change to global CRLF normalization is authorized.

**Current boundary:** six target identities are source/baseline-supported; the seventh Qwen4 lifecycle identity awaits the bounded installer baseline and lifecycle proof. Target installation is still NOT READY. After successful exact-head CI, archive review and PM target-preservation re-review, the user must separately authorize any workstation retry. No target installation/retry, machine change, runtime/model/API/inference, smoke, telemetry, queue, benchmark, preset promotion, merge or Phase 4 work is authorized.


## PM acceptance — validation package v0.5.0-validation.8 (2026-12-27)

**Disposition: ACCEPTED at source/CI, validation-package archive-integrity, and seven-predecessor target-preservation evidence level.** PR #16 remains open, non-draft and unmerged at `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, branch `validation-package-integration-2026-12-27`, base `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`. The head is one commit ahead of authorized parent `6a7925396c758904fcec0db9c40927fb9f2910d0`; the aggregate PR remains exactly 30 changed paths. The final commit changes exactly the five PM-authorized paths: installer, installer lifecycle test, integrated package workflow, package README and validation handoff. No other path changed.

### Seven-predecessor compatibility correction

The production installer diff adds exactly one new path-specific raw SHA-256 baseline:
- Path: `launcher/modules/qwen35inference/qwen4rustingstratalifecycle.ps1`
- Exact Windows predecessor SHA-256: `9f1dcecc67eab0d21faa76a39b3938ce1c08a35ec3e12c92f03ba22a3b7e73a9`
- Length: 30,938 bytes
- Immutable provenance commit: `0e2882bc8e95bf1ad192ef18b41c02557b2d0b0f`
- Git blob: `d3a92ebb667892de0437c2d51597a56192d48ea0`

The installer file diff is exactly five added lines for that one block. The six previously supported path-specific entries remain unchanged. The global CRLF normalizer, other baselines and installer allowlist were not changed. The immutable fixture workflow pins PR #7 head `8d164b4fb2d58fef83e7d5c836360f0c6932871d` for five source files and historical commit `ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08` for the Execution Campaign engine/runner pair. It verifies the source Git blobs, exact raw SHA-256/length and deterministic Windows CRLF bytes.

### Exact-head CI and installer lifecycle

All four required Windows PowerShell 5.1 workflows passed on the exact final head:
- Integrated package PR [52072811274](https://github.com/ianbencher-hash/localai/actions/runs/52072811274), job `161011278886`.
- Integrated package push [52072805752](https://github.com/ianbencher-hash/localai/actions/runs/52072805752), job `161011259915`.
- Workload-aware thermal pacing PR [52072811271](https://github.com/ianbencher-hash/localai/actions/runs/52072811271), job `161011279103`.
- TaskScale RuntimeManager orchestration PR [52072811308](https://github.com/ianbencher-hash/localai/actions/runs/52072811308), job `161011279096`.

PM independently fetched both integrated job logs. Each reports **1,174 Windows PowerShell 5.1 installer lifecycle assertions passed**. Each log independently confirms one combined actual-installer upgrade of all seven exact predecessors; seven byte-exact original backup SHA/length pairs; seven exact installed package SHA/length pairs; and seven independent one-byte-tamper transactions rejected before apply, each preserving the complete disposable-workspace path/SHA-256 inventory. The previous validation.7 lifecycle coverage remains included.

### Independently inspected PR artifact

PM downloaded the artifact from the integrated PR run, not the push run: [artifact 17960239989](https://github.com/ianbencher-hash/localai/actions/runs/52072811274/artifacts/17960239989).
- Outer ZIP: 373,920 bytes; SHA-256 `15950ab456473298e49001b7f673f8e0a2b64eb1ed1bb6b4d1abd74e51f516fb`, exactly matching GitHub's artifact digest; ZIP CRC/integrity passed.
- Inner installer ZIP: 380,884 bytes; SHA-256 `c926177e44643f006a5c749411c39261e24e7adfecc0060f7b17b6d8991949db`; ZIP CRC/integrity passed.
- Manifest: Package ID `LocalAI_ExecutionCampaign_v0.5`, version `0.5.0-validation.8`, 15,778 bytes, SHA-256 `4d35dfdee83deaa4732f3b3a06e5f407beaf4130eb590b0c317008c0398100d5`.
- Exactly 56 unique manifest entries and 56 payload files. All paths, SHA-256 values and byte lengths match; zero missing, extra, duplicate, hash-mismatched or length-mismatched entries. No unsafe manifest paths were found.
- Direct comparison with the previously accepted validation.7 artifact confirms the same 56 payload paths, SHA-256 values and lengths. Only the package version changes in the manifest. The packaged installer adds the single five-line Qwen4 compatibility block described above.

### Boundary and authorization

The seven exact predecessor identities are now covered by path-specific compatibility evidence, actual-installer upgrade/backup checks and independent tamper rejection. This closes the prior seven-file target-overlap identity blocker. **Validation.8 is accepted as the current validation package candidate and is eligible for a separate user decision about an installation retry.** This acceptance does not itself authorize target installation: the exact v8 artifact must still be selected by the user, and a separately explicit user authorization is required before any workstation operation. A normal fail-closed target preflight remains mandatory; no bypass is permitted.

No workstation files were changed, no target installation/preflight/retry occurred, and no runtime/model/API/inference, smoke, telemetry, queue or benchmark activity occurred during this review. PR #16 remains unmerged; no PR merge is authorized. This is not the final consolidated delivery. Phase 4 and the next benchmark batch remain deferred.

Executioner handoff: [Issue #5 comment 8114598246](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8114598246). PM acceptance: [Issue #5 comment 8114658988](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8114658988) and [PR #16 comment 8114659462](https://github.com/ianbencher-hash/localai/pull/16#issuecomment-8114659462).

## PM strategic assessment — design-first benchmark programme pivot (2026-12-27)

**Disposition: PM recommends a priority and sequencing change. This is a planning decision only, not source implementation or target-operation authorization.** User reports that validation.8 installed successfully, while the installed launcher exposes several unresolved functional and product-flow problems. Installation success is USER-REPORTED; PM did not inspect the workstation or run target commands.

### Strategic recommendation

Pause broad repair of the current interactive menu and defer feature-level patches whose affected entry points are likely to be replaced by the new UI/workflow. Preserve a defect register with reproduction evidence and severity. Continue only critical fixes needed to protect user data/state, runtime ownership, thermal/resource safeguards, installation safety, or existing usable operations. Preserve logs, exact manifest identities and campaign state; do not delete state files to get past a version mismatch.

The proposed new order is:
1. Read-only intake and inventory of the next benchmark candidate pack.
2. Independent Benchmark Reviewer assessment of candidate value as submitted, without silently rewriting or promoting scenes.
3. PM reconciliation and approval of the benchmark catalogue, model-role matrix, controls, scoring, multi-setting design and execution budget.
4. Technical architecture and UI/Design workflow design based on those accepted semantics and data contracts. UI exploration may run in parallel, but implementation-ready navigation/workflows should not be frozen before benchmark semantics are reviewed.
5. Engineering implementation of a bounded deterministic Campaign Generator and runner integration, with UI collaboration. Start with single-model, fixed multi-model pipeline, matched controls, named setting conditions, repetitions, serial execution, checkpoint/resume and reproducible manifests. Defer an adaptive Controller Model and broader autonomous controller features until the deterministic foundation is proven.
6. Disposable validation, then separately authorized target installation and a small controlled pilot before any long queue.

### Evidence and confirmed repository observations

- The benchmark-generator/controller architecture proposal exists on branch `benchmark-controller-generator-design-2026-12-27`, commit `2249b62c6e6038413d5408144a48e8b30151c283`, file `Projects/LocalAI_MainProject/Design/BENCHMARK_CAMPAIGN_GENERATOR_CONTROLLER_AND_EVIDENCE_ARCHITECTURE_v0.1.md`. It is a design proposal only, not accepted implementation. It separates Campaign Generator, deterministic Controller Policy, runner/evaluator and Observed versus Certified evidence.
- The current benchmark-review tree has 16 base standalone scene definitions and four staged draft scene files under `AutomatedUploads/NextBenchmarkBatch`: BM-TRACK-001, BM-DISTILL-001, BM-ROUTE-001 and BM-TRACE-001. README marks these drafts, inactive and not run. BM-ROUTE is synthetic only. BM-TRACE-001 exists in both the base scene set and staged tree, so duplicate identity/version reconciliation is required.
- The older v0.5 campaign specification describes 48 Qwen3.6 requests, 48 conditional Qwen4 requests, 42 legacy core requests and a 16–17 completion pipeline pilot. These are execution-cell/request counts, not 40+ unique benchmark scene definitions. New intake must distinguish unique scenes from repetitions, parameter conditions and requests.
- The current PipelineRunner campaign creates 18 pipeline jobs from 3 scenarios × 3 preset sets × control/candidate, with serial execution and a repeat prompt for later matched replications. Current settings are three fixed campaign preset sets; this is not yet a flexible campaign generator.
- The candidate pipeline definitions include distinct-model assisted routes such as Phi → Gemma and DeepSeek trace → Gemma. This shows the intended design, but it does not prove what the user's particular target run actually executed. Actual run JSON/log evidence is needed before diagnosing the reported repeated-same-model behaviour.
- The Campaign Campaign Center wrapper currently invokes PipelineRunner with `-CampaignOnly`, which is present in PipelineRunner's parameter block. The user's reported `OpenBenchmarkCampaign` parameter error does not match that inspected call path. Its actual caller/installed source lineage remains UNKNOWN pending invocation/stack evidence.
- ExecutionCampaignEngine deliberately rejects an existing state whose schema, CampaignId or ManifestSHA256 does not match the current manifest, without overwriting it. This is a preservation gate, not a reason to delete/replace state. A version-aware archive/migration/recovery workflow is required in the new product.
- Qwen3.6 pilot and 48-request matrix choices still exist in the current ExecutionCampaign source. The target's inability to reach them may be a discovery/state/menu blocker; source presence is not target operation evidence.
- Qwen35Inference source exposes Qwen3.6 experimental RustingStrata build/qualification/benchmark menu options and a PolyStrata Qwen4 staged comparison. The Qwen4 lifecycle adapter checks for existing model shards, external PLE and runtime; it is not a complete download/preparation wizard. The menu has Qwen4 technical qualification, but PM has no evidence that the user explicitly approved the experimental PolyStrata preparation path. Treat these experimental options as held from the ordinary user workflow pending explicit scope decision.
- Thermal cooldown/pacing is user-reported working and should be preserved as a validated foundation unless evidence identifies a safety defect.
- GitHub uploader SSL failure is user-reported; cause is unknown and must be treated as a separate transport/tooling incident. It must not block read-only benchmark review by another file-transfer path.

### Roles and authorization

This programme needs distinct PM, Benchmark Reviewer, UI/Design and Engineering responsibilities. The Engineering workstream should have an architecture/technical lead responsible for interfaces, state migration, module/runtime contracts and test design, with Executioner implementing only bounded orders and independent QA/evidence review before PM acceptance. UI/Design must not invent benchmark semantics; Benchmark Reviewer must not implement runtime code; PM retains priority, scope and acceptance authority.

**Approved planning scope:** once the user supplies the candidate assets, read-only intake/inventory and independent benchmark review are approved. Candidate assets remain quarantined/staged. No upload into the active registry, activation, model inference, queue, benchmark execution, target machine changes, runtime download, UI implementation, generator implementation, experimental Strata preparation or PR merge is authorized by this assessment.

### Immediate information required

The user should provide the new candidate set as one archive or a collection of files through an available upload route while GitHub uploader SSL failure is unresolved. Confirm whether `40+` means 40+ distinct scene definitions, or the planned 42/48+ request cells described by the existing campaign specification. Do not treat those counts as equivalent.

The target's exact `OpenBenchmarkCampaign` exception and the repeated-model result remain unresolved until actual invocation or run evidence is available. Preserve the existing campaign state and logs while gathering that evidence. No state reset or migration is authorized yet. PM assessment and planning decision are recorded at [Issue #5 comment 8122510762](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8122510762).


## PM clarification — preliminary post-installation assessment routed to Quality Control (2026-12-27)

**This addendum supersedes any wording in the preceding strategic pivot checkpoint that could be read as approving a new product order or implementation priority. No proposed system, menu, generator, runtime-preparation, state-migration, staffing or implementation changes are confirmed or approved by the assessment.**

Formal assessment: [INITIAL_POST_INSTALLATION_AND_BENCHMARK_ASSESSMENT_2026-12-27.md](ASSESSMENTS/INITIAL_POST_INSTALLATION_AND_BENCHMARK_ASSESSMENT_2026-12-27.md), created on this branch and fetched back successfully (blob `cb713765c6c49813d0081c11c2c454a47b7a34e9`).

### User-supplied clarification (USER-REPORTED)

- Qwen inference submenu has 25 options; the required Qwen3.6 benchmark entries are difficult to locate.
- Pipeline activity for Phi and Nemotron appeared to execute roughly seven benchmarks for one model, then further benchmarks from the exact same model after the runtime was killed and restarted. The exact count and sequence are recalled approximately; actual RunIds and stage identities are not yet reconciled.
- Before going to bed, the user ran all combinations through the single-module path for Phi, one combination-set for Nemotron and one set for Gemma.
- The user also ran multi-pipeline sequences for Phi and Nemotron, as best remembered, plus several runs from the original implementation days earlier, before bug-fixing.
- Thermal cooldown is reported working.
- GitHub uploader continues to fail with an SSL error; exact error/transport evidence not yet supplied.

### Current PM evidence interpretation

The Qwen3.6 source operations still exist, while the target's 25-option submenu obscures access. This is not proof that definitions were removed. The repository's current candidate pipeline definitions do include different-model assisted routes; this does not establish that target runs actually invoked those definitions. The same-model pipeline report is now a high-priority QC reconciliation item, not a confirmed code defect.

The installed `OpenBenchmarkCampaign` parameter exception remains unexplained: the inspected Campaign Center wrapper calls PipelineRunner with `-CampaignOnly`, which is declared by the inspected PipelineRunner. QC must establish target file identities and the exact exception call site. The execution campaign manifest mismatch remains a fail-closed state-preservation gate; no deletion, overwrite or reset is authorized.

### User-directed handoff route

The user has directed that Quality Control receives the assessment first, owns and manages the consolidated buglist, obtains reproduction/evidence and hands findings to Engineering. UI/Design follows the initial QC evidence consolidation. Engineering is consulted after UI/Design, using QC findings and design artefacts. The user intends to return to PM for organisational problems or questions requiring PM decisions, not for routine buglist coordination. Benchmark asset/run review may be carried out in the Benchmark chat and reconciled with QC's evidence ledger.

This records the user's requested review route only. It does not approve a new permanent team structure, staffing appointment or product/implementation scope.

### Benchmark archive transfer recommendation

Recommended sequence: upload one ZIP privately to the Benchmark chat first; inventory, checksum, deduplicate and review it there; then propose a curated, safe GitHub staging set through a dedicated branch/PR. Do not mirror an unreviewed raw ZIP or sensitive run outputs into the public repository. Keep source benchmark files and result records unchanged during review. The formal assessment defines the requested archive contents and QC reconciliation fields.

### Authorization boundary and immediate next action

Quality Control review of this preliminary assessment and private evidence archive is the requested next handoff. No menu redesign, bugfix implementation, generator implementation, runtime/model/experimental Strata preparation, target change, state reset/migration, inference, benchmark execution, queue release, promotion, installer retry or merge is authorized by this update. All findings remain provisional until the relevant target/source/run evidence is checked.

## PM assessment — benchmark archive intake and revised QC handoff (2026-12-27)

**Disposition: intake report accepted as a useful preliminary evidence package for QC review; underlying raw archive not independently reprocessed in this PM session.** The user supplied the Benchmark department's read-only intake report for `benchmarks.zip` (1,232,706 bytes; SHA-256 `fe77c77469304396fe814b15e50eda36e32816a0e0322ccba956ebb55cf44449`). The report says the ZIP was not modified and no raw outputs were uploaded to GitHub. It references companion file-manifest CSV/JSON, duplicate map and execution register; these were not attached to this PM conversation and must accompany the QC handoff with the private ZIP.

Full PM interpretation: [POST_ARCHIVE_INTAKE_PM_ASSESSMENT_2026-12-27.md](ASSESSMENTS/POST_ARCHIVE_INTAKE_PM_ASSESSMENT_2026-12-27.md).

### Findings that change or strengthen the earlier preliminary assessment

- Archive inventory: 299 files, 146 parseable JSON files. The 36 non-empty duplicate-content groups are triple copies of the 18 matched-pilot JSON/TXT records; they are archive mirrors, not additional repetitions.
- December 25 matched pilot: 18 planned cells, 12 completed and six failed; 24 actual dispatched stage generations against 51 planned. All cells had one replication. P0/P1/P2 are settings conditions, not independent repetitions. The 80-run nightly plan is not evidence of 80 executed jobs.
- TaskScale/SequentialDrift: four Phi preset labels collapsed to the same effective recorded sampler configuration/profile and byte-identical matching outputs. Scene hashes changed between earlier/later attempts while the qualification key did not bind scene identity/hash. Do not treat the labels as independent sampler tests or pool runs across scene versions without recovering source scenes.
- Pipelines: the intake reconstructs model identities from stage request/response evidence and documents heterogeneous multi-model chains. This refines the earlier user-reported same-model observation: do not characterize it as a blanket pipeline-engine defect. QC must distinguish separate single-model campaign jobs, multi-stage single-model pipelines and stage-specific heterogeneous pipelines, then identify the exact target workflow involved.
- Stage status: four stages marked Completed had response finish_reason=length; five failures were pre-dispatch. Stage status alone is not proof of completed generation.
- Qwen: 1.8.8 API smoke records were invalid/truncated; 1.8.9 technical API smoke passed. This is not semantic qualification or proof of menu accessibility/Qwen4 readiness.
- Thermal: this harness does not measure CPU temperature or GPU VRAM; the user's cooldown observation remains user-reported, not independently thermal-verified by this archive.
- Privacy: raw records contain prompts, outputs, paths, process/runtime details, machine metadata and private RPG continuity material. Keep raw archive/results private; the limited credential-pattern scan is not publication clearance.

The earlier Campaign Center parameter exception, execution-campaign manifest mismatch, Qwen-menu discoverability, Qwen4 preparation path and uploader SSL failure remain unresolved by this archive report.

### Updated handoff and authority

QC is next and owns the consolidated defect/evidence register. It should obtain the original ZIP and all companion artifacts, reconcile job/attempt/stage/generation counts, inspect effective request payloads, recover immutable TaskScale/SequentialDrift scene versions, and correlate pipeline stage identities to exact source definitions. Unknowns remain unknown.

UI/Design follows QC's initial evidence consolidation. Engineering is consulted only after UI/Design, using QC findings and design artifacts. Benchmark review remains evidence-focused; it does not authorize implementation or raw-data publication. The generator/evidence requirements in the intake report are candidate acceptance requirements for QC to assess, not approved product requirements.

**No scope, priority, design, implementation, state migration, runtime, model, inference, queue, benchmark, target-machine change or merge is authorized by this assessment.** The prior QC-first user direction remains controlling.

## PM coverage review — QC Source Recovery 01 and Design handoff (2026-12-27)

**Disposition: strong source-lineage package; not a complete consolidated QC assessment. Design discovery may begin now, with targeted QC evidence closure in parallel.** QC branch `qc-source-inventory-2026-12-27` was reviewed at head `ba8ef79851d81f71f87ef88b44eb02521e4a5e9c`. The QC folder contains the Source Recovery 01 handoff (blob `5f0eaa88dc346047124e6d5908cf10ad15e0e1a3`) and compact 241-row inventory (blob `fe24f0e9ad32e3aa9856350440b9443d3f3e6f11`). The inventory is targeted: 179 backup files, 52 current Config files and 10 current Launcher module files. It is not a full workspace inventory and does not include raw benchmark outputs/logs, top-level launcher/dispatcher sources or current Qwen35Inference menu/runner.

Full PM review: [QC_SOURCE_RECOVERY_01_PM_COVERAGE_REVIEW_2026-12-27.md](ASSESSMENTS/QC_SOURCE_RECOVERY_01_PM_COVERAGE_REVIEW_2026-12-27.md).

### Material corrections
- QC recovered earlier/later TaskScale and SequentialDrift scene files and reports that their parsed JSON is structurally identical; raw SHA-256 differences are LF/CRLF line endings only. This supersedes earlier wording that implied semantic scene changes. Preserve original byte hashes; use deterministic canonical/parsed content identity for semantic comparison.
- The four Phi preset labels are explicitly intended to share temperature=0.0. The source profile states they are conceptual prompt/role modes, not independently validated sampler recipes. Do not call this an established runner application defect or four sampler experiments.
- QC identified an installed Campaign Center caller/callee mismatch: the target wrapper SHA-256 `854277...` invokes `-OpenBenchmarkCampaign`; target PipelineRunner SHA-256 `60b554...` does not declare it and exposes `-CampaignOnly`. This is a target source-lineage/package-coherence issue; repository copies are not the same byte-identified pair. No patch is authorized.
- QC records the user's binding owner requirement: every benchmark execution path in the next release must enforce a temporary 80% Windows maximum processor-performance ceiling, preserving stricter existing caps and safely journaling, verifying, restoring and recording exact AC/DC values. The reviewed helper's `Write-LocalAIJsonAtomically` dependency still needs source/load/reachability proof in every execution host; static review is not target runtime validation.

### Coverage and next route
The QC work is useful but does not yet constitute a full master QC close-out. Execution Campaign state/manifest recovery, exact current launcher/dispatcher and Qwen35Inference menu source, Qwen menu discoverability, historical run reconciliation, helper dependency reachability and uploader SSL remain open or incomplete. The QC branch did not yet contain a consolidated master defect/evidence register.

**PM recommendation:** onboard UI/Design now for bounded discovery, information architecture and user workflows. Do not freeze final interaction/implementation specifications until QC provides the targeted missing source/state evidence and reconciles the master defect register. QC retains buglist/evidence ownership and performs only the narrow evidence delta, not another broad scan. Engineering is consulted after UI/Design, on the reconciled QC register and reviewed design artifacts.

No implementation, target operation, state migration, runtime/model preparation, queue release, benchmark execution, promotion, merge or workstation setting change is authorized by this review.

## PM decision — comprehensive product goal-line and department assignments (2026-12-27)

**This checkpoint supersedes the previous coverage review's interim list of missing QC evidence.** QC has since published its consolidated register and final Targeted Follow-up 02 assessment. Source Recovery 01 and Follow-up 02 were intentionally distinct targeted collections, not a failed full-workspace scan. The user confirms Source Recovery 01 was deliberately selected; no recursive inventory was requested then. No broad repeat scan is required.

Full controlling decision and assignments: [PM_DECISION_COMPREHENSIVE_GOAL_LINE_AND_DEPARTMENT_ASSIGNMENTS_2026-12-27.md](ASSESSMENTS/PM_DECISION_COMPREHENSIVE_GOAL_LINE_AND_DEPARTMENT_ASSIGNMENTS_2026-12-27.md).

### Live QC evidence reconciliation

QC branch `qc-source-inventory-2026-12-27` head `f320259a57beeb2d039e9f1f72d3269dc83362fc`; PR #17 open/unmerged. The branch now contains `QC_MASTER_REGISTER.md`, `QC_DESIGN_REVIEW_INPUT_2026-12-27.md`, Source Recovery 01, and the final Targeted Follow-up 02 assessment. Key changes since the previous PM coverage review:
- Follow-up 02 captured 26 source files and two state files through fixed paths; three stale requested paths were absent. It is not recursive.
- ExecutionCampaign state is tied to a historical manifest/runner snapshot; the fail-closed comparison is protective. Original state has 72 prepared jobs and must remain preserved pending an explicit archive/migration/reinitialization decision.
- Active ExecutionCampaignEngine explicitly loads and checks StandaloneBenchmarkUtilities and the atomic JSON writer before TemporaryProcessorCeiling; QC-03 is resolved for the active collected source. The older backup caused the earlier false alarm.
- Actual target Qwen35Inference v0.2.10 has distinct Qwen3.6 and Qwen4 lifecycle routes. Preferred Qwen4 first-feasibility route is RustingStrata 1.8.9 Vulkan; PolyStrata is a separate AMD HIP comparison path. Target qualification remains unproven.
- Three absent Follow-up 02 requested paths are stale module/path assumptions or an obsolete optional file, not established runtime defects.
- The exact installed Campaign Center/PipelineRunner pair remains a real local caller/callee mismatch. The current repository branch has a different compatible contract.
- Scene and Phi preset corrections remain as previously recorded: LF/CRLF does not imply semantic scene drift; the four Phi labels intentionally share temperature 0.0 and are not four sampler experiments.

### Owner requirement ratification — processor ceiling

**Ratified:** every benchmark execution path must centrally enforce a temporary owner-configurable Windows maximum processor-performance percentage, with initial default 80%. This is mandatory for benchmark work only; it is not a universal CPU cap on ordinary chat/RPG inference.

AC and DC are handled independently: applied value for each side is no higher than both the configured request and that side's original value. Journal exact scheme and original values before writing; verify apply before inference; restore independently; compare each current value with the value LocalAI applied before restoring; never overwrite external changes; retain and expose unresolved recovery conflict. Failure to acquire/apply/verify blocks inference; failure to restore remains visible and blocks later benchmark execution until recovered. Freeze the selected percentage/policy version per campaign. The allowed editable range and treatment of 100% remain to be designed; the current helper validates 20–99 and must not be assumed to support 100.

### Product and release direction

- Design defines the complete intended LocalAI product, not a cleaned-up legacy launcher.
- Full controller and session-memory architecture are end-state destinations; first usable release stays constrained to fixed workflows and deterministic campaign generation.
- The complete product, first usable release and verified current implementation remain three separate views.
- Benchmark execution must go through one supported central benchmark boundary; all interfaces, runs, pipelines, retries and resumes converge there.
- Planned job, unique attempt, immutable campaign manifest and append-only actual execution evidence are separate identities.
- Memory design must distinguish recorded statements/events from validated/committed state. Session-end RPG checkpoint means the final round of the user's playing session for the day, independent of fictional in-world day and configurable round checkpoints; it must not be inferred from the computer clock or dialogue.
- Functional disposition and roadmap status are separate classification dimensions.
- Product-wide resource safety does not extend the benchmark processor cap to routine assistant/RPG inference.
- Current departmental separation informs design principles, but departments are not a mandatory first-release product feature. The book/simulation purpose remains a philosophical hypothesis/future possibility, not evidence of the core product purpose.

### Department assignments

- **QC:** keep the master evidence register; correct stale provenance language and QC-11 status; incorporate the processor-policy ratification, session-end distinction, benchmark-only scope, two-axis capability map and organizational-principle distinction. No broad new scan. Update PR #17 description so it no longer says PM has not been informed.
- **Design:** produce Comprehensive Product Goal-Line and System Design v0.1 for the complete product and constrained first release, with stable requirement IDs, authority classifications, acceptance criteria, evidence traceability and explicit unresolved decisions. Submit to PM; no implementation-ready handoff to Engineering until PM accepts it.
- **Engineering:** onboard now for read-only orientation only. It may flag blocking factual/feasibility contradictions but may not set architecture, re-scope the product, implement, run target operations or issue work orders before PM goal-line acceptance. After acceptance, PM assigns technical architecture and bounded implementation work.
- **PM:** review and accept/revise the goal-line, resolve release scope and any deferred owner decisions, then issue the Engineering architecture order. The stale state remains preserved in the meantime.

**Current authorization:** QC documentation correction, Design synthesis and Engineering orientation only. No implementation, target operation, state migration, runtime/model prep, inference, benchmark/queue, promotion, merge or workstation setting change is authorized.

### PM handoff publication — 2026-12-27

The department assignments and correction requests have been posted to the project tracking records:
- [Issue #5 comment 8128645874](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8128645874): controlling PM order for QC documentation correction, Design goal-line and Engineering orientation-only onboarding.
- [PR #17 comment 8128646443](https://github.com/ianbencher-hash/localai/pull/17#issuecomment-8128646443): QC-specific corrections for the stale provenance statement, ratified processor policy and memory/capability clarifications.

Both are handoff/authorization records. PR #17 remains open and unmerged; no target or implementation work is authorized.


## PM decision — goal-line accepted; Engineering architecture authorized (2026-12-27)

**Controlling decision:** [PM_ACCEPTANCE_COMPREHENSIVE_GOAL_LINE_AND_ENGINEERING_ARCHITECTURE_ORDER_2026-12-27.md](ASSESSMENTS/PM_ACCEPTANCE_COMPREHENSIVE_GOAL_LINE_AND_ENGINEERING_ARCHITECTURE_ORDER_2026-12-27.md), Document ID `PM-DECISION-2026-12-27-03`, accepted and fetched back at blob `993247c0b459ace0da12f5ef7235c27a2040b95e`.

**Accepted Design source:** `LocalAI_Comprehensive_Product_Goal_Line_and_System_Design_v0.1.md`, Document ID `LOCALAI-PRODUCT-GOALLINE-001`, v0.1.0, 1,250 lines, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`. The exact submitted Library artifact was reviewed. Design has not yet committed it to GitHub; acceptance applies to this exact hash.

**Decision:** PM accepts v0.1 as the controlling product goal-line and requirements baseline for architecture. This is not acceptance of implementation architecture or authorization to implement. The R1 boundary remains the clean five-workspace shell, direct model access, fixed workflows, deterministic seeded campaign generator/runner, single benchmark execution boundary, benchmark-only processor policy, and inspectable evidence/recovery. Full adaptive controller, full four-level memory, complete RPG and optional integrations remain later destinations.

**Engineering:** Orientation-only restriction is lifted. Engineering may begin the architecture assignment immediately. It is authorized to inspect specific repository sources and project records, design component/service contracts and data schemas, prepare architecture/decision/test/dependency documentation, normalize the capability crosswalk, and propose bounded implementation packages. Architecture-only; documentation branch/draft PR allowed. No code, config, installer, runtime, target, inference, benchmark or merge operations. See the controlling decision §§7–9 for complete deliverables and boundaries.

**Focused architecture follow-ups:**
- Normalize every capability roadmap row to exactly one allowed status; move stage nuance to rationale or split genuinely compound capabilities.
- Produce capability ↔ requirement ↔ component ↔ current source/evidence ↔ QC test/acceptance crosswalk. Unknowns remain explicitly unknown; no broad recursive audit.
- Review processor-policy lock and baseline-read ordering for time-of-check/time-of-use safety. Preserve journal-before-writes, independent AC/DC, verification, compare-before-restore and fail-closed recovery.
- OPEN-01 remains unresolved: Design's 20–100% inclusive input range and 100% semantics are recommendations, not ratified policy. Existing helper validates 20–99%.
- Preserve other OPEN-02 through OPEN-14 decisions for owner/PM resolution; Engineering recommends, not ratifies.

**QC completion verified:** QC Master Register blob `a8b9ac30d9f5397688b6c20ee8f96eb5b0d35fee`; QC Design Review Input blob `7ac190d507c40dac29eb854ffc9eee7c7bdacb65`; PR #17 open, non-draft, unmerged at head `b24c7dc16051b97dfac7705907ebb682f4c74058`. Its updated description corrects targeted-collection provenance, processor policy, RPG session-end semantics, capability axes and Qwen menu count. No broad scan is requested.

**Still prohibited:** implementation/source edits; workstation/target operations; change to power settings; ExecutionCampaign state reset/migration (preserve existing 72-job Prepared state); runtime/model acquisition or preparation; inference/qualification/promotion; benchmark/queue execution; changes to `E:\\RAG`; PR merge or release. Qwen4 remains unqualified. All require a separate controlling order.

Next gate: Engineering submits architecture-only package; PM reviews; QC independently checks traceability and testability; PM then issues separate bounded implementation orders. Executioner remains the implementation executor for those orders.


## PM assessment — Adaptive Context Memory Management proposal (2026-12-27)

A Design proposal was received for **Adaptive Context Memory Management**: selectively retrieve, prioritize, distill and materialize persistent memory into an active model request using task relevance, information authority, exact token budgets and model/runtime resource availability, while keeping runtime caching separate and preserving provenance in execution evidence.

**PM disposition:** include this proposal in Engineering's current architecture input immediately, before shared service contracts are frozen. It is accepted for architecture evaluation only, as a proposed shared end-state capability. It is **not** yet an accepted implementation requirement and does not expand R1 or authorize implementation.

Assessment: the proposal is consistent with accepted Design v0.1 and makes an important relationship explicit. v0.1 already defines Level 0–3 source-preserving memory, active context assembly, exact prompt budgeting, model/runtime/resource services, controller policy and execution evidence. The new contribution is the explicit adaptive policy joining those components and the formal separation of persistent source memory, per-request context selection/assembly and disposable runtime caches.

Controlling supplementary assessment: [PM_ASSESSMENT_ADAPTIVE_CONTEXT_MEMORY_MANAGEMENT_2026-12-27.md](ASSESSMENTS/PM_ASSESSMENT_ADAPTIVE_CONTEXT_MEMORY_MANAGEMENT_2026-12-27.md), Document ID `PM-ARCH-INPUT-2026-12-27-01`, fetched back at blob `69683cfe4a6a5e36aec1b2eefd3b4887d5b04306`.

Engineering is directed to map the proposal against the accepted baseline; define boundaries between persistent memory/source authority, context assembly, runtime caches, resource inputs and controller policy; preserve independent authority and relevance dimensions; pin mandatory user obligations; enforce exact request budgets and visible overflow; preserve packet/source provenance; keep caches disposable and non-authoritative; and identify a small deterministic R1-compatible foundation without expanding R1 automatically. Full adaptive resource-aware selection is a later-stage destination. Engineering may recommend but not ratify privacy, retention, adaptive activation or cache policies.

The accepted Design v0.1 artifact remains unchanged. No Design resubmission is required for this proposal. This is part of the already-authorized architecture-only Engineering assignment. Implementation, target memory migration, runtime/cache experiments, inference and benchmarks remain prohibited absent separate orders.

## PM decision — formal qualification classification and processor-policy concurrency (2026-12-27)

**Controlling decision:** [PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md](ASSESSMENTS/PM_DECISION_QUALIFICATION_CLASSIFICATION_AND_PROCESSOR_CONCURRENCY_2026-12-27.md), Document ID `PM-DECISION-2026-12-27-04`, verified blob `445725d8160967e92b8da7d8d9c1ea7d83a2ec9e`.

### Engineering report reviewed

Engineering's rolling slate is `LOCALAI-ENG-SLATE-001`, branch `engineering-architecture-slate-2026-12-27`, observed head `610f964efe50ce44ea3724d50ac9c24a18b84523`, document blob `f1fa271365180a4b2fcf562f9eedc5029fb38f68`. It is an Engineering-owned working architecture record, not an accepted architecture specification or authorization.

The report identifies:
- one benchmark-policy bypass risk across StandaloneBenchmarks and ExecutionCampaign routes;
- TaskScaleDrift model-generation qualification routes that currently do not acquire the mandatory benchmark processor ceiling;
- a per-workspace lock/journal design that cannot serialize independent LocalAI roots on one host;
- restoration logic that stops on one externally changed AC/DC side before attempting restoration of the unaffected side;
- readiness status conflation risk in the capability facade;
- incomplete atomic capability/requirement/source/evidence/QC-acceptance crosswalk and roadmap normalization.

The inspected helper `LocalAI/Launcher/Engine/Compute/TemporaryProcessorCeiling.ps1` is blob `351415dc2074b4e32caf4adae11b3fb8fc0c48c2` on `main`. Its ordinary same-workspace transaction ordering is sound: acquire lock before final baseline reads, persist journal before setting writes, and verify application. Its current lock and journal paths are derived from `WorkspaceRoot`, so separate roots do not share the same lease or recovery discovery. The helper's restoration behavior requires an independently tested per-side correction.

### PM decisions

- Formal TaskScale, Sequential RPG Drift, refusal-calibration and other qualification runs that generate model output for qualification evidence are benchmark-class and must use the Mandatory Benchmark Execution Boundary.
- Ordinary interactive direct chat/RPG and deterministic synthetic no-inference fixtures remain outside benchmark-only processor policy.
- A formal smoke/pilot used to satisfy a technical or semantic qualification gate is benchmark-class even when small.
- Supported concurrency is one LocalAI generation operation and at most one active processor-policy lease per physical Windows host, across workspace roots, processes and interactive sessions. No LocalAI generation may overlap a held benchmark lease.
- Windows power API scope is current-user: the transaction must bind to machine and Windows user SID; only the originating principal may restore its own settings. Other-SID discovery of an unresolved lease blocks new LocalAI work; it must not silently take over restoration.
- Keep lock-before-baseline and journal-before-write ordering. Restore AC/DC independently, compare-before-restore, preserve unresolved per-side journals, and fail closed across all roots.
- Split the next candidate into P6-A Shared Processor Policy Coordinator / Transaction Hardening and P6-B Mandatory Benchmark Execution Boundary. P6-B depends on P6-A's implemented and independently verified coordinator contract. Neither package is authorized for Executioner yet.

### Department follow-up

Engineering must complete the route inventory, capability crosswalk, one-status roadmap normalization, processor concurrency/recovery ADR and P6-A/P6-B package specifications. QC must independently challenge route completeness, fail-before-inference, cross-root/process/session race coverage, owner-SID mismatch, crash recovery, partial AC/DC restoration and append-only retry/resume evidence. Design must give focused feedback on the five-workspace facade and user-facing setup/blocked/deferred/manual-only/qualified status presentation.

**Authorization unchanged:** Engineering remains architecture-only. No code, PowerShell/BAT, configuration, installer or test-harness implementation; no target/workstation operation or power-setting change; no migration/reset; no inference, qualification or benchmark; no queue or RAG data change; no merge/release. The Prepared 72-job state remains untouched. OPEN-01 remains unresolved: 20–99 validation, 80% default, no 100% semantics.

## PM initial review — Engineering architecture package PR #18 (2026-12-28)

**Controlling review:** [PM_INITIAL_REVIEW_ENGINEERING_ARCHITECTURE_PR18_2026-12-28.md](ASSESSMENTS/PM_INITIAL_REVIEW_ENGINEERING_ARCHITECTURE_PR18_2026-12-28.md), Document ID `PM-REVIEW-2026-12-28-01`, verified blob `1a9f78773e39f528e0800c7b461fcb99b82232e5`.

### Exact PR/repository state

- PR #18 remains open, draft and unmerged.
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; current main still matches the base.
- Head: `engineering-architecture-slate-2026-12-27@f0155615410534980c1d70ddd609df7511bfb6c6`.
- Exactly five changed Markdown files; no source, code, configuration, installer or test-harness files. No PR review submissions or inline threads existed at the PM review checkpoint.
- Exact document blobs and changed paths are captured in the controlling review.

### PM verification and disposition

The package is **ACCEPTED FOR FOCUSED DESIGN AND INDEPENDENT QC REVIEW, NOT ACCEPTED AS FINAL ARCHITECTURE**. It materially completes the architecture deliverables: 46 unique capability IDs, 70 unique requirement IDs, one normalized roadmap status per capability; 16 benchmark/formal-qualification route families, six interactive and six no-generation families; nine generation-capable transport IDs; 25 Qwen35Inference action classifications; and proposed P6-A/P6-B suites of 24 and 29 tests.

PM independently verified that the PR #16 candidate tree at `83e9dcbe8155a8b91d1af60bc308428c88c38c61` is complete/non-truncated, contains 727 blobs and matches the stated 58 selected PowerShell/Python/batch source-file count. This verifies the bounded scan's file-count/path basis, not the accuracy of every source classification, dynamic invocation coverage or target state.

### Required Engineering corrections / clarifications

1. Normalize CAP-RPG-01 through CAP-RPG-04 to **Later release**, not Deferred: accepted Design places Dedicated RPG at Stage 3 and PM's accepted sequencing describes the complete RPG as a later RPG stage. Retain that they are outside R1. Reconcile the crosswalk and slate; do not modify Design v0.1.
2. Route Inventory §10.4 contains a stale statement that the Qwen35Inference action map is still outstanding, while §10.5 now supplies the completed 25-action map. Correct the stale statement.
3. P6-B must explicitly model process-launched model-inference benchmarks GT-08/GT-09 as boundary-controlled execution, not only HTTP exactRequest dispatch. Add observable process-start identity/evidence and negative assertions proving zero benchmark process starts when boundary/policy preconditions fail.
4. Keep Open WebUI external request admission as a hard integration gate. It must enter HGC or be prevented as an unsupported LocalAI product route with a supported alternative; QC must verify at the actual transport boundary.

### Department review

- Design is assigned focused review of five-workspace capability presentation, state/qualification clarity, “Other” vs proposed “Tools” label, Busy/Blocked behavior and Open WebUI's user-facing direct-chat path. “Other” remains the accepted display name pending PM decision.
- QC is assigned independent challenge of all crosswalk mappings, route completeness, GT-08/GT-09 process control, P6-A Mutex/ACL/PowerShell 5.1 feasibility, cross-root/session and SID recovery, fail-before-inference, Open WebUI boundary, independent AC/DC restoration and attempt lineage.
- Engineering remains responsible for the narrow document corrections and clear evidence provenance.

### Unchanged prohibitions

No Executioner implementation order is issued. No source implementation, target/workstation operation, power-setting change, state migration/reset, model/runtime preparation, inference, qualification, benchmark/queue execution, RAG change, E:\RAG modification, PR merge or release is authorized. The 72-job Prepared campaign remains untouched. Qwen4 remains unqualified. OPEN-01 remains 20–99 / default 80%, with no 100% semantics.


## PM operating assessment — order-management capacity (2026-12-28)

**Status: preliminary recommendation only; no new role appointed and no execution authorization issued.**

The current multi-department architecture workload has exposed an order-management/control-plane risk, not simply a shortage of engineering or QC effort. The PM workload now spans priority and scope decisions, cross-department sequencing, dependency and revision control, evidence intake, authorization gates, and maintenance of the controlling continuity record. As Engineering, Design and QC work concurrently, informal tracking increases the risk of stale-revision review, dependency inversion, incomplete handoffs, duplicate or conflicting orders, and premature release to Executioner.

**Recommended next organizational addition: a dedicated Order Manager (OM).** PM retains authority for product judgement, priority, scope, decisions, acceptance and authorization. OM would own the operational order register and workflow control: unique order IDs, owner and exact source/head pins, sequencing and dependency graph, state transitions, due/blocked/awaiting-review tracking, delivery receipts, cross-department conflict detection, change-impact notices, and a mandatory completeness check before any package is presented to PM for Executioner authorization. OM may identify defects and hold an incomplete package for correction, but cannot approve architecture, waive QC, change scope, or authorize Executioner.

**QC remains independent and reports findings to PM.** QC should not be placed under OM or made responsible for validating the same operational completeness that OM checks. QC owns independent evidence challenge, traceability and acceptance-test scrutiny. No additional QC hire is recommended yet; first observe whether the current independent QC review workload, rather than coordination overhead, becomes the next sustained bottleneck.

**Proposed responsibility flow:** PM decision/authorization → OM order control and departmental dispatch/receipt tracking → department execution; QC independently reviews evidence and reports to PM; Executioner receives only an exact, complete package with explicit PM authorization. OM should maintain a single canonical order ledger and link—not duplicate—the existing PM_STATE, departmental state records, GitHub issues/PRs and exact immutable source references.

This is a recommendation for discussion, not a reorganization order. No new OM chat/agent has been appointed, no departmental mandate has changed, no new work order has been issued, and all prior restrictions remain in force. In particular, no Executioner implementation order is authorized by this assessment.


## PM decision — Design/QC review reconciliation and R1 admission UX (2026-12-28)

**Controlling decision:** [PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md](ASSESSMENTS/PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-05`, verified blob `eb5e5a7505bacc54c0fc6a71695554af272b8c31`.

### OM first review cycle — dispatched and delivered

The user reports that OM has been hired and onboarded. The first operational cycle is corroborated by live Issue #5 records:
- OM-ORD-001 Design review dispatch: comment 8133382108; exact pinned PR #18 head `f0155615410534980c1d70ddd609df7511bfb6c6`.
- OM-ORD-002 independent QC review dispatch: comment 8133382555; same exact pinned head.
- Design completed and posted its review at PR #18 comment 8133552268 and delivery comment 8133552705.
- QC completed and posted its independent return-for-correction disposition at PR #18 comment 8133575669 and Issue #5 comment 8133576117.
- QC review artifact: branch `qc-source-inventory-2026-12-27`, `QC_ENGINEERING_ARCHITECTURE_REVIEW_2026-12-28.md`, blob `18a0dd6f3f1ab288c3144efa4a8b78dcd5c6602d`.

PM independently re-fetched PR #18 after both reviews. It remains open, draft and unmerged at the reviewed head `f0155615410534980c1d70ddd609df7511bfb6c6`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, with five changed files. Both departmental reviews therefore apply to the current PR revision; no delta review is needed for these completed reports.

### Departmental review synthesis

**PM disposition remains: return PR #18 for correction; not accepted as final architecture.** Design recommends preserving the five-workspace/shared-service model and independent capability-state dimensions; making Busy transient and distinct from durable Blocked; using a deterministic action-specific headline-state resolver; and retaining a supported direct-chat route without an HGC bypass. QC independently identified three blocking findings: 18 forward-only and 15 reverse-only capability/requirement mapping links; CAP-RPG-01..04 incorrectly normalized as Deferred; and missing first-class process-launch admission/evidence/zero-process-start tests for GT-08/GT-09. QC also identified the P6-A ACL/owner-thread test gap, the unproven Open WebUI request boundary, and stale Qwen35Inference mapping wording.

### PM decisions now ratified

- Retain five workspaces and all separate capability-state dimensions.
- Approve **Tools** as the visible R1 label for stable workspace identity **Other**. This is a display alias only; accepted Design v0.1 remains unchanged.
- Ratify **fail-fast Busy** for R1; no hidden queue or automatic retry. Preserve unadmitted text and require explicit retry after admission clears. Busy is distinct from durable Blocked recovery.
- Open WebUI direct chat is supported only if every actual generation path passes HGC or equivalent verified admission. Until proof exists, do not describe its direct-runtime path as supported/qualified; prevent unsupported bypass and preserve AI Assistant direct single-model chat through common admission.
- Engineering must define the action-specific headline-state resolver and request identity/deduplication contract for timeout/reconnect so uncertain delivery cannot create duplicate generation.

### Engineering correction requirements and gates

The controlling decision requires Engineering's documentation-only correction of:
1. ARCH-01: reconcile both mapping directions against the accepted Design source, including explicit cross-cutting wildcard treatment, with reproducible set validation.
2. ARCH-02: move CAP-RPG-01..04 to Later release, outside R1; expected normalized counts 29 First release, 10 Later release, 5 Deferred, 2 Future possibility.
3. ARCH-03: define a first-class typed GT-08/GT-09 process-launch boundary, process-start/exit/evidence identity, and observable negative proof of zero starts on failed admission/policy/recovery prerequisites.
4. ARCH-04: specify ACL provisioning and verification for new versus existing Global Mutex/ProgramData objects, supported PS5.1/.NET API, owner-thread lifecycle and abandoned ownership handling. This remains a future P6-A acceptance gate.
5. ARCH-05: resolve Open WebUI's conditional supported path at architecture level and specify actual transport-boundary QC proof; documentation alone cannot pass the hard P6-B gate.
6. ARCH-06: correct stale Route Inventory §10.4 wording while preserving scan limitations.

Engineering must keep PR #18 draft and documentation-only. OM is to register/dispatch and track the correction assignment and exact-revision receipts. Design performs a scoped delta review of UX-affected sections after correction. QC performs an exact-head delta/affected-area review of ARCH-01..06. PM independently reviews all results.

### Authorization unchanged

No final architecture acceptance and no Executioner order. No code/configuration/installer/test-harness implementation; no target/workstation/power operation; no P6 target tests; no model/runtime prep or launch; no inference, qualification, benchmark or queue; no changes to the Prepared 72-job campaign or `E:\\RAG`; no merge or release. P6-A implementation must receive a separate PM order and independent verification before P6-B implementation. User-reported OM onboarding does not itself alter departmental authority.


### PM decision publication — 2026-12-28

The controlling PM decision and review disposition have been published:
- Decision artifact: `PM_DECISION_DEPARTMENTAL_REVIEWS_AND_R1_ADMISSION_UX_2026-12-28.md`, verified blob `eb5e5a7505bacc54c0fc6a71695554af272b8c31`.
- Issue #5 PM reconciliation/order record: [comment 8133614854](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133614854).
- PR #18 PM disposition: [comment 8133615341](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8133615341).
- PM_STATE and continuity index were both fetched back and verified after their corresponding updates.

The user reports that OM is hired and onboarded. PM now expects OM to register and operationally dispatch the bounded Engineering correction assignment as the next tracked order, pinning current PR #18 head `f0155615410534980c1d70ddd609df7511bfb6c6`, the controlling PM Decision 05 and the accepted Design baseline. OM must track the corrected submission and subsequent Design/QC review receipts. This expectation does not imply the OM dispatch has already occurred.

PR #18 remains open, draft and unmerged at the pinned head. No Executioner order has been issued.


## PM intake verification — corrected Engineering architecture PR #18 / OM-ORD-003 (2026-12-28)

**Status: Engineering correction submission received and structurally verified; awaiting OM's exact-revision pin and separate Design/QC delta-review dispatches. No final architecture acceptance.**

### Live PR and changed-file verification

Engineering's completion report is [Issue #5 comment 8133968643](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8133968643). PM independently re-fetched PR #18 and its changed-file list:
- State: open, draft and unmerged.
- Branch: `engineering-architecture-slate-2026-12-27`.
- Exact current head: `be212e8d5d3183755f76da70a6f77037dbafb50c`.
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, unchanged.
- Exactly five changed paths, all Markdown architecture/rolling-slate documents; no code, configuration, installer or test-harness files.
- Compare from prior reviewed head `f0155615410534980c1d70ddd609df7511bfb6c6` to corrected head is 10 commits ahead, 0 behind, with modifications confined to those same five paths.

Corrected document blobs fetched from the live Engineering branch:
- Crosswalk: `fdd77fca2a226c143161a19843e7ce65c099d6c5`.
- Route inventory: `9b6af7426f4e588f1a552e8a464f63d3c0a9dff8`.
- Host generation/processor-policy ADR: `2d5d3bde2d49555c451301c23679ffae53d641bd`.
- P6-A/P6-B specifications: `0bf1e9e27ba4996f3200d3dd12e0ab618c686030`.
- Engineering rolling slate: `b540b1d8068e30574da5547b438e1447379f2384`.

The PR description has been updated with the corrected scope, artifact blobs, verification summary and stop boundary. Engineering's previous OM-ORD-001/002 reports remain explicitly limited to the older head; they are not treated as review or acceptance of this corrected revision.

### PM independent structural checks performed on the corrected documents

**ARCH-01:** PM parsed the canonical tables in Crosswalk §§5–6 independently:
- 46 unique capability rows and 70 unique requirement rows.
- 159 unique forward direct capability/requirement pairs and 159 unique reverse pairs.
- Exact pair-set equality; no forward-only or reverse-only pairs in the corrected tables.
- All 65 product requirements other than four explicit cross-cutting overlays and the project-governance gate have at least one direct capability mapping.
- The accepted Design v0.1 source's GOV-002 row explicitly defines PM acceptance as a mandatory governance gate before Engineering architecture/implementation planning, supporting its treatment as governance rather than a product-capability pair. The crosswalk now separately lists GOV-001/GOV-003/GOV-004/NFR-005 as cross-cutting overlays and GOV-002 as the governance gate.
- Crosswalk §10.4 documents a reproducible parse/set-equality procedure and records its result. QC must independently re-run/challenge the procedure and the 18-forward/14-actual-reverse disputed-pair decisions against the accepted source; PM's structural check is not independent QC acceptance.

**ARCH-02:** PM independently confirmed CAP-RPG-01..04 are Later release and remain outside R1. Counts are 29 First release / 10 Later release / 5 Deferred / 2 Future possibility.

**ARCH-03/04:** The corrected P6 spec now includes the typed `DispatchBenchmarkProcess` boundary for GT-08/GT-09, executable/argument/workload/attempt identity, PolicyVerified-before-ProcessStart, process creation identity and separate actual-boundary `ProcessStartCount == 0` oracles; HTTP routes retain separate `GenerationDispatchCount == 0` oracles. P6-A describes Windows PowerShell 5.1/.NET Framework 4.8 Mutex new/create versus existing-open ACL verification, explicit ProgramData protections, same-thread ownership and abandoned-owner recovery. These are architecture and future test contracts only; no P6 tests or target behavior were run.

The P6 test package now enumerates **30 P6-A cases (P6A-T01..T30)** and **34 P6-B cases (P6B-T01..T34)**, expanded from the previously reviewed 24/29 sets. QC must review these full current lists, not carry forward its prior counts.

**ARCH-05/06 and PM UX contracts:** The corrected documents state that Open WebUI direct-runtime generation remains unsupported/unavailable as a protected LocalAI route until actual request-level HGC admission is proven or the unsupported route is prevented and QC verifies prevention; AI Assistant direct chat remains supported through common admission. Route Inventory §10.4 now says the 25-action Qwen35Inference map is complete in §10.5. The Tools/Other alias, action-specific state resolver, fail-fast Busy, prompt preservation, RequestId/AdmissionAttemptId/DispatchId and OutcomeUnknown semantics are recorded.

### Minor document-control observations for delta review

These do not change the scope or overturn the structural checks, but should be reconciled in the affected-area review:
- Engineering rolling slate §16.7 still describes its own corrected blob as “This correction-cycle commit; verify live blob after commit” although the final live blob is now known as `b540b1d8068e30574da5547b438e1447379f2384`.
- Engineering rolling slate §16.8 still says the five-document correction “must be verified” and Engineering “must publish” before OM pins it, although the current report and live PR show that submission has occurred. The stop-point should be updated to a completed-submission / awaiting-OM-review state.
- P6 specification currently places the appended §11 PM Decision contract before §10 Generation-transport baseline. Check/reorder the heading sequence for document consistency.
- The expanded current P6-A/P6-B test counts (30/34) should be reflected wherever those suite totals are summarized.

These are document-control/coherence checks, not evidence of implementation failure. QC owns the independent architecture/evidence verdict; Engineering owns any correction.

### Next control point and authorization

Engineering's OM-ORD-003 scope is complete from its side. OM must now pin the exact corrected revision above and separately dispatch:
- Design delta review: OM-TRACK-005, limited to PM-ratified workspace/state/Busy/retry/Open WebUI/Tools UX affected areas.
- Independent QC delta review: OM-TRACK-006, ARCH-01..ARCH-06, including the current 30/34 test contracts, exact mapping reconciliation, GT-08/09 process-start oracles, P6-A ACL/owner-thread feasibility and Open WebUI gate.

At this PM checkpoint, Engineering's report references OM-TRACK-005/006 but separate dispatch records/delivery receipts are not yet present in the fetched Issue #5 comments. Do not assume the reviews have started or silently transfer the earlier head's reviews. PM will reconcile both new exact-head reports before deciding architecture acceptance.

**Authorization remains unchanged:** PR #18 stays draft/open/unmerged. No implementation/source/PowerShell/BAT/configuration/installer/test-harness changes; no target tests or workstation/power operations; no runtime/model/process starts; no API/inference/qualification/benchmark/queue; no RAG/Prepared 72-job/ `E:\\RAG` changes; no merge, release or Executioner work. P6-A implementation still requires a separate PM order and independent verification before P6-B.


### PM intake publication — corrected PR #18 review routing

PM's corrected-revision intake verification and OM routing instruction are posted at [Issue #5 comment 8134046495](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8134046495). The comment records the exact corrected head/base/five blobs, PM structural checks, the 30/34 current P6 test-contract counts, minor Engineering rolling-slate/P6 heading coherence items, and the requirement for separate OM-TRACK-005/006 revision-pinned dispatches. It does not approve final architecture or authorize implementation.


## PM decision — PR #18 second delta review reconciliation and bounded correction order (2026-12-28)

**Controlling decision:** [PM_DECISION_PR18_ARCHITECTURE_DELTA_02_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md](ASSESSMENTS/PM_DECISION_PR18_ARCHITECTURE_DELTA_02_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-06`, verified blob `a077a5326556dccee28199abb454f912d27cd1d5`.

### Review evidence and exact revision

The OM-managed second delta reviews are complete:
- Design OM-ORD-004 / OM-TRACK-005: dispatch comment 8134145990; review delivery comment 8134322632; PR notice 8134323094.
- QC OM-ORD-005 / OM-TRACK-006: dispatch comment 8134146529; report comment 8134378424.
- QC full report `QC_ENGINEERING_ARCHITECTURE_DELTA_REVIEW_2026-12-28.md`, branch `qc-source-inventory-2026-12-27`, blob `1a87023a90fc53eb7e0c13ed49613fefa0931a14`.

Both reviewed the exact PR #18 head `be212e8d5d3183755f76da70a6f77037dbafb50c`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, and the same five corrected blobs. PR #18 recheck: open, draft and unmerged at that head with five Markdown files.

### PM disposition

Design's report is accepted as a focused UX/product review: Tools/Other and five-workspace decisions stand; clarify two-stage eligibility before Busy, explicit retry versus replay identity, visible OutcomeUnknown instructions, and a user-facing Open WebUI-to-AI-Assistant fallback.

QC's independent report is accepted as a source-document/test-contract challenge:
- ARCH-01 traceability PASS.
- ARCH-02 roadmap PASS.
- ARCH-03 materially corrected, with factory ownership, complete negative classes and abrupt owner-death/active-child test conditions remaining.
- ARCH-04 PARTIAL.
- ARCH-05 conditional unsupported-route safeguard passes as architecture, but actual HGC mediation/effective prevention remains a hard future P6-B gate.
- ARCH-06 Qwen action map PASS.
- The 30 P6-A / 34 P6-B tests are broad proposed contracts but incomplete against request lifecycle, Mutex exception/open path, owner-enrollment integrity, ProcessFactory ownership, child-owner-crash and T19 alternative route tests. None was executed.

### OM-ORD-006 next bounded correction

PM Decision 06 authorizes a new **documentation and proposed-test-contract correction only** on the five existing PR #18 Markdown paths, with OM to register and dispatch **OM-ORD-006** against the exact pinned head/base/blob identities and obtain Engineering receipt before edits.

Required scope:
1. Two-stage requested-action eligibility before host admission Busy; preserve qualification scope detail.
2. Idempotent replay of same RequestId + AdmissionAttemptId versus explicit Retry with a new AdmissionAttemptId under same RequestId/payload; distinct Busy and OutcomeUnknown user presentation.
3. Open WebUI external app availability distinguished from unsupported protected LocalAI route; explicit Open AI Assistant fallback.
4. Deterministic Mutex create/open branches, including secured-constructor UnauthorizedAccessException -> limited-rights OpenExisting path, fail-closed handling and protected owner-enrollment record integrity.
5. HGC/P6-owned ProcessFactory, no arbitrary caller delegate; complete GT-08/09 negative classes; abrupt coordinator-owner death while child inference remains active.
6. P6B-T19 two alternative oracles (actual Open WebUI request admission or effective prevention plus AI Assistant HGC route); dedicated PM05 Busy/RequestId/AdmissionAttemptId/DispatchId/OutcomeUnknown test coverage; expanded P6A-T25/T26/T29 and P6B-T31/T33/T34 as specified.
7. Slate §16.7 non-self-referential blob note (exact SHA stays external); §16.8 completed-handoff language; P6 §10 before §11; consistent test totals.

After Engineering delivery, OM must pin the new exact head and dispatch a QC delta review plus narrow Design UX confirmation. PM retains final architecture acceptance.

### Publication and tracking

- PM decision artifact posted and fetched back: blob `a077a5326556dccee28199abb454f912d27cd1d5`.
- Issue #5 PM decision/order-direction comment: [8134414623](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8134414623).
- PR #18 PM disposition comment: [8134415143](https://github.com/ianbencher-hash/localai/pull/18#issuecomment-8134415143).
- OM's OM-ORD-006 dispatch has not yet been observed at this checkpoint; do not describe it as dispatched until live issue evidence exists.

### Authorization remains closed to implementation

PR #18 remains draft/open/unmerged. No implementation/source/PowerShell/BAT/configuration/installer/test-harness changes or execution; no P6 test execution; no target/workstation, ProgramData/Mutex or power operation; no model/runtime/process start; no API/inference/qualification/benchmark/queue/campaign; no RAG/Prepared 72-job/`E:\RAG` change; no state migration/reset, merge/release or Executioner work. P6-A needs a separate PM implementation order and independent verification before P6-B. Open WebUI actual-boundary proof/prevention remains a hard future gate.


## PM decision — PR #18 architecture delta review 03 and bounded correction order (2026-12-28)

**Controlling PM decision:** [PM_DECISION_PR18_ARCHITECTURE_DELTA_03_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md](ASSESSMENTS/PM_DECISION_PR18_ARCHITECTURE_DELTA_03_AND_DOCUMENTATION_CORRECTION_ORDER_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-07`, verified blob `6bb0c01fa3049840eaddd085b118f626125248fc`, commit `8b33a091baec520960f9f30c432eab1fb17d4920`.

### Review reconciliation and exact candidate

- Design OM-ORD-007 / OM-TRACK-008: confirmed all four scoped PM06 UX corrections on PR #18. Issue #5 comment 8135371434; PR notice 8135371906.
- QC OM-ORD-008 / OM-TRACK-009: report QC-ENG-ARCH-003, disposition PARTIAL, Issue #5 comment 8135458191. Full report branch `qc-source-inventory-2026-12-27`, blob `93df78cd566438b8323b5ab51cecdaae75620805`.
- PM independently re-fetched PR #18 and changed paths. Current exact reviewed head `036816e2ca1b0b208aacc3e13b7316ef8915d175`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, open/draft/unmerged, exactly five Markdown files. All five blobs match OM-ORD-007/008: crosswalk `ec383434e455b9a65a837b6d211186fb3fd87d17`; route inventory `5f417089d32af1464784c18a972791250aa5f732`; host-generation ADR `25f09190b0cc05ec1389066460a10c708003334d`; P6 spec `7078887a044770e466bb3dcdb2c0f27bcdedb048`; rolling slate `940e5e994aae54750a10c16483a97756de1af088`.

### PM disposition

Design's scoped UX confirmation is accepted as complete. QC's PARTIAL result is accepted: intrinsic eligibility-before-Busy, user-facing request contracts and Open WebUI fallback pass at the document-contract level; test coverage is incomplete for Stage 1 precedence, repeated Busy/retry identities and authoritative no-handoff proof. T19's two alternatives remain proposed and unexecuted, with actual boundary mediation/effective prevention a hard future P6-B gate. P6-A owner enrollment/Mutex remains incomplete pending an exact principal/object/rights matrix and an integrity-key custody proposal. P6-B process creation must make suspended launch mandatory on the declared Windows PowerShell 5.1/.NET Framework 4.8 host. T36 needs discrete owner-death crash points and complete terminal evidence. Slate §§16.8/17.7 need stale handoff wording corrected. Regression counts remain 46/70, 159/159, zero unmapped direct product requirements, 29/10/5/2 roadmap, RPG Later release/outside R1, 25 Qwen35Inference options. Current P6 inventory is 31 P6-A + 44 P6-B = 75 proposed tests, zero executed.

### OM-ORD-009 direction

PM Decision 07 directs OM to register and dispatch OM-ORD-009 for one coherent documentation/proposed-test-contract correction on the same five PR #18 paths and exact pins above. Starting revision must be re-fetched immediately before dispatch; Engineering receipt is required before edits. Required corrections:
1. Specify native `CreateProcessW(CREATE_SUSPENDED)` only, with job assignment, membership verification, durable ProcessStartedInJob and ResumeThread in that order; prohibit unsuspended Process.Start fallback and fail closed.
2. Expand T36 with crash injection after launch intent, after suspended creation, after job assignment, after durable in-job recording, after resume while active, and after child exit before terminal evidence; assert exact child reconciliation and InterruptedOwnerDeath/exit/output/policy evidence.
3. Expand T37/T38 for repeated Busy → explicit Retry cycles with unique AdmissionAttemptIds under stable RequestId/payload hash; define T43's authoritative actual-boundary no-handoff proof and DispatchId/counter relationship.
4. Add P6B-T45 for Stage 1 ineligibility precedence while HGC is occupied; intended inventory becomes 31 P6-A + 45 P6-B = 76 unique/consecutive proposed tests.
5. Enumerate exact principal × protected-object × rights/inheritance/owner matrix; provide a concrete integrity/key-custody proposal for QC/PM review. Final custody/rotation approval remains prerequisite to P6-A implementation authorization.
6. Mark slate §16.8 historical; update §17.7 current OM/review handoff status and reconcile 31/45/76 totals.

After Engineering submits and OM pins the new revision, QC performs a new exact-head delta review. Design review is not repeated unless user-facing contracts change. PM retains final architecture acceptance. PR #18 stays open, draft and unmerged.

**Publication:** PM Decision 07 file fetched back and verified at blob `6bb0c01fa3049840eaddd085b118f626125248fc`. The current PM_STATE and continuity index are being updated to reference it.

**OM status at this checkpoint:** OM-ORD-009 has been directed, but a formal dispatch comment and Engineering receipt have not yet been observed. Do not state that OM-ORD-009 is dispatched until live Issue #5 evidence confirms it.

### Authorization remains closed to implementation

Documentation and proposed-test-contract corrections only on the five existing Markdown files. No source/code, PowerShell/BAT, configuration, installer, launcher or harness implementation; no P6 test execution; no ProgramData/Mutex or key/certificate provisioning; no target process/runtime/model/API/inference; no power-setting operations; no qualification, benchmark, campaign or queue activity; no prepared 72-job campaign or RAG/`E:\RAG` changes; no state migration/reset, merge, release or Executioner work. P6-A implementation requires a separate PM order and independent verification before P6-B. Open WebUI actual-boundary proof/prevention remains a hard future P6-B gate.


## PM Decision — targeted Design assessment of Job Object owner-death recovery (2026-12-28)

**Controlling decision:** [PM_DECISION_PR18_JOB_OBJECT_OWNER_DEATH_DESIGN_REVIEW_2026-12-28.md](ASSESSMENTS/PM_DECISION_PR18_JOB_OBJECT_OWNER_DEATH_DESIGN_REVIEW_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-08`, verified blob `63a52eaeba63b35b6e5bdd0b4a04b936473f99db`.

### Basis and PM determination

QC-ENG-ARCH-004 / OM-ORD-010 remains PARTIAL (Issue #5 comment 8136332060; full report branch `qc-source-inventory-2026-12-27`, blob `fe66dc52b1d294bc76effd324419afba817f8d70`). Its T36 finding identifies an inconsistency between sole-owner Job Object handle + `KILL_ON_JOB_CLOSE` and the next coordinator's expected ability to inspect/reconcile the Job Object after owner death. Last-handle close under that flag terminates associated processes and destroys the Job Object. A later coordinator cannot inspect that destroyed object, and automatic kill is not by itself durable exit evidence. Explicit termination of a uniquely identified child is a separate recovery action and should be treated as a last-resort cleanup step, not as normal proof of recovery.

PM directs a bounded Design assessment before any further Engineering correction on this topic.

### Exact target and records

PR #18 was independently re-fetched: open/draft/unmerged at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, exactly five Markdown paths. Blobs: ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`; Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`; P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`; Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`; Rolling Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.

Design's prior OM-ORD-007 report (8135371434) concerned earlier UX corrections at head `036816e2ca1b0b208aacc3e13b7316ef8915d175); it is not a review of this later technical owner-death question. OM-ORD-011 handoff-format assessment is at Issue #5 comment 8136088184.

### OM-ORD-012 direction

OM is directed to register and dispatch OM-ORD-012 to Design. Design must compare:
1. a long-lived trusted recovery steward/supervisor retaining Job Object and exact process handles across coordinator failure;
2. sole-owner kill-on-close plus an independent exact-child exit/reconciliation evidence path after Job Object destruction;
3. any viable alternative.

Design must recommend intended lifecycle and product behavior across coordinator/steward failure, child identity ambiguity, uncertain exit and recovery. It must clarify whether explicit termination is last-resort cleanup after graceful stop, not a normal recovery mechanism. It must not assert undocumented Windows API facts or edit Engineering docs. Engineering feasibility and QC technical validation remain separate gates.

PM Decision 08 published at Issue #5 comment 8136551974 and PR #18 notice 8136552471. Decision document was fetched back and verified at blob `63a52eaeba63b35b6e5bdd0b4a04b936473f99db`.

**OM status:** OM-ORD-012 is directed, not yet verified as dispatched; Design receipt is outstanding. Do not describe either as complete until live Issue #5 records confirm it.

### Authorization

Design assessment only. No Engineering source edit, implementation, test execution, target process operation, ProgramData/Mutex/ACL/key provisioning, power/runtime/model/API/inference, qualification/benchmark/queue/campaign/RAG, merge/release or Executioner work. PR #18 remains open, draft and unmerged. PM retains final architecture decision.


## PM decision — Host Process Steward R1 direction and Engineering feasibility gate (2026-12-28)

**Controlling PM decision:** [PM_DECISION_PR18_PROCESS_STEWARD_AND_QC_SECURITY_RECONCILIATION_2026-12-28.md](ASSESSMENTS/PM_DECISION_PR18_PROCESS_STEWARD_AND_QC_SECURITY_RECONCILIATION_2026-12-28.md), Document ID `PM-DECISION-2026-12-28-09`, verified blob `40dcd6e74f34fa14c640c7e43821e7b28da4188a`.

### Reconciled evidence

- QC-ENG-ARCH-004 / OM-ORD-010 is PARTIAL; full report branch `qc-source-inventory-2026-12-27`, blob `fe66dc52b1d294bc76effd324419afba817f8d70`, Issue #5 comment 8136332060.
- Design OM-ORD-012 received exact pins at Issue #5 comment 8136697673 and submitted its recommendation at comment 8136757191; PR notice 8136757686.
- Design recommends long-lived Host Process Steward (Model A) for R1, rejects sole-owner kill-on-close + undefined rediscovery (Model B), and presents independent witness (Model C) as a stronger but more complex optional future extension.
- PR #18 was re-fetched at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, open/draft/unmerged, exactly five Markdown paths. All five blobs re-fetched and verified: ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`; Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`; P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`; Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`; Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.

### PM decision

Model A is selected as the R1 product/system direction, subject to Engineering feasibility and a subsequent independent QC challenge. The steward must be the actual process-lifecycle authority from before child creation through exit observation and durable terminal evidence, surviving ordinary coordinator loss. Coordinators submit typed immutable workloads; they do not own Job Object lifetime or process-start authority.

Model B is rejected as a complete standalone R1 design. Model C (independent exit witness) is deferred, not required for R1. The accepted trade-off is that if the steward itself fails and exact child exit cannot be independently proven, the host remains `ChildStateUnknown/BlockedUnresolved`; no policy restore or new generation. Kill-on-close is emergency containment on steward/last-handle failure, not ordinary coordinator-failure handling or proof of exit. Explicit child termination remains last-resort cleanup after bounded graceful-stop/reconciliation and exact identity/containment proof. No PID/name-only targeting or silent retry.

### OM-ORD-013 direction — feasibility note only

PM directs OM to register/dispatch OM-ORD-013 to Engineering for a read-only feasibility note before any PR #18 source correction. Engineering must acknowledge exact pins and scope first. The note must cover:
1. Steward deployment identity, survival across coordinator loss, lifecycle, handle/job ownership, IPC and typed workload authority, startup/health/restart/shutdown.
2. Exact create/assign/verify/durable-record/resume sequence; output/exit evidence, graceful stop, last-resort termination and all unrecoverable crash windows.
3. Separation of process-supervision rights from same-SID AC/DC restoration, enrollment signing/rotation and journal-owner authority.
4. Behavior and fail-closed/manual-recovery hold if steward itself fails, including whether this is implementable without cross-SID override.
5. A realizable least-privilege provisioning solution for QC's SYSTEM-owner / non-SYSTEM service-creator contradiction.
6. A concrete anti-rollback/high-water/revocation design and CNG private-key object owner/DACL/provider/readback/no-export/test proposal.

Engineering reports directly to PM on Issue #5, per-area feasibility, exact pins, lifecycle/authority diagram, crash matrix, proposed negative test oracles and unresolved assumptions. No Engineering source edits or PR changes are authorized by OM-ORD-013.

After Engineering submits, OM pins the report and relevant source revision; QC performs a new independent challenge. Only after PM reviews Engineering and QC may a separate source-correction order be considered. Design is complete unless user-facing recovery semantics materially change.

**OM status:** PM directs OM-ORD-013, but formal dispatch and Engineering receipt have not yet been observed.

### Preserved gates and authorization

PM Decision 07's 31 P6-A / 45 P6-B / 76 proposed tests remain; QC-ENG-ARCH-004 accepted the process/request test contracts except T36's lifecycle recovery oracle. Open WebUI actual request-boundary mediation/effective prevention remains a hard future P6-B gate. The exact Mutex provisioning and key-custody corrections remain open. No final architecture acceptance.

No source edit, implementation, test/harness execution, target process operation, ProgramData/Mutex/ACL/key/certificate provisioning, power operation, API/inference, model/runtime, qualification/benchmark/queue/campaign, RAG corpus/index, merge/release or Executioner work. PR #18 remains open, draft and unmerged. See the controlling decision for the full stop boundary.


## PM intake — Engineering OM-ORD-013 Host Process Steward feasibility note (2026-12-28)

**PM intake review:** [PM_INTAKE_ENGINEERING_FEASIBILITY_OMORD013_2026-12-28.md](ASSESSMENTS/PM_INTAKE_ENGINEERING_FEASIBILITY_OMORD013_2026-12-28.md), Document ID `PM-REVIEW-2026-12-28-02`, verified blob `e0eaf7707fdfdeb4882c7c0558877268c4078442`.

Engineering delivered its read-only feasibility note at Issue #5 comment [8137499017](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137499017); OM-ORD-013 receipt was [8137052005](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8137052005). Overall disposition is PARTIAL. The note is a 61,743-character GitHub issue comment, not a separate report blob; use its immutable comment ID/URL as the exact note locator.

PR #18 was independently re-fetched: still open/draft/unmerged at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, exactly five Markdown files. All five source blobs re-fetched and match: ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`; Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`; P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`; Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`; Rolling Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.

**PM preliminary assessment:** Model A remains viable for ordinary HGC coordinator loss only if ProcessFactory/lifecycle authority moves to a separate long-lived Steward and child isolation, Session 0/GPU/storage compatibility and exit evidence are resolved. Steward failure remains BlockedUnresolved absent independent exact exit evidence. Model B rejected, Model C deferred. Windows Security 4688/4689 events are conditional OS evidence only, with PID reuse/event continuity/read access/audit-policy/privacy gates; they do not promote Model C. AppContainer/child token isolation and target Vulkan/GPU compatibility are primary unresolved feasibility gates. A conditional TPM NV counter/CNG design and SYSTEM-context bootstrap proposal are plausible but target-unverified; QC's original two security issues remain subject to challenge.

**Ctrl+C:** Model C does not remove Ctrl+C; a witness is passive observation, not cancellation. The Model A service boundary means a terminal Ctrl+C signal should not be assumed to reach a Session 0 service-owned child. Preserve Ctrl+C as a front-end shortcut translated into authenticated typed cancellation IPC to the Steward; it then invokes an adapter-specific graceful-stop contract. The report has no verified adapter shutdown method and its 15-second grace interval is only a candidate, not approved. QC is directed to challenge this missing cancellation contract. See the intake review for Microsoft references.

PM directs OM to pin the exact report comment/source revision and register/dispatch **OM-ORD-014** for an independent QC feasibility review. Required scope includes steward placement/identity/child isolation, service Session 0 and GPU/storage viability, create-to-Job assignment gap and JOB_LIST, exact audit-event pairing/continuity/read privileges/privacy, cancellation/Ctrl+C and adapter stop/descendants, same-SID restore, SYSTEM bootstrap, TPM rollback/high-water and CNG key object permissions. QC reports directly to PM with per-area PASS/PARTIAL/FAIL/NOT DEMONSTRATED and unexecuted test oracles. No source correction/implementation order is authorized. No repeat Design review unless user-visible recovery/cancellation semantics materially change.

**OM status:** Engineering delivery received; OM-ORD-014 is directed through this PM intake but not yet observed as formally dispatched. Engineering has stopped. PM Decision 09 remains controlling. PR #18 stays open, draft and unmerged. All source/implementation/test/target/provisioning/power/runtime/model/API/inference/benchmark/queue/RAG/merge/release/Executioner restrictions remain.


## PM Decision 2026-12-28-10 — runtime and execution-architecture alternatives review

PM Decision 10 was published at `Projects/LocalAI_MainProject/ASSESSMENTS/PM_DECISION_RUNTIME_AND_EXECUTION_ARCHITECTURE_ALTERNATIVES_REVIEW_2026-12-28.md`, blob `8df85d545b0bddedf74df67e9c9602afd8e63e62`, commit `498eef232fa4f542f7501b9c4acd783a9f8979dd`. It authorizes separate parallel read-only Design and Engineering assessments (proposed OM-ORD-015 / OM-ORD-016) comparing the current Host Process Steward baseline, same-engine persistent server/router, alternative persistent Windows runtime, user-session broker, in-process engine, split interactive/benchmark execution, and any materially better architecture. This is an alternatives assessment, not a migration decision or implementation authority.

PM Decision 09 remains controlling: Model A is the current R1 baseline subject to feasibility/QC; Model B remains rejected as a standalone R1 design; Model C remains deferred. Decision 10 permits those assumptions to be challenged with evidence but does not reverse or replace them. It expressly preserves the already-directed OM-ORD-014 independent QC review; that review remains outstanding and unchanged. OM must register the two new orders separately, with separate receipts and tracking, and may run the assessments in parallel with QC.

The comparison must separate engine, runtime/server, transport, coordinator, process-lifecycle owner and benchmark runner. It must cover lifecycle/crash recovery, exact exit, Ctrl+C and per-request cancellation, model unload versus request cancellation versus server shutdown, request identity/Busy/OutcomeUnknown, processor policy and same-SID restore, security/identity, Windows AMD RX 6600M/Vulkan and Session 0/user-session GPU/storage compatibility, current model/workflow feature compatibility, quality, migration/requalification and rollback. Current llama.cpp resident service/router, Ollama Windows/Vulkan, and vLLM Windows limitations are candidate research leads only; no target compatibility is asserted.

Exact PR #18 baseline reverified at issuance: open/draft/unmerged; branch `engineering-architecture-slate-2026-12-27`; head `e77ed09c41971d3208715ead26d22c0dda7e1eba`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; five source blobs unchanged: ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`, crosswalk `fa3f45d381713adf980d66b54cd410c170032265`, P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`, route inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`, rolling slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`. Engineering feasibility note remains Issue #5 comment 8137499017; PM intake/QC referral remains comment 8137577465.

No runtime download/install/build/launch, target inspection, service or session provisioning, tests/harness, API/inference, model load, benchmark/qualification, power/ProgramData/Mutex/ACL/CNG/TPM/key operation, RAG, source/PR edit, merge/release or Executioner work is authorized. PR #18 remains open/draft/unmerged; accepted Design baseline unchanged. No runtime/model identity or qualification envelope changes until a later PM decision.


## PM Decision 2026-12-28-11 — runtime topology reconciliation

PM independently reconciled Design OM-ORD-015 report (Issue #5 comment 8137926638) and Engineering OM-ORD-016 report (comment 8137878754), including exact receipts/dispatches and the live PR #18 revision. Both independently identify the central mismatch as execution topology and missing common admission/ownership, not primarily the inference engine. Engineering's read-only PR #16 source snapshot (open/unmerged at 83e9dcbe8155a8b91d1af60bc308428c88c38c61) confirms the shared PipelineEngine HTTP adapter uses an already-running KoboldCpp-compatible server; separate campaign, qualification and CLI routes remain. This snapshot is not proof of installed target state. Six relevant source blobs and their paths are listed in Decision 11.

**PM direction:** refine R1 around Option F deployed initially via Option D: persistent local inference server(s) for interactive generation; separately supervised CLI/process workers for benchmark/qualification; one HGC/Generation Gateway as sole admission authority; same-user-session Runtime/Process Broker as preferred initial ownership hypothesis, separate from the UI/request coordinator. This is a direction for refinement, not final architecture acceptance or implementation/migration authorization. It supersedes PM09's default assumption that a Windows-service Steward should own all runtime/process activity, but preserves P6 process ownership/containment/recovery obligations for actual process workloads.

No inference runtime is selected or migrated. Existing KoboldCpp/RustingStrata paths are first candidates; llama.cpp router remains version-conditional; Ollama is deferred pending exact target/model/semantic validation; vLLM is not a current Windows-native RX 6600M path. Ctrl+C remains a front-end authenticated cancellation request; request cancellation, model unload and server shutdown are distinct. No reliable per-request Stop may be promised without adapter-specific proof. User-session Broker failure/logoff remains an unresolved recovery boundary; if exact child exit is unknown, BlockedUnresolved persists. Same-OwnerSid power restoration, one-generation lane, no hidden queue, benchmark-only processor policy, prepared 72-job campaign, model hashes and qualification history remain unchanged.

PM Decision 11: `ASSESSMENTS/PM_DECISION_RUNTIME_TOPOLOGY_RECONCILIATION_2026-12-28.md`, blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`; commit `cec1b6dc77c4f16ea1ebf40c0897a55587cb6855`. PM direction: Issue #5 comment 8138003573 (to be posted/fetched back). PR #18 remains open, draft and unmerged at head e77ed09c41971d3208715ead26d22c0dda7e1eba / base main@3315fc1c6925b48257605dc89e6c93b48e67915c with same five blobs. OM-ORD-014 remains directed, outstanding and unchanged; current Issue #5 comments do not yet show a formal OM dispatch/receipt, so OM must complete those mandatory gates before QC begins. It remains a review of the service-Steward proposal and does not itself validate the new F/D direction; QC must review the next architecture revision.

No source correction, implementation, tests/harness, target inspection, runtime installation/build/launch, process/API/model/inference, benchmark/qualification/queue/campaign, power, ProgramData/Mutex/ACL/CNG/TPM/key work, RAG, state migration/reset, merge, release or Executioner activity is authorized. PR #18 and accepted Design baseline remain unchanged.


## PM Decision 2026-12-28-12 — bounded adapter-cancellation feasibility assessment

QC-ENG-ARCH-005 completed OM-ORD-014. Canonical report: `Projects/LocalAI_MainProject/QC/EngineeringArchitectureReview/QC_ENGINEERING_STEWARD_FEASIBILITY_OMORD014_REVIEW_2026-12-28.md`, blob `c9aa5d10076266e9348247d9a3ac06c6c0f56b3b`; report comment 8138483411; exact-pin receipt 8138384898; OM-ORD-014 8138355822. PM accepted the overall QC disposition **PARTIAL**. Same-OwnerSid AC/DC restoration is PASS at architecture-boundary level only; all test oracles remain proposed/unexecuted. No final architecture acceptance or target proof follows.

PM Decision 12 is recorded at `ASSESSMENTS/PM_DECISION_ADAPTER_CANCELLATION_FEASIBILITY_ASSESSMENT_2026-12-28.md`, blob `3ffa6da01d7461c9041de1edfecfc439c27ea7a2`, commit `5917a4adca60256ed8d0cef95a6824dc593ffe2c`; published Issue #5 comment 8138572929. PM authorizes OM to issue a separate, bounded, read-only Engineering adapter-cancellation feasibility assessment using the next available order number (expected OM-ORD-017). Engineering must post an exact-pin receipt before beginning and report directly to PM.

Scope: RustingStrata v1.8.9 disconnect behaviour including normal Runner versus Runner::Own and Qwen route mapping; PowerShell 5.1/.NET Framework 4.8 HTTP cancellation; KoboldCpp genkey on OpenAI-compatible chat versus native API fallback and prompt/template consequences; request-bound CancelRequested / CancelConfirmed / OutcomeUnknown semantics; and minimum decisive future tests, all proposed/unexecuted. No implementation, prototype, runtime/API modification, test/harness execution or target operation is authorized. No assumption is made that a custom RustingStrata API is necessary or unnecessary.

Exact evidence pins:
- PR #16 candidate snapshot: open, non-draft, unmerged; head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`.
- PipelineEngine `6259a777ffdb7e073d5593e6fd391ee27d1e9112`; ExecutionCampaignEngine `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`; Qwen35Inference/run.ps1 `b595a0b8904e8519843f42d7a20f677d960520e0`; Qwen4 RustingStrata lifecycle `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`.
- RustingStrata tag `v1.8.9`, tag commit `ed5371e77f34721dbcc9ad2bb9c1689fd6be7d8a`; src/main.rs `cb74e7a5c4bba040606098dfe64332b8b3dc5ce8`; src/serve.rs `cc912fda9ff8758d9150bbd99b41b7aac08f3b63`.
- PR #18 architecture baseline remains open/draft/unmerged at head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `main@3315fc1c6925b48257605dc89e6c93b48e67915c), with the five blobs recorded in Decision 11 and Decision 12. All pins must be re-fetched before dispatch and by Engineering before review.

The adapter assessment precedes the next broad F/D architecture-refinement order so its evidence can inform the architecture. After Engineering reports, PM/OM will select the Design/Engineering refinement scope and targeted QC review. PM Decision 11's F-via-D direction remains the refinement baseline only. Preserve HGC sole admission/outcome authority, one-generation lane, no direct bypass, no hidden queue, same-OwnerSid restoration and benchmark-only processor policy. A disconnected HTTP stream is not proof of cancellation; no per-request Stop promise without exact-request cancellation and reconciliation.

No PR/source edits, target inspection, runtime install/build/launch, process/API/model/inference, tests, provisioning, power, benchmark/qualification/queue/campaign, RAG, merge/release or Executioner authority is granted.


## PM Decision 2026-12-28-13 — requirements-led F/D refinement for the first offline RC

Engineering completed OM-ORD-017 and delivered its PARTIAL FEASIBILITY report directly to PM at Issue #5 comment 8139501418. Receipt 8138940971; dispatch 8138823925. Main findings: RustingStrata v1.8.9 Qwen normal Runner can observe HTTP disconnect but does not interrupt long prefill and does not expose HGC DispatchId-correlated terminal evidence; KoboldCpp v1.127.1 has a source-supported genkey path through OpenAI chat in strict serialized/non-batched mode, but abort response is not durable terminal proof and installed target version is unknown. No common universal CancelConfirmed contract is established. This is source/documentation evidence, not target validation.

PM Decision 13: `ASSESSMENTS/PM_DECISION_FIRST_RC_REQUIREMENTS_LED_ARCHITECTURE_REFINEMENT_2026-12-28.md`, blob `4269be6ac2d1827ccc88c1a8755e1479d03f4efe`, commit `9c7ebdb628f0b7fa2f0a222c586db007854cf686`; published Issue #5 comment 8139580352. It shifts next work away from broad runtime-alternatives research to requirements-led architecture for a first offline-capable RC. PM retains PM11 Option F via Option D as the refinement direction, now product-anchored.

PM directs OM to dispatch two independent, parallel, documentation/source-refinement assignments (expected OM-ORD-018 Design and OM-ORD-019 Engineering), with separate pin receipts and reports directly to PM:
- Design defines RC scope/user journeys, one Qwen chat candidate with current baseline fallback, one bounded stateful RPG, observable behavioural-quality criteria, compact differential benchmark rubric, benchmark classes, server/model/process end-state matrix, offline bundle/preflight and truthful cancellation UX.
- Engineering maps actual chat/UI ingress and PipelineEngine/KoboldCpp, Qwen3.6/Qwen4 RustingStrata candidates and the smallest selectable route into actual chat/RPG, all RC generation paths/HGC admission, minimal HGC + user-session Runtime/Process Broker + persistent server/model + bounded CLI-worker boundaries, server/model state evidence and benchmark resource handoff/return, offline dependencies and one minimal vertical-slice sequence.
They must report independently. PM reconciles into a single exact architecture revision and then directs targeted QC. QC is mandatory before architecture acceptance.

Core operating rule: ordinary chat/RPG and conversational-quality benchmarks leave server+model warm and idle/ready; technical CLI benchmarks acquire exclusive HGC/resource ownership, drain/unload/stop as required, prove exact worker/descendant exit/evidence and same-OwnerSid processor-policy restoration, then reinitialize the interactive route and prove readiness. Unknown state is BlockedUnresolved. HGC remains sole admission/outcome authority, one generation lane, no direct bypass/hidden queue. No per-request Stop promise without exact cancellation and reconciliation. The first RC need not include reliable per-request Stop if truthful UI/recovery semantics are specified.

Exact source inputs re-fetched at decision:
- canonical main: `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`; new work must use only if live main still matches at OM dispatch.
- PR #18 input: open/draft/unmerged; head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, recorded base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; blobs ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`, Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`, P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`, Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`, Rolling Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`. PR #18 must remain untouched.
- PR #16 input: open/non-draft/unmerged; head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`; PipelineEngine `6259a777ffdb7e073d5593e6fd391ee27d1e9112`, ExecutionCampaignEngine `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`, Qwen35Inference `b595a0b8904e8519843f42d7a20f677d960520e0`, Qwen4 lifecycle `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`, supplemental Qwen3.6 lifecycle `4f597c656ad7f2f5200605161d8c20335f1069f2`.
- RustingStrata v1.8.9 tag commit `ed5371e77f34721dbcc9ad2bb9c1689fd6be7d8a`; main.rs `cb74e7a5c4bba040606098dfe64332b8b3dc5ce8`; serve.rs `cc912fda9ff8758d9150bbd99b41b7aac08f3b63`.
- KoboldCpp source reviewed: candidate v1.127.1 commit `e44117d70a35033d38ba231ba7930f167ead5358`; installed target version unknown.

No source implementation, tests/harness, target inspection, API/process/server operation, provisioning, power, runtime/model installation/build/launch, inference, benchmark/queue/campaign, RAG, merge, release or Executioner activity is authorized. The prepared 72-job campaign, model/runtime identities, qualification history and accepted Product Goal-Line v0.1.0 remain unchanged.



## PM Decision 2026-12-28-14 — reconciled first-RC architecture submitted for targeted QC

PM reconciled Design OM-ORD-018 [Issue #5 comment 8140068817], Engineering OM-ORD-019 [8141162481] and the historical frontend/backend handoff [8141808330] into ASSESSMENTS/PM_DECISION_RECONCILED_FIRST_RC_ARCHITECTURE_2026-12-28.md, document ID PM-DECISION-2026-12-28-14, blob 042a3b6b4c5a7132dd8809f2b0f991c081b53528, commit 3608c6fe635f5b8b4288ce11249d7e66aafb9185.

PM Decision 14 establishes one reconciled first-RC architecture baseline for targeted QC, not final architecture acceptance. It preserves PM11 Option F via Option D; first-class AI Assistant; KoboldCpp baseline fallback; Qwen3.6/RustingStrata v1.8.9 as source-feasible first integration candidate; HGC/Generation Gateway as sole supported generation admission/outcome boundary; persistent interactive server/model; separately supervised technical/CLI worker; bounded RPG continuity workflow; compact quality pack; offline bundle and 72-hour offline acceptance demonstration. Qwen4 is deferred. Design's proposed quality threshold is ratified for later release evaluation: >=3/4 each semantic dimension, no critical failure, and no more than five weighted points below baseline overall. No benchmark has been run and no acceptance criterion is claimed passed.

Open WebUI evidence is separated by provenance: (1) user-recalled historical Open WebUI frontend/KoboldCpp backend use and initial RAG indexing; (2) canonical-main ChatEnvironment source co-starts/configures KoboldCpp and Open WebUI but does not prove request routing; (3) current target endpoint/provider and HGC mediation remain unverified. Do not describe Open WebUI as unused or never configured; do not assume current traffic passes through HGC. Single Model Launcher/KoboldCpp remains a distinct route. No target/database/log/API inspection was performed or authorized.

PM also adopts exact OS process-object observation as authoritative evidence of termination for the exact server process: retained process handle, signalled wait and exit-status corroboration; track descendants separately. API health/timeout is readiness/responsiveness evidence, not process-exit proof. Parent exit does not prove child exit; PID/name/port and Job Object KILL_ON_JOB_CLOSE alone are insufficient. Request cancellation, model unload, server shutdown, forced termination and resource/readiness recovery remain distinct.

Staffing: no second Engineering department is authorized now. After QC and final architecture disposition, PM may consider retaining current Engineering on its long-term assignment and assigning a separable first-RC implementation to a new department with clean pinned workspace and exclusive component ownership. This is not a dispatch.

PM authorizes OM to register/dispatch targeted read-only QC of Decision 14 only. QC reports directly to PM. No implementation, tests, target inspection, Open WebUI DB/config/log collection, endpoint probing, runtime/power/RAG operations, E:\RAG access/change, campaign change, second Engineering dispatch, merge, release or Executioner work. Preserve Product Goal-Line v0.1.0, PR #16/#18 as unmodified inputs, model/runtime identities, qualification history and 72-job campaign. QC may return PARTIAL/FAIL; PM retains final architecture acceptance and subsequent authorization.



## PM Decision 2026-12-28-15 — QC-ENG-ARCH-006 PARTIAL disposition and bounded closure

QC-ENG-ARCH-006 / OM-ORD-020 was submitted directly to PM at Issue #5 comment 8142261058; exact report blob 0d2a8657a2df6c8680b98053e6a921afbdeb2c87. Exact-pin receipt 8142103055. PM reviewed the complete report and re-fetched Decision 14, QC report blob/file, live main, PR16/18 metadata, all five PR18 documents, all five dispatched PR16 blobs, supplemental Qwen3.6 lifecycle, additional QC-cited PR16 PipelineRunner/manifest/TaskScale sources, and four canonical-main source blobs. All expected pins matched. Live main remains 1fb1448b3d5cefcb42e8e716bb8e1d9432af4765; PR18 remains open/draft/unmerged at e77ed09c41971d3208715ead26d22c0dda7e1eba / base 3315fc1c6925b48257605dc89e6c93b48e67915c; PR16 remains open/non-draft/unmerged at 83e9dcbe8155a8b91d1af60bc308428c88c38c61 / base 64e15eebab04608872ad076198a9189541f9000f.

PM accepts QC-ENG-ARCH-006 as a valid **PARTIAL** review. PM14 remains the interim controlling first-RC architecture baseline for bounded closure/planning; final architecture acceptance is withheld. QC PASS areas are accepted at documentary-contract level only: report/authority reconciliation, historical frontend provenance, HGC authority contract, persistent server/CLI topology contract, bounded RPG contract, staffing/single-owner integration, and preservation boundary. PARTIAL areas: ingress/no-bypass, HGC/P6-B-to-Broker process interface, Broker death/logoff recovery, exact adapter cancellation binding, baseline/model identity freeze, quality critical-failure taxonomy/adjudication, offline closure/72-hour evidence, and CLI resource/return-to-ready proof. All proposed tests/oracles remain PROPOSED / UNEXECUTED.

PM Decision 15 document: ASSESSMENTS/PM_DECISION_QC006_PARTIAL_DISPOSITION_AND_BOUNDED_CLOSURE_2026-12-28.md, document ID PM-DECISION-2026-12-28-15; commit 32f0bc2fa9da1a1cacbd918d9e48014afcf5cc11; blob 4b612e022af934fd574574512d17d8f0059f7d26; PM publication Issue #5 comment to follow. It retains PM14 interim baseline, explicitly classifies the Single Model Launcher as a retained KoboldCpp-only legacy candidate but not a separately supported direct-generation ingress in the protected first-RC; if supported as a legacy Gateway client, it must use Gateway/HGC, otherwise it is unavailable/unsupported for generation in protected RC mode. Open WebUI historical frontend/Kobold backend and initial RAG use remain preserved; no current endpoint/provider/HGC route is inferred. A concrete no-bypass mechanism remains Engineering work.

PM authorizes OM to register/dispatch two bounded documentation/source-only addenda:
- OM-ORD-021 Engineering: ingress inventory and no-bypass mechanism feasibility; P6-B/HGC-to-Broker typed IPC and authority/handle custody; Broker crash/logoff/recovery; descendant/process/resource hand-back; RequestId + AdmissionAttemptId + DispatchId + adapter-instance/version cancellation binding; component/sequence ownership diagram. No broad runtime alternatives survey, implementation or target work.
- OM-ORD-022 Design: user-facing ingress/legacy disposition; critical semantic failure taxonomy; case-to-dimension scoring/adjudication matrix; evidence maturity ladder; honest Single Model Launcher/Open WebUI legacy wording.
They report independently to PM; PM reconciles addenda into a new exact architecture revision; targeted QC follow-up afterward. No final architecture acceptance until that sequence completes.

No implementation, prototypes, code edits, tests/harness/CI, target inspection, Open WebUI DB/config/log/endpoint inspection, API/server/process/runtime/model launch, download/install/build/inference/qualification, power/provisioning, RAG/E:\RAG, campaign changes, second Engineering department, merge/release or Executioner work is authorized. Preserve Product Goal-Line v0.1.0, PR16/18 unchanged, model/runtime identities, qualification history, Open WebUI data, E:\RAG and the 72-job campaign.


## PM Decision 2026-12-28-16 — reconciled first-RC architecture closure revision

**Current PM disposition:** PM has reconciled Design OM-ORD-022-R1, Engineering OM-ORD-021, PM14/15, QC-ENG-ARCH-006 and the user's clarification into one exact-pin architecture revision. PM16 is submitted for targeted independent QC; it is **not final architecture acceptance** and grants no implementation or target authorization.

**Decision artifact:** `ASSESSMENTS/PM_DECISION_RECONCILED_FIRST_RC_ARCHITECTURE_CLOSURE_2026-12-28.md`, Document ID `PM-DECISION-2026-12-28-16`, version 0.2.0. Commit `8d10a160f182d3da412291ae576df8076779dad3`; exact document blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`.

**Departmental inputs:** Engineering OM-ORD-021 receipt [8142647609], PARTIAL FEASIBILITY addendum [8142849668]; Design OM-ORD-022-R1 exact-pin receipt [8143269948], COMPLETE Design addendum [8143341398]. Design is STOPPED after its submission. Engineering is STOPPED after its submission. QC-ENG-ARCH-006 remains a valid PARTIAL report [8142261058], blob `0d2a8657a2df6c8680b98053e6a921afbdeb2c87`.

**PM16 dispositions:** retain PM11 F-via-D; AI Assistant is the sole supported first-RC conversational ingress through Gateway/HGC; fixed workflows, bounded RPG and conversational-quality pack share that route; technical/CLI work remains exclusive HGC/P6-B via Broker; Single Model Launcher is Gateway-only or unavailable for protected-mode generation; Open WebUI history/data is preserved and current endpoint/provider/HGC mediation remain unknown. WFP ALE is the recommended future runtime TCP endpoint control, but it is not implemented and does not block same-user standalone CLI launch. No complete no-bypass guarantee is claimed.

**Process/recovery:** HGC remains sole admission/outcome authority. P6-B remains formal workload authorizer/correlator; native ProcessFactory moves behind Broker; Broker owns normal process/thread/Job control handles and authenticated typed IPC. ProcessExecutionId is allocated before Broker prepare; DispatchId is recorded at the actual ResumeThread boundary. HGC may receive narrowly read-only observer handles while Broker is alive. The user's independent Guardian/Windows-service idea remains explicitly OPEN: Engineering did not complete the requested comparison, target service/guardian presence is unknown, and simultaneous Broker/HGC loss or logoff remains BlockedUnresolved. No automatic retry, termination, power restoration or resource reuse is inferred.

**Quality/evidence:** adopt Design's seven critical semantic-failure classes, six-case/five-dimension worksheet, predeclared N/A matrix, blinding/adjudication contract, two repetitions per case and third for RPG C4/C5. Preserve weights 25/20/20/20/15 and PM's threshold (>=3/4 every dimension, zero critical failures and <=5 weighted points below baseline). Adopt the eight-stage evidence maturity ladder. PM ratifies the proposed future 72-hour schedule: T0, +12, +24, +36, +48, +60 and +72; at least one app restart around +24 and workstation restart around +48 while offline. Idle periods allowed; no continuous generation requirement. No manifest, preflight, semantic pack or 72-hour demonstration is presently passed.

**Exact current source pins:** main `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`; PR16 open/non-draft/unmerged head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, base `64e15eebab04608872ad076198a9189541f9000f`; PR18 open/draft/unmerged head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`; PR19 open/draft/unmerged head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`, ledger blob `9d3c0af772d26b503f69f406c52288edd1a6e679`. PM14/PM15 and all source blobs are enumerated in the PM16 decision.

**Next:** PM16 explicitly authorizes OM to register and dispatch QC-ENG-ARCH-007 as one targeted, read-only exact-pin review of this revision and the retained PARTIAL findings. QC reports directly to PM. PM alone decides final architecture acceptance. No further Design action under OM-ORD-022-R1; no new Engineering staffing is dispatched.

**Preserve/stop:** Product Goal-Line v0.1.0, PM11/13/14/15, PR16/18 unchanged, model/runtime identities, qualification history, Open WebUI data, `E:\RAG` and prepared 72-job campaign. No implementation, prototypes, tests/harness/CI, target/process/service/Open WebUI inspection, endpoint/API/runtime/model operations, install/build/launch/inference/qualification, power/provisioning, RAG, campaign changes, PR16/18 edits, merge, release, second Engineering department or Executioner work.

## QC-ENG-ARCH-007 / OM-ORD-023 — targeted independent review of PM16

PM Decision 16 explicitly authorized the targeted QC follow-up. OM formally dispatched **OM-ORD-023** to QC at Issue #5 comment [8143492631](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143492631). The dispatch is a read-only documentary/source review of the exact PM16 revision, not implementation, testing or target authorization.

**Exact review target:** PM16 document commit `8d10a160f182d3da412291ae576df8076779dad3`, blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`; PM publication [8143478903](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143478903). PM16 is reconciled first-RC architecture submitted for targeted QC; final architecture acceptance remains WITHHELD.

**QC review scope:** authority/provenance; ingress and WFP ALE including same-user CLI residual; HGC/P6-B/Broker process and IPC ownership; ProcessExecutionId/ResumeThread/DispatchId handshake; observer/guardian/service/logoff recovery and BlockedUnresolved; descendants/output/GPU/Vulkan/same-OwnerSid resource return; exact cancellation identity and no Stop promise; Design's critical failure taxonomy, six-case/five-dimension scoring, N/A/repetition/reviewer rules and unchanged promotion threshold; eight-stage offline evidence ladder and future 72-hour schedule; model/runtime identity maturity and remaining P6-A/no-bypass/target gates.

**Current status:** QC exact-pin receipt PENDING; substantive review not verified as begun. QC must independently re-fetch the complete pins and live PR states/path sets before review. Any mismatch is a hard stop and requires PM repinning. QC reports directly to PM. Engineering and Design remain STOPPED after their separate addenda. No further Design action under OM-ORD-022-R1.

**Preserve/stop:** PM14/15/16 and accepted Product Goal-Line; PR16/18 unmodified; model/runtime identities and qualification history; Open WebUI data; `E:\RAG`; prepared 72-job campaign. No implementation, source edits, tests/harness/CI, target/process/service/Open WebUI inspection, runtime/power/RAG/campaign operations, merge, release or Executioner work.

## 27. PM Decision 17 — QC-ENG-ARCH-007 PARTIAL disposition and bounded documentary closure

PM accepted QC-ENG-ARCH-007 as an independent **PARTIAL** review. Receipt [8143850628] passed; report [8143885621], report commit `ab2bd07e213b19ba2673530c2161e0f7a560dc60`, exact blob `f394ca1933f634c9bf2a761652bf3f00bdc0090d`. PM Decision 17 was published at Issue #5 comment [8143985035](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143985035), with PM-owned assessment `ASSESSMENTS/PM_DECISION_QC007_PARTIAL_DISPOSITION_AND_BOUNDED_DOCUMENTARY_CLOSURE_2026-12-28.md`, commit `cd68fa55a31094150a06c16b16b1e9c483bb6624`, blob `8f4148875808b34fa67dbb45e933effec736d3b0`.

PM16 remains the exact QC-reviewed first-RC proposal and predecessor; it is preserved unchanged at `8d10a160f182d3da412291ae576df8076779dad3` / `54faaf4d36bbcffa93014ebe1e9d384f64f96091`. PM withholds final architecture acceptance. QC area results: 1/8/9 PASS at documentary-contract level; 2–7/10 PARTIAL; no outright FAIL.

PM accepts the following closure needs:
- Recovery: obtain a bounded same-user-session Guardian versus out-of-session SCM Windows service comparison, and a resource-state decision table. System stability takes priority over warm residency. Known, stable, observable passive VRAM occupancy may remain until reboot; it is not proof that outcome/ownership/descendants are reconciled and does not itself permit admission or InteractiveReady. Distinguish expected warm idle, observed passive retained residency, active orphan/work, unknown/unstable state, and exited-but-resource-state-unknown.
- Broker/P6-B: reaffirm HGC/P6-B admission, policy, validation and correlation authority; Broker exclusively owns native ProcessFactory and exact process/thread/Job lifecycle handles. PR18 P6 §4.5.2 remains a conflicting predecessor contract and must be reconciled in a later controlled PM-owned revision; do not edit PR18.
- Scoring: PM adopts per-case repetition means first, then equal weighting of applicable case means for each dimension. Freeze case applicability (including C2 variant) and repetition counts before execution. Missing required evidence/unresolved adjudication blocks scoring. Dimension weights 25/20/20/20/15 and promotion threshold remain unchanged.
- Ingress/no-bypass, same-user CLI gap, cancellation proof, target/runtime identities, process/resource return, P6-A security, offline/semantic evidence and release acceptance remain open gates; prose does not close target evidence.

PM authorized OM-ORD-024 (Engineering documentary recovery/resource/P6-B contract closure) and OM-ORD-025 (Design scoring worksheet clarification). Departments work independently and report directly to PM; no implementation, tests, target/process/service/Open WebUI inspection, runtime/model operation, PR16/18/19 edits, merge, release, RAG/campaign activity or Executioner work is authorized. PM reconciles the addenda into a new exact PM-owned decision before any further QC or implementation authorization.

**Current PM decision pins:** PM16 `8d10a160f182d3da412291ae576df8076779dad3` / `54faaf4d36bbcffa93014ebe1e9d384f64f96091`; QC-007 report `ab2bd07e213b19ba2673530c2161e0f7a560dc60` / `f394ca1933f634c9bf2a761652bf3f00bdc0090d`; PM17 artifact `cd68fa55a31094150a06c16b16b1e9c483bb6624` / `8f4148875808b34fa67dbb45e933effec736d3b0`. At PM17 publication main was `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`; PR16 `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; PR18 `e77ed09c41971d3208715ead26d22c0dda7e1eba`; PR19 `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`. PM continuity PR #9 head at publication was `cd68fa55a31094150a06c16b16b1e9c483bb6624`, base `7e4764ae7cb26f31debb9ca440d52af37dd91248`. Re-fetch all live pins before subsequent departmental work and stop on mismatch.


## 28. PM Decision 18 — OM-ORD-024/025 reconciliation and first-RC architecture revision

PM completed independent reconciliation of the OM-ORD-024 Engineering report and OM-ORD-025 Design report. PM Decision 18 is recorded at Issue #5 comment [8144576273](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144576273) (publication locator pending post-commit verification). Exact PM-owned artifact: `ASSESSMENTS/PM_DECISION_OM024_025_RECONCILED_FIRST_RC_ARCHITECTURE_REVISION_2026-12-28.md`, commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`.

**Departmental evidence:**
- OM-ORD-024 Engineering receipt [8144213443] PASS; report [8144442700] PARTIAL / documentary contract proposed / not implemented or target-verified. Its five-state resource table passes at documentary-contract level and Broker ProcessFactory replacement is internally coherent as proposed text. Guardian/service comparison is complete but intentionally selects no supervisor.
- OM-ORD-025 Design receipt [8144180062] PASS; report [8144200145] COMPLETE. The correction supplies per-case repetition means then equal applicable-case weighting, explicit frozen C2 variants and repetitions, worksheet fields and reviewer/unresolved handling. It produced no real model scores.
- QC-ENG-ARCH-007 remains PARTIAL [8143885621], exact report commit/blob `ab2bd07e213b19ba2673530c2161e0f7a560dc60` / `f394ca1933f634c9bf2a761652bf3f00bdc0090d`; receipt [8143850628] passed.

PM selects the no-independent-supervisor/HGC-observer baseline for first RC. Do not add a per-user-session Guardian or Session 0 SCM service. HGC retains only the restricted read-only process observer handle; no duplicate Job observer handle is permitted. Broker remains sole owner of native ProcessFactory and process/thread/Job lifecycle handles. The bounded CLI worker Job's KILL_ON_JOB_CLOSE behavior is not extended to the persistent interactive server/model. If required process/descendant/output evidence is lost, BlockedUnresolved remains; no blind retry, policy restore, resource reuse or new generation.

The five resource states are carried forward: ExpectedWarmIdle; ObservedPassiveResidency; ActiveOrphanOrWork; UnknownOrUnstable; ExitedButResourceStateUnknown. Stable, observable passive RAM/VRAM occupancy may remain until controlled reboot, but does not prove workload completion, ownership, resource reuse or InteractiveReady. Fresh source evidence is required; no numeric CPU/GPU threshold is invented. Host stability, workload outcome, resource reusability and InteractiveReady are four separate determinations.

PM adopts the proposed Broker-owned ProcessFactory replacement for a later controlled PR18 architecture document revision. P6 §4.5.2, dependent P6 §4.5/.1/.3, no-handoff/oracle/tests, ADR §5.2.4 and Engineering Rolling Slate §17.4/§18 must be reconciled together. PR18 remains unchanged as a predecessor source input. PR16/18/19 remain read-only and unchanged.

PM adopts Design's scoring aggregation: arithmetic mean of final repetition scores within each applicable case first; then equal arithmetic mean across the frozen applicable case means for each dimension. Every case has at least two repetitions; C4/C5 at least three. C2 must be frozen as GENERAL_CONVERSATION (default, RPG N/A) or RPG_CONTINUITY with predeclared context/oracle. Diagnostic-only reruns cannot alter the primary sample. Weights remain 25/20/20/20/15; the at-least-3.0-per-dimension, zero-critical-failure, no-more-than-five-weighted-points-below-baseline promotion threshold remains unchanged.

PM18 is the current reconciled first-RC architecture proposal, not final architecture acceptance. No further QC is dispatched by this decision; any QC requires a separate exact-pin order. Ingress/no-bypass/WFP, same-user CLI residual, adapter-specific cancellation, P6-A security, target process/descendant/output/GPU/Vulkan hand-back, baseline identity, offline manifest/staging/preflight, semantic execution, 72-hour demonstration and release acceptance remain open gates.

**Preserve:** PM14/15/16/17/18; PR16/18/19 unchanged; model/runtime identities and qualification history; Open WebUI data; `E:\RAG`; prepared 72-job campaign. No implementation, tests/harness/CI, target/service/process/Open WebUI inspection, runtime/model operation, power/RAG/campaign activity, PR16/18/19 edit, merge, release or Executioner work is authorized.

**Decision pins:** PM17 `cd68fa55a31094150a06c16b16b1e9c483bb6624` / `8f4148875808b34fa67dbb45e933effec736d3b0`; PM16 `8d10a160f182d3da412291ae576df8076779dad3` / `54faaf4d36bbcffa93014ebe1e9d384f64f96091`; QC-007 `ab2bd07e213b19ba2673530c2161e0f7a560dc60` / `f394ca1933f634c9bf2a761652bf3f00bdc0090d`; PM18 `1a8e008f6b81413f3fa09e6193918f2dc5dc964c` / `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`. Live refs at PM18: main `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`; PR #9 head `1a8e008f6b81413f3fa09e6193918f2dc5dc964c`, base `7e4764ae7cb26f31debb9ca440d52af37dd91248`; PR #16 `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; PR #18 `e77ed09c41971d3208715ead26d22c0dda7e1eba`; PR #19 `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`. Re-fetch all pins before further work and stop on mismatch.


## PM Decision 2026-12-28-21 — QC-ENG-ARCH-009 PARTIAL disposition

PM Decision 21 is recorded at Issue #5 comment [8146343272](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146343272). QC-ENG-ARCH-009 report [8146218633] is accepted as a valid PARTIAL review with no FAIL; exact-pin receipt [8146087681] passed. PM accepts the documentary PASS findings for areas 1, 2, 3, 6, 7 and 8 only at proposal level. Final first-RC architecture acceptance remains WITHHELD.

**Source state independently re-fetched before disposition:** PR #20 open/draft/unmerged head `7a9894bbb47e8be62bbd84721971c38ac398b6c4`, base PR #18 head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, exactly three paths and all three blobs matched; PR #18 open/draft/unmerged at `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`, exactly five paths and all five blobs matched. PR #16 remains open/non-draft/unmerged at `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; PR #19 remains open/draft/unmerged at `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`; canonical main remains `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.

**F1 HGC loss:** Broker cannot accept new prepare/launch/resume without live authenticated HGC. Without a validated one-use durable resume acknowledgement, it does not resume and may terminate only its exact suspended child through retained handles, with confirmed exit required. If the acknowledgement was already validated, that one authorized resume may proceed exactly once despite subsequent HGC loss. An already-resumed bounded child continues under existing Broker/Job supervision to terminal evidence; HGC death alone is not cancellation. Broker retains append-only process/descendant/stdout/stderr/exit facts but cannot decide outcome, retry, release HGC/P6-A or restore policy. Relaunched HGC reattaches by the same ProcessExecutionId/MessageId. Unresolved or missing evidence remains OutcomeUnknown/BlockedUnresolved. T36 must add HGC-loss/restart fault points; all tests remain proposed/unexecuted.

**F2 recovery identity:** HGC rights remain `SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION`; no VM_READ, process-control or Job rights. Positive observation is narrowed to an integrity-protected durable Broker ProcessStartedInJob record containing exact PID/creation FILETIME, Broker parent identity, OwnerSid/SessionId, image identity, Job evidence and launch hashes, matching HGC ProcessLaunchIntent. HGC rechecks the exact PID/creation time and only uses documented limited-rights process wait, image-path and owner-token observations. Arguments, working directory, environment and workload IDs are matched from the durable Broker launch record against HGC intent, not read from remote process memory. If ProcessStartedInJob or any required independent identity fact is missing/ambiguous, remain UnknownOrUnstable/BlockedUnresolved; do not scan for a guessed process or expand rights.

**F3 resume boundary:** rename the HGC durable event/counter to `ResumeAuthorizationCommitted` / `ResumeAuthorizationCommitCount`. Preserve one DispatchId for the single-use authorized attempt, but its existence does not prove native API entry or process resumption. Add separate Broker evidence/counters for actual `ResumeThreadApiEntered`, `ResumeThreadApiReturned` and ProcessResumedCount (the latter only on previous suspend count exactly 1). Missing Broker entry/return evidence after authorization remains OutcomeUnknown under the same DispatchId, with no retry or resource reuse.

**F4 standard streams:** use `PROC_THREAD_ATTRIBUTE_HANDLE_LIST` with the existing STARTUPINFOEX Job-list attribute and `STARTF_USESTDHANDLES`. Whitelist only child stdout/stderr capture handles and an adapter-defined stdin handle when required; use bInheritHandles=TRUE only with this exact list. All selected child-side standard handles are explicitly inheritable; Broker read ends, Job, control, IPC and journal handles remain non-inheritable and excluded. Failure is pre-CreateProcessW fail-closed; no broad inheritance fallback.

**Next action:** PM-owned documentary-only revision of the three PR #20 dependent documents (P6, ADR and Engineering Rolling Slate) in a separate draft PR stacked on exact PR #20 head. PR #20 remains unchanged. PM will issue a separate exact-pin QC follow-up only after the new revision is complete. No Engineering/Design order, Executioner work, implementation, prototype, test/harness/CI, target/workstation/process/service/Open WebUI inspection, runtime/model/power operations, RAG/E:\\RAG or campaign changes, merge or release is authorized.

Preserve PM14–PM21, QC-007/008/009, PR #9/#16/#18/#19/#20 and pinned inputs, model/runtime identities and qualification history, Open WebUI data, E:\\RAG and the prepared 72-job campaign. Executioner-owned state is read-only and was not edited.
