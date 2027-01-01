# LocalAI Project Manager State

**Live status snapshot:** 2026-12-28 (documentary refresh; see live Issue #5 comments for newer decisions)  
**Repository:** [ianbencher-hash/localai](https://github.com/ianbencher-hash/localai)  
**Canonical file:** `Projects/LocalAI_MainProject/PM_STATE.md` on `main`  
**Purpose:** Current PM control record for continuity chats and participating project roles. The Git history of this file records state changes. This is public-safe project information, not a conversation transcript.
**New-hire guide:** [GENERAL_NEW_HIRE_ONBOARDING.md](GENERAL_NEW_HIRE_ONBOARDING.md) — consolidated project mission, historical requirements, machine/model context, architectural direction, role boundaries and current First-RC stop conditions.

> **New-session instruction:** Read this file from the live `main` branch before proposing or executing LocalAI work. Then verify the current `main` SHA, relevant branch heads, PR status/comments, and any newer user decisions. Do not treat this dated snapshot as proof of target-machine state. Update this file whenever a PM response or decision changes project scope, status, authorization, evidence, risks, or next action.


## 0. Active PM-to-PM handover — 2027-01-01

**This is the current cross-issue queue snapshot.** Re-fetch every branch, commit, comment, workflow and tag before acting. Exact live GitHub refs and the latest controlling comments outrank this document. The First-RC section dated 2026-12-28 below is historical context, not the active ordering for Issues #40 and #45.

### Current queue and gate state

#### Issue #45 — PM formal preflight PASS; no CI authorization

- **Purpose:** Qwen3.6 abandoned interactive lease recovery and RPG state reconciliation, especially Phase A/Phase B acknowledgement boundaries, exact identity fencing and safe admission.
- **Branch:** `v016-lease-legacy-admission-compat-2027-01-01`
- **Exact candidate:** `5b6ce0e86ed4d48c29e554a76628de29e0568cff`
- **Sole parent:** `164b7252a446d44b17e0101931ffa4f0698b3eef`
- **Controlling original five-path order:** [Issue #45 comment #8274687615](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8274687615).
- **Test-only correction order:** [#8280930554](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280930554).
- **Implementation handoff:** [#8281074175](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281074175).
- **PM preliminary exact-scope verification:** [#8281153341](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281153341).
- **Independent Engineering PASS (static only):** [#8281347354](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281347354).
- **Fresh PM formal exact-head preflight PASS:** [#8281456816](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281456816).

The candidate is one commit ahead / zero behind its required parent and changes only `Tests/Baseline/Test-Qwen36ChatPersistence.ps1` (+91/-14). The cumulative compare from accepted source baseline `0242f556feb6b8332e940bb8cbba926288708d08` is five ahead / zero behind, with exactly the original five authorized paths: `Qwen36BaselineChat.ps1`, `Qwen36BaselineInteractiveLease.ps1`, `Qwen36BaselineRpg.ps1`, `Test-Qwen36ChatPersistence.ps1`, and `Test-Qwen36RpgCampaign.ps1`. The protected campaign store, conversation store and lease worker are byte-identical to the accepted baseline; the v0.1.6 workflow is also byte-identical and active (workflow ID 475631629).

**Evidence boundary:** Engineering and PM review are static. Windows PowerShell 5.1 parsing and the test suite remain unexecuted. The candidate had zero Actions runs and no commit statuses at preflight.

Remote v0.1.6 PM CI tags currently end at `-21`. Tag `v0.1.6-pm-ci-20270101-20` targets `9ce7c3a1...` and failed run #53095614528; tag `-21` targets the earlier parent `164b7252...` and failed run #53136094093. Preserve both as immutable failed evidence. Proposed tag `v0.1.6-pm-ci-20270101-22` was absent remotely; **local tag state is unknown**. The PM preflight comment #8281456816 explicitly grants no tag, CI, package or artifact authority. Any such action requires a separate exact-SHA PM authorization and a Project Owner check that the exact tag is absent locally.

#### Issue #40 — PM formal preflight PASS; no CI/tag authorization

- **Purpose:** shared RPG campaign core and cross-mode baseline workflow.
- **Branch:** `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`
- **Exact candidate:** `7f83d74660c5cf3e009fdbc4884d84e649da83b1`
- **Sole parent:** `7b88e2fcbb28f02bb116f874296f86dc140de01b`
- **Accepted baseline branch/SHA:** `baseline-qwen-chat-rpg-2026-12-29` / `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- **Engineering-PASS source ancestor:** `b98f9da4ac6b881af39be66bc762961814f37e16`.
- **Controlling workflow-only correction order:** [#8281089681](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281089681).
- **Implementation handoff:** [#8281367241](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281367241).
- **Independent Engineering PASS (static workflow review):** [#8281439417](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281439417).
- **Fresh PM formal exact-head preflight PASS:** [#8281582627](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281582627).

The child is one commit ahead / zero behind and changes only `.github/workflows/test-baseline-qwen-chat-rpg.yml` (+2/-2). The cumulative compare is ten ahead / zero behind from `b98f9da4...`, with exactly the original nine-path source/test allowlist. The workflow now expects ten commits and zero behind; the diagnostic says ten-commit. The full candidate workflow was checked against its parent: reversing only the two authorized substitutions reproduces the parent workflow byte-for-byte. The accepted baseline branch still points to its fixed SHA, and all seven protected Qwen payloads are byte-identical to the Engineering-PASS ancestor.

The candidate has zero Actions runs, zero check runs and no commit statuses. Proposed remote tag `rpg-shared-core-pm-ci-20270101-05` is absent; local tag state is unchecked / unknown. **No CI/tag/package authorization exists.** Issue #40 has completed Implementation, Engineering and PM preflight and is now parked at the separate CI/package authorization decision. Keep it independent from Issue #45.

### Issue #45 history map — reconstruct the failure and correction

1. [#8274687615](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8274687615) is the original coherent five-path order and the governing unknown-outcome release invariant.
2. [#8280263027](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280263027) is the first implementation handoff for the abandoned-mutex identity-preservation correction (candidate `164b7252...`); [#8280430214](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280430214) is its Engineering PASS.
3. [#8280556721](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280556721) records the prior PM preflight and one-tag authorization for tag -21. The tag/run failed; [#8280689045](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280689045) is the detailed PM audit and diagnosis-only follow-up.
4. [#8280831251](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280831251) is Implementation's route diagnosis. It distinguishes source-predicted normal Phase B automatic finalization from the unlogged runtime return/state. PM accepted the test-contract conflict, not a proven production defect, in [#8280930554](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280930554), and authorized exactly one test-file correction.
5. [#8281074175](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281074175), [#8281153341](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281153341), [#8281347354](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281347354), and [#8281456816](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281456816) respectively record implementation, PM preliminary check, Engineering PASS, and current PM formal preflight.

### Issue #40 history map — reconstruct the cross-mode workflow guard

1. [#8280790206](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8280790206) is the source/test correction order following the empty-collection binding failure.
2. [#8280957047](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8280957047) is the implementation handoff; [#8281039588](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281039588) is Engineering PASS on that source/test child.
3. [#8281089681](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281089681) is the PM preflight blocker: the workflow expected eight commits while the candidate was nine ahead. The authorized workflow-only child becomes commit ten, so its guard must require ten.
4. [#8281367241](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281367241) records the exact workflow-only correction; [#8281439417](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281439417) is Engineering PASS; [#8281582627](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281582627) records PM formal preflight PASS.


### Shared next gate after both formal preflights

Issues #45 and #40 have each completed Implementation, independent Engineering review and fresh PM formal exact-head preflight. **Neither has CI/tag/package authorization.** The next PM responsibility is a separate authorization decision for each candidate; do not assume a preflight PASS authorizes a tag push.

- Issue #45 proposed tag: `v0.1.6-pm-ci-20270101-22`; remote absent, local presence unknown.
- Issue #40 proposed tag: `rpg-shared-core-pm-ci-20270101-05`; remote absent, local presence unknown.

If a tag/CI attempt is separately authorized, the Project Owner must first verify that exact tag name is absent locally, then perform exactly the authorized annotated-tag push. PM audits the exact tag target, push event, workflow checkout, logs, parser/tests, package, artifact, receipt and hashes. QC is permitted only after PM artifact audit PASS. Keep the two authorizations, tags, workflows, runs, artifacts and QC decisions independent.

### Governing invariant and evidence discipline

For an unknown prior request, preserve the exact RequestId + ConversationId + LeaseId + DispatchId linkage. Phase A means outcome reconciled but no no-retry acknowledgement exists; the global lane stays blocked and the user decision is still required. Phase B means the exact global Boolean-true no-retry acknowledgement is durable; automatic conversation/archive/linked-campaign finalization must complete without asking for a second phrase. Release is last, only after exact identity, unique acknowledgement, ordered status history, matching metadata/archive and any linked RPG campaign are re-read and verified. Any failure, ambiguity, contradiction or partial persistence stays blocked and fail-closed. The full eight-field lease fence also includes OwnerPid, OwnerThreadId, OwnerProcessStartTimeUtc and PayloadSha256.

Mandatory Option C remains: Implementation bounded order → independent Engineering review of exact SHA → fresh PM exact-head preflight → separate CI/package authorization → PM artifact audit → independent QC → any target action only under its own authorization. No approval transfers to a new SHA. Static review, Windows PowerShell 5.1 parsing/tests, CI/package evidence and target validation are distinct evidence levels. Failed tags/runs are immutable. No issue's approval, tag or branch state transfers to the other issue.

### Where the future PM should look

- **First:** this file for current queue/gates; re-fetch the live `main` SHA and both issue branch heads before acting.
- **Issue #45:** use the history map above, especially #8274687615 (invariant/scope), #8280689045 (failed run audit), #8280930554 (test-only order), and #8281456816 (current PM preflight).
- **Issue #40:** use #8280790206 (source/test order), #8281089681 (stale workflow count and exact correction), #8281367241 (workflow child), #8281439417 (Engineering PASS), and #8281582627 (PM preflight PASS).
- **Broader architecture, hardware, model, RAG and RPG requirements:** read `GENERAL_NEW_HIRE_ONBOARDING.md` and `LocalAI/Documentation/LOCALAI_SHARED_CHAT_CONTEXT.md`; the latter is older shared-chat context, not a live authorization source.
- The previously referenced `CONTINUITY_CONTEXT.md` is not present in the verified current `main` tree. Do not invent or rely on that path. This PM state is the canonical PM handover.

## 1. Authority and source hierarchy

Use this order when reconciling conflicting project information:

1. The user's latest explicit decisions and approvals.
2. Live GitHub source, branch refs, commits, PR descriptions, PR comments/reviews, workflow results and exact file/blob identities.
3. This live PM state and any later PM order recorded in GitHub.
4. Target-machine evidence supplied by the user, including exact local hashes, logs, installer results, runtime responses and benchmark outputs. GitHub source does not prove local installation.
5. [GENERAL_NEW_HIRE_ONBOARDING.md](GENERAL_NEW_HIRE_ONBOARDING.md) for project mission, durable requirements, architecture, role boundaries, machine/model context and wider historical decisions.
6. [LOCALAI_SHARED_CHAT_CONTEXT.md](../../LocalAI/Documentation/LOCALAI_SHARED_CHAT_CONTEXT.md) and preserved archives for older shared-chat background, subject to their stated cutoffs.
7. Earlier assistant proposals are not authorization unless explicitly adopted by the user or formally issued by the PM.

Label statements as confirmed, user-reported, inferred, planned, untested or superseded. Never promote a static check, synthetic test or CI result into a target-machine PASS.

## 2. Historical First-RC PM snapshot (2026-12-28; preserve as background)

### Controlling First-RC status

The controlling status is PM Decisions 31–36 and FRC-IMPL-001/002/003 in [Issue #5](https://github.com/ianbencher-hash/localai/issues/5). These later decisions supersede the December 26 launcher-suppression order below as the current active work direction.

- **PM31** accepted the reconciled first-RC architecture as the implementation baseline. This is not target qualification, merge permission or release acceptance: [comment 8158558491](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8158558491).
- **FRC-IMPL-001** authorized one First-RC Implementation workstream for bounded source work, disposable CI and offline artifact preparation, with one accountable integration owner: [comment 8158574916](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8158574916).
- **PM32** froze PR #26 broad expansion, separated the package correction from Gateway evidence integrity and PipelineRunner, and retained workstation/target qualification under PM/user control: [comment 8160472701](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8160472701).
- **FRC-IMPL-002** authorized only the isolated six-file packaging correction: [comment 8160477946](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8160477946).
- **PM33** accepted that narrow packaging deliverable and its canonical PR-event artifact. PR #27 remains draft/unmerged: [comment 8161186536](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161186536).
- **PM34** accepted Stage 0 only as a read-only observation set. Readiness remains **SETUP REQUIRED / NOT QUALIFIED**. It explicitly prohibits further workstation operations: [comment 8161365181](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161365181).
- The user-context reconciliation records the nested Qwen3.6 path, prior RustingStrata success and Kobold screenshot/Jinja clarification: [comment 8161548166](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161548166).
- **PM35** completed source-side reconciliation of all ten required Stage 0 hash observations: nine source/config files match exact PR16/PR26 source bytes after Windows CRLF conversion; the installed KoboldCpp v1.126.2 executable matches the official upstream asset size and SHA-256. This does not establish the Kobold model/profile/preset/template fallback envelope: [comment 8162909007](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8162909007).
- **FRC-IMPL-003** separately authorized Gateway signed-evidence integrity source/CI work under the existing single integration owner: [comment 8162909659](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8162909659). Draft PR #29 is based on frozen PR26 head; see exact-head CI result below and pending PM review.
- **PM36** retires the December 20/28 standalone screenshot settings and one-off comparisons as First-RC qualification inputs. Do not recover their unidentified model/RunId or reproduce those settings. Fresh generated benchmark-matrix runs are authoritative and must carry exact per-run model/runtime/startup-profile/sampler/scenario/context/output provenance. The user-supplied 17-profile ZIP is candidate matrix seed material, not benchmark results or target hash verification: [comment 8163619738](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8163619738).

### First-RC next action at the 2026-12-28 snapshot (revalidate live)

**Obtain the FRC-IMPL-003 implementation handoff and complete PM review of PR #29**. Current head is `28dead214693e4c0adade6662e49fef3f0b7d0c0`, based on frozen PR26 head `2274c5906a6f2b9a7bb4f83d54fb7296d2803375`. Exact-head Windows PowerShell 5.1 run #52381019776 passed (48 + 46 + 7 + 40 assertions). CI uses a deterministic signer/chain seam; the actual production X.509 offline-revocation verifier and target WFP enforcement still require target-specific evidence.

After Gateway contract acceptance, dispatch the separate PipelineRunner/HGC/P6-B/Broker integration package. That package should make the generated benchmark matrix the authoritative qualification source, with many serial jobs where quality requires them, per-run exact model/runtime/profile/preset/scenario provenance, durable checkpoints, safe recovery, deterministic checks and semantic adjudication. The one-generation host lane remains a concurrency/stability boundary, not a limit on sequential reasoning stages or total overnight job count.

**PM36 supersedes PM35's historical Kobold screenshot recovery gate.** The unidentified model behind old standalone screenshots and their old single-run settings need not be recovered. The user's recollection is that these runs were outside LocalAI; retire them from First-RC qualification and keep them only as read-only historical material. Do not reproduce Jinja-on, the 16k standalone settings or the old sampler values.

The user-supplied profile ZIP contains seven per-model starter startup profiles and ten context variants (five `CONTROL-CTX3072`, five `SPEC-A-CTX6144`). Treat them as candidate seeds, not accepted target hashes or qualification results. The canonical main-branch standalone queue currently contains 60 completed records (37 Completed, 23 CompletedWithWarnings). The separate 80-job nightly revision is still a draft specification and has not been installed/preflighted. Preserve the separately prepared 72-job campaign unchanged. Do not equate the legacy standalone benchmark runner with the protected first-RC HGC/Broker route.

FRC-IMPL-003 remains source/CI only. PR #29's inherited workflow still packages four files; the accepted six-file offline package remains PR #27 artifact #18079755668 / run #52363784488. After Gateway acceptance, activate the separate PipelineRunner/HGC/P6-B/Broker integration. No target WFP operation, runtime launch, model/profile/config modification, workstation scan, campaign reset, protected PR merge/release or 72-hour acceptance demo is authorized by FRC-IMPL-003/PM36. The 72-hour clock has not started.

### Accepted package versus unqualified system

- PR #27 head `ddfcfa8aa095caec1c5ea356f260381a2c73de36`, stacked on frozen PR #26 head `2274c5906a6f2b9a7bb4f83d54fb7296d2803375`, changes exactly one workflow file. PM33 accepted only this packaging correction and its PR-event artifact.
- Canonical PR-event artifact is #18079755668 from successful pull_request run #52363784488; do not substitute push-event artifact #18079935147.
- PR #26 broad source package remains frozen, draft and unaccepted as a complete implementation. Its Gateway evidence check validates signed metadata/hash syntax but does not yet resolve and recompute underlying positive/negative evidence bytes.
- PipelineRunner integration was not committed in PR #26. Any previous local attempt remains unreviewable until its exact worktree diff/status is supplied.
- **FRC-IMPL-003 is active** on [PR #29](https://github.com/ianbencher-hash/localai/pull/29), open/draft/unmerged at `e4b3812786fb7187db62b06098ba77f375467b39`, based directly on frozen PR #26. It is source/CI only and awaits Windows CI plus PM review; it is not a target WFP pass or acceptance. PipelineRunner remains sequenced after PM acceptance of the Gateway evidence contract.
- No target qualification or release is authorized. No protected implementation PR is authorized to merge; documentation PR #28 is separately authorized for review and merge.

### User-reported and historical target context

- Qwen3.6 GGUF was reported at `C:\LocalAI\Models\GGUF\Qwen3.6-35B-A3B-UD-Q2_K_XL\Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`. Stage 0 checked a different, non-nested path. The nested file is **user-reported present; exact local bytes/hash not independently verified**.
- RustingStrata v1.8.9 executable SHA-256 was verified by Stage 0 against its pin. The user confirms it had previously worked; historical smoke RunId `20261225_064253_897_debbbe0a` is transport/completion evidence, not semantic qualification.
- KoboldCpp screenshots are historical. Standard startup has Jinja off; it was manually enabled for an experiment whose model/purpose remain unknown. Do not infer model identity from similar sampler values.
- The project contains distinct per-model generation sampler profiles and LocalAI per-model startup/load profiles. Do not conflate them.

### Historical December 26 order

The following December 26 launcher-suppression assignment is preserved for audit history only. It is **not the current active directive** and must not be resumed without a later explicit PM order.

### Work order: Preserve the Legacy Workbench Menu Suppression

**Status: PM-issued, source-only implementation assignment.**  
**Issued:** 2026-12-26  
**Executioner receipt/start:** Not yet confirmed in this record.  
**Review gate:** Stop after opening a narrowly scoped PR. No merge or target operation is authorized.

The controlling assignment is the user's supplied work order titled **“Proposed Executioner Work Order: Preserve the Legacy Workbench Menu Suppression”**, now adopted by the PM as the current Executioner task. Its scope is unchanged:

- Start from the latest freshly verified canonical `main` SHA at task start, on a narrow feature branch. Do not stack onto PR #7 or #8.
- Port only the intended case-insensitive suppression behavior into the currently tracked `Launcher/Core/Launcher.ps1`; do not replace the tracked source with the older local file.
- Hide only module ID `standalone-model-benchmarks` from the visible discovered-module list, log the action, and preserve its installed files and evidence unchanged.
- Add behavior-level regression coverage in a disposable synthetic workspace. Prove the intended module is hidden, ordinary modules remain unchanged, matching is case-insensitive and exact, preserved files/hashes do not change, logging occurs, and existing disabled-module, invalid-manifest and path-containment behavior remains unchanged.
- Parse changed PowerShell sources under Windows PowerShell 5.1. Add or reuse CI that exercises behavior, not just textual presence.
- Deliver exact diff, test/parse evidence, before/after hashes, base/head SHAs and a concise source-only PR. Stop for PM review.

**Explicitly not authorized:** merge; target installation or BAT execution; runtime start/stop; model load or inference; benchmark or queue execution/release; preset promotion; any change to the legacy Workbench v0.17.0 runner/module pair, queue state, logs, archives or benchmark evidence; changes to the Execution Campaign installer/package/baselines; changes to PipelineRunner files; Qwen3.6/Qwen4/RustingStrata changes; access/write to `E:\RAG`; driver, fan, BIOS, OMEN Gaming Hub, global power-setting or hardware changes.

### Source identities to re-verify, not blindly overwrite

Five-file reconciliation on 2026-12-26 established:

- Tracked `Launcher/Core/Launcher.ps1` blob on the referenced main/PR7/PR8 baseline: `eed682bfc9f564fae95204145f4e55776704accf`.
- Supplied local patched launcher Git blob: `ce67ef38bca18732baa1c3719dd4634f4b5d0d27`.
- Supplied local patched launcher SHA-256: `b6300b3ed447bfb55147d355eabe155587b17eb8e5b0367d2e1b722d8b741105`.

The local patch's substantive behavior is a case-insensitive skip for exactly `standalone-model-benchmarks` inside `Get-DiscoveredModules`, after manifest identity validation and before entry-point path resolution. It writes a log entry and continues discovery. Re-fetch all relevant source and refs at task start; these hashes are evidence identities, not overwrite permission.

## 3. Separate follow-up, not part of the active order

The supplied `Launcher/Modules/PipelineRunner/module.json` is an older manifest than the PR7/PR8 base manifest. The PR branch manifest adds `SelectedModelConfiguration.ps1` and `ThermalPacing.ps1` under `RequiredPaths`; the existing Execution Campaign installer checks manifest existence but does not hash or update it.

Known reconciliation identities:

- Default-main manifest blob at the 2026-12-26 source review: `998ef2fa42a3021b562fd71928b94337a01f7d5d`.
- PR7/PR8-base manifest blob: `701cb6705240926ee3095d9878f5db126b23a232`.
- Supplied older local manifest blob: `2075f2d37ab5fe8d5e54146121588f224dac3bfa`.

A manifest-only synchronization/package task may be warranted, but it needs its own exact-baseline recognition, payload ownership, disposable installer test and PM order. **Do not fold it into the launcher suppression task.** The supplied `PipelineRunner/run.ps1` matches the relevant PR7 base after CRLF-to-LF normalization; PR8 owns its StrictMode-safe runner change through the existing installer path. Do not patch it independently.

## 4. Historical GitHub snapshot (checked 2026-12-26; re-fetch before action)

The following refs were checked live on 2026-12-26 immediately before this PM-state record was created. Recheck before acting.

| Resource | State at review | Identity / significance |
|---|---|---|
| `main` | Current canonical default branch | SHA before this PM-state-only documentation commit: `7e4764ae7cb26f31debb9ca440d52af37dd91248`. |
| [PR #7](https://github.com/ianbencher-hash/localai/pull/7) | Open, unmerged | `execution-campaign-v0.5-clean-main` at `8d164b4fb2d58fef83e7d5c836360f0c6932871d`; based on the prior main snapshot. Accepted for integration in the recorded PM history, but not merged. Do not merge or rewrite it as part of the current task. |
| [PR #8](https://github.com/ianbencher-hash/localai/pull/8) | Open, unmerged | `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`, based on PR #7 head. It prepares a Qwen3.6/RustingStrata semantic pilot; this does not authorize target install, runtime start, inference, queue release, pilot execution, matrix release or merge. |
| [PR #9](https://github.com/ianbencher-hash/localai/pull/9) | Open draft, unmerged | `project-continuity-context-2026-12-26` at `21db6c4f289e1340f3938fd204bb5122aa328a43`, based on the prior main snapshot. Documentation-only continuity context. It is not the live PM-state file; this PM state is on `main`. |

The PM-state creation is documentation-only. It does not authorize or imply merge of PR #7, #8 or #9, and does not install or modify anything on the target machine.

## 5. Architecture and protected boundaries

- The Standalone Model Benchmark Workbench v0.17.0 is protected legacy infrastructure for the original model-centred KoboldCpp benchmark environment.
- Current Benchmark Campaigns is the ordinary menu route. The desired launcher suppression hides the legacy Workbench menu entry only; it does not remove or rewrite the Workbench.
- Qwen3.6 and Qwen4 use separate RustingStrata paths. They are not to be added to the legacy Workbench.
- Qwen4 must first work and be benchmarked through its existing RustingStrata route. General-launcher integration is a later milestone.
- Keep KoboldCpp and RustingStrata process/runtime ownership separate and explicit.
- Do not access or write `E:\RAG` without explicit authorization.
- Preserve user approval gates for target installation/update, reboot, live runtime/inference, semantic pilot or queue/matrix release, model/preset promotion and merges where required.
- Keep sustained CPU work bounded and thermally safe. Do not casually alter OMEN Gaming Hub, drivers, fans, BIOS or global power settings.

## 6. Superseded or non-controlling proposals

- The previously floated “Phase 2A Qwen3.6 lifecycle regression” proposal was withdrawn and is **not** the current Executioner task.
- The broader historical PM recovery programme and its Qwen/RustingStrata, thermal, legacy 42-request and decluttering workstreams remain background unless a later PM order explicitly reactivates a specific item.
- Qwen3.6's successful three-repetition technical smoke is transport/completion evidence only, not semantic qualification. The seven-request semantic pilot remains a separately gated lane; no execution authority is inferred from PR #8.
- The archived 80-run standalone suite and 18-cell screen are not to be rerun merely because of this work order.
- PR #7 / #8 acceptance history does not equal merge permission.

## 7. Update and handoff protocol

After every PM/continuity response that adds or changes materially relevant project information, update this file with the new fact, decision, status, authorization, evidence or next action. Do not create noise for purely conversational turns.

For other participating chats:

- The Executioner should report branch/base/head SHAs, exact files changed, test/CI evidence, before/after preservation hashes and remaining blockers, then stop at the PM review gate.
- The Benchmark Reviewer should independently assess benchmark evidence and should not implement launcher or installer changes.
- Any continuity chat should read this file first, verify live GitHub, retrieve newer controlling PR comments/orders and preserve explicit distinctions between proposal, authorization, source validation, target installation and qualification.

Never let an assistant-generated proposal silently become a PM order. Record supersession explicitly. Keep this document public-safe; do not add private conversation exports, credentials, personal details, target workspace contents, RAG data, raw benchmark payloads or model assets.
