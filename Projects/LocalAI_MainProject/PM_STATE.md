# LocalAI Project Manager State

**Live status snapshot:** 2027-01-01 (Issue #40 PM exact-head preflight; verify live refs before action)  
**Repository:** [ianbencher-hash/localai](https://github.com/ianbencher-hash/localai)  
**Canonical file:** `Projects/LocalAI_MainProject/PM_STATE.md` on `main`  
**Purpose:** Current PM control record for continuity chats and participating project roles. The Git history of this file records state changes. This is public-safe project information, not a conversation transcript.
**New-hire guide:** [GENERAL_NEW_HIRE_ONBOARDING.md](GENERAL_NEW_HIRE_ONBOARDING.md) — consolidated project mission, historical requirements, machine/model context, architectural direction, role boundaries and current First-RC stop conditions.

> **New-session instruction:** Read this file from the live `main` branch before proposing or executing LocalAI work. Then verify the current `main` SHA, relevant branch heads, PR status/comments, and any newer user decisions. Do not treat this dated snapshot as proof of target-machine state. Update this file whenever a PM response or decision changes project scope, status, authorization, evidence, risks, or next action.


## 0. Active PM-to-PM handover — 2027-01-01, continuity chat 26

**Live documentation update:** Issue #40's bounded correction is delivered, independently Engineering-PASSed and has passed fresh PM exact-head preflight. Exact live branch head is `7bdb384ea371ece83f4688229064384b3ed9afa2`, sole parent `d38aefbe25716c4acb172a887685671038ae4e20`. PM formal disposition is comment [#8284872432](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284872432). No tests, parsing, CI, new tag, package or artifact action is authorized. This section supersedes the earlier #40 gate wording below where they conflict.

### Current queue

**Issue #40 remains the sole active workstream. The live branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01` is at exact head `7bdb384ea371ece83f4688229064384b3ed9afa2`, sole parent `d38aefbe25716c4acb172a887685671038ae4e20`. Implementation correction order #8284337662 was satisfied: one child, exactly two authorized paths; direct compare 1/0/1 and cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16` 14/0/14 with the exact original nine-path set. Engineering static PASS #8284735821 and PM formal exact-head preflight PASS #8284872432. Seven protected Qwen blobs match the approved ancestor; accepted baseline remains pinned at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`. Failed tag `rpg-shared-core-pm-ci-20270101-06` and run #53155286294 remain immutable. Candidate has zero Actions runs and no status checks. No PowerShell parsing, tests or CI ran; no CI/tag/package/artifact action is authorized. Any future CI requires a separate PM authorization and a newly checked tag name/local and remote absence. Issue #45 remains queued second and inactive. One Implementation owner only.**

#### Issue #40 — implementation delivered; two-commit deviation accepted for review only

- Branch: `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`
- Required order parent: `7f83d74660c5cf3e009fdbc4884d84e649da83b1`
- Functional commit: `f3a022414a587ade2bb22d9e03bf6384bd1b8d0e`, sole parent is the required order parent.
- Cleanup child / exact final branch head: `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`, sole parent is the functional commit.
- Implementation handoff: [#8282408586](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282408586).
- PM disposition and Engineering handoff: [#8282544052](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282544052).

- **Engineering PASS:** [#8282679957](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282679957), static source/test review only; no PowerShell host or tests executed.
- **Fresh PM preflight:** [#8282756195](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282756195), **CHANGES REQUIRED**. Candidate `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba` is 12 commits ahead of `b98f9da4ac6b881af39be66bc762961814f37e16`, while the workflow still requires 10. The prior tag-guard predecessor `7f83d74660c5cf3e009fdbc4884d84e649da83b1` was 10 ahead. A new one-commit workflow correction will be commit 13.
- **Current authorized correction:** same branch, exact parent `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`, exactly one permitted path `.github/workflows/test-baseline-qwen-chat-rpg.yml`. Change only `ahead_by` expectation 10 → 13 and its diagnostic “ten-commit” → “thirteen-commit”; retain `behind_by -eq 0`, source ancestor, exact nine-path allowlist, all baseline/protected-payload/package-only checks and other workflow behavior.
- **Workflow correction delivered / PM verification:** exact branch head `d38aefbe25716c4acb172a887685671038ae4e20`, sole parent `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`; exact one-file direct compare (1 ahead / 0 behind; workflow only; +2/-2); cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16` is 13 ahead / 0 behind across exactly the same nine-path allowlist. The full commit diff contains only the authorized `ahead_by` 10 → 13 and diagnostic ten-commit → thirteen-commit substitutions.
- Seven protected Qwen payload blobs remain byte-identical to the approved ancestor; accepted baseline branch remains pinned to `4fec072e6a7696074ccc14cc88c2d9d76919d95d`. Exact-SHA Actions query returned zero runs and combined status has no checks. Remote tag `rpg-shared-core-pm-ci-20270101-06` is absent; local tag state remains unknown. Tag `-05` and failed run #53142943055 remain immutable.
- **Independent workflow Engineering PASS:** [#8283324448](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283324448), static workflow review only; no YAML/PowerShell parsing, tests or CI execution.
- **PM formal exact-head preflight PASS:** [#8283473646](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283473646). Fresh branch read-back equals `d38aefbe25716c4acb172a887685671038ae4e20`; raw commit metadata confirms sole parent `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`; direct compare 1/0/1 and workflow-only (+2/-2); cumulative compare 13/0/13 with exact nine paths. Candidate workflow blob `dd28997565b2f0dcd9a143645007c9cd50f4f2ae` reverses to parent blob `5fe36e61752ecd24e989c757d90461a71262c13a` byte-for-byte after reversing only the two authorized substitutions. Seven protected Qwen payloads match the fixed ancestor; accepted baseline branch remains pinned to `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- Exact-SHA all-event Actions query: 0 runs; combined status: no checks. Remote proposed tag `rpg-shared-core-pm-ci-20270101-06` is absent. **Owner reports local tags suffixes -01 through -05 only, so -06 is owner-confirmed absent locally (not directly inspectable by PM).** Failed tag `-05` and run #53142943055 remain immutable.
- **Separate CI/tag authorization:** [#8283715664](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283715664). Exactly one annotated tag `rpg-shared-core-pm-ci-20270101-06` was created and pushed targeting exact SHA `d38aefbe25716c4acb172a887685671038ae4e20`. Tag object: `91ec25b755442984a2e10efd4d63b707e6a5af8c`; it is annotated and dereferences to the required commit.
- **Completed failed run:** [Actions run #53155286294](https://github.com/ianbencher-hash/localai/actions/runs/53155286294), event `push`, exact head SHA `d38aefbe25716c4acb172a887685671038ae4e20`, tag `rpg-shared-core-pm-ci-20270101-06`, attempt 1; job ID `164603420843`. Steps: setup PASS, exact checkout PASS, Windows PowerShell 5.1 parser/source/module/pipeline PASS. `Test-Qwen36ChatPersistence.ps1` PASS (225 assertions). `Test-Qwen36RpgCampaign.ps1` fails because the shared `Test-LocalAIRpgCrossMode.ps1` stops at line 695: `Projection source reader preserves a one-item record SourceEventIds list.` Test entry is `Test-Qwen36RpgCampaign.ps1:566`. Installer tests, package build, artifact upload, PM101 source-boundary and PR8 source-boundary checks were skipped. Artifact query returned zero artifacts; no package or SHA-256 receipt exists.
- **PM CI audit / diagnosis-only order:** [#8283797374](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283797374).
- **Completed diagnosis:** [#8284147659](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284147659). Root cause accepted: direct assignment of one enumerable PowerShell pipeline output produces a scalar string; indexing `[0]` reads its first character. Existing production consumers normalize the helper output with `@(...)`. The two one-item test assignments at lines 694 and 700 require normalization; do not modify the shared helper.
- **PM scope decisions:** historical semantic source-reference validation during committed-event replay is deferred to separate hardening with an explicit historical-ledger compatibility policy. Duplicate IDs within one newly submitted proposal should be rejected at proposal validation, consistent with the TurnRequest uniqueness contract, but that change is deferred to separate scope. Global de-duplication across different projection records remains valid.
- **Current correction order:** [#8284337662](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284337662). Required sole parent/current head `d38aefbe25716c4acb172a887685671038ae4e20`; one normal child commit only; exactly two paths: `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1` and `.github/workflows/test-baseline-qwen-chat-rpg.yml`. Normalize only `$oneFactReferences` and `$oneBalanceReferences` assignments with `@(...)`, leaving assertions unchanged. In the same commit update the shared-tag guard 13 → 14 and diagnostic thirteen-commit → fourteen-commit. Preserve behind-by zero and all guard boundaries. Direct compare after delivery: 1 ahead / 0 behind / 1 commit / exactly two paths. Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16`: 14 ahead / 0 behind with exactly the original nine unique paths.
- After delivery: independent Engineering review and fresh PM preflight. No test execution, CI, tag, rerun, retry, package/artifact or QC work is authorized by the correction order. Tag `-06` and run #53155286294 remain immutable; Issue #45 remains queued second and inactive.

The correction order required one normal child commit. Implementation instead delivered two normal linear commits. PM accepts this as a **bounded process deviation for Engineering review only**, not literal compliance and not functional acceptance. Commit 1 is the commissioned correction. Commit 2 changes only the already-permitted `RpgCampaignCore.ps1` path, restoring incidental variable names without altering the new resolver; the test file is unchanged from commit 1. Both commits remain intact. No amend/rebase/force-push/history rewrite is authorized or needed.

Fresh PM scope verification:
- Direct compare from required order parent: 2 ahead / 0 behind / 2 commits; exactly `RpgCampaignCore.ps1` and `Test-LocalAIRpgCrossMode.ps1`.
- Cumulative compare from Engineering-PASS ancestor `b98f9da4ac6b881af39be66bc762961814f37e16`: 12 ahead / 0 behind / 12 commits; exactly the original nine-path allowlist, no additional path.
- Live branch read-back equals `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`.
- Push/PR workflow-run queries and combined status for final SHA returned no runs/statuses.

PM's static source review found the intended invariant is applied at proposal validation, locked pre-append validation, and event replay. Canonical ordered-dictionary records are enforced; the complete collection must contain exactly one matching ThreadId and it must be Open; only that exact target is mutated. The commit writer rebuilds from the authoritative event ledger and revalidates while holding the campaign mutex before append. Tests cover duplicate/non-Open identities, no mutation/no append, malformed ledger replay, unrelated-record preservation, and persisted Add/Store/Confirm/Resolve/replay/cache-rebuild lifecycles for both Qwen and Legacy synthetic campaigns.

**Validation boundary:** Implementation reports no `powershell.exe` or `pwsh` in its environment. Windows PowerShell 5.1 parsing and tests were not executed. Static checks are not runtime/test evidence.

**Current state:** tag creation/push completed within #8283715664. Exact tag object `91ec25b755442984a2e10efd4d63b707e6a5af8c` dereferences to `d38aefbe25716c4acb172a887685671038ae4e20`. Run #53155286294 attempt 1 failed on the single-item SourceEventIds test-shape assertion; chat/persistence (225 assertions) and Windows PowerShell 5.1 parser/source/module checks passed. Installer/package/artifact steps were skipped. Diagnosis #8284147659 is accepted. Current correction is authorized only under #8284337662, two paths and one child commit. No test execution, new tag, dispatch, rerun, retry or package/artifact work. Tag -06 and run #53155286294 remain immutable; failed tag -05/run #53142943055 also remain immutable.

#### Issue #45 — diagnosis accepted; queued second, not authorized

- Branch: `v016-lease-legacy-admission-compat-2027-01-01`
- Exact source: `5b6ce0e86ed4d48c29e554a76628de29e0568cff`
- Failed tag: `v0.1.6-pm-ci-20270101-22`; failed run [#53142839517](https://github.com/ianbencher-hash/localai/actions/runs/53142839517).
- Accepted diagnosis and reserved three-path correction boundary: [#8282039088](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282039088) and PM sequencing decision [#8282158082](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282158082).

The defect is in consumers of intentionally sparse Busy/Free recovery results, not the Busy helper. Busy must not read active identity outside the mutex or invent identity. Free has no previous lease identity and must pass through the existing mutex-reacquiring stale-request classifier. The display path must not combine a Busy/Free result with a later unprotected active.json snapshot. Preserve the eight-field identity fence and Phase A/Phase B/no-retry/archive/campaign finalization semantics.

Reserved future paths (not yet authorized):
1. `LocalAI/Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1`
2. `Tests/Baseline/Test-Qwen36ChatPersistence.ps1`
3. `Tests/Baseline/Test-Qwen36RpgCampaign.ps1`

Do not activate #45 until #40 clears its remaining separately authorized CI/package, PM artifact-audit and independent QC gates, and PM explicitly advances the queue. One Implementation owner only.

### Continuity/history note for the next PM

Read this current section first, then verify live main, issue branch heads, tags and runs. For #40's full story, use:
- #8280790206 original source/test order and first empty-collection failure.
- #8281089681 stale workflow-count blocker and one-file workflow correction order.
- #8281367241 workflow-only implementation handoff.
- #8281439417 Engineering PASS on that workflow child.
- #8281582627 PM preflight PASS before tag -05.
- #8281784273 CI audit for tag -05 failure.
- #8281931795 implementation diagnosis distinguishing fixture shape from production projection contract.
- #8282153844 bounded source/test correction order.
- #8282756195 workflow-count blocker and exact workflow-only correction order.
- #8283259250 verified workflow-child handoff to independent Engineering review.
- #8283324448 independent Engineering PASS for exact workflow-child SHA `d38aefbe25716c4acb172a887685671038ae4e20`.
- #8283473646 fresh PM formal exact-head preflight PASS.
- #8283715664 separate one-tag / one-push-triggered-run CI, test, package and artifact-upload authorization; owner local absence check recorded.
- #8282408586 implementation handoff with the two-commit deviation.
- #8282544052 PM disposition and exact Engineering handoff.

For #45, use #8281777096 CI audit, #8282039088 full recovery result/caller diagnosis, and #8282158082 PM acceptance/sequencing. Do not treat the prior PM preflight of the earlier #45 candidate as authorization for the future correction.

The project-wide background remains in `GENERAL_NEW_HIRE_ONBOARDING.md` (non-main historical branch `pm/new-hire-onboarding-2026-12-28` is the original full onboarding source) and `LocalAI/Documentation/LOCALAI_SHARED_CHAT_CONTEXT.md` (older shared-chat background, not authorization). The canonical PM control record is this file on main.

---

## 0. Active PM-to-PM handover — 2027-01-01

**This is the current cross-issue queue snapshot.** Re-fetch every branch, commit, comment, workflow and tag before acting. Exact live GitHub refs and the latest controlling comments outrank this document. The First-RC section dated 2026-12-28 below is historical context, not the active ordering for Issues #40 and #45.

### Current queue and gate state

#### Issue #40 — correction authorized; sole active Implementation slot

- **Purpose:** shared RPG campaign core and cross-mode baseline workflow.
- **Branch:** `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`
- **Current exact head / required parent for next child:** `7f83d74660c5cf3e009fdbc4884d84e649da83b1` (rechecked against live branch when sequencing order was issued).
- **Previous sole parent:** `7b88e2fcbb28f02bb116f874296f86dc140de01b`.
- **Accepted baseline branch/SHA:** `baseline-qwen-chat-rpg-2026-12-29` / `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- **Engineering-PASS source ancestor:** `b98f9da4ac6b881af39be66bc762961814f37e16`.
- **Failed immutable annotated tag:** `rpg-shared-core-pm-ci-20270101-05`, tag object `02b068ee70f5d27a6829a302da21674f1db9e28e`, targeting the exact current head.
- **Failed push run:** [#53142943055](https://github.com/ianbencher-hash/localai/actions/runs/53142943055), attempt 1; workflow `.github/workflows/test-baseline-qwen-chat-rpg.yml`, ID 473526227; job `windows-powershell-51`, ID 164564619202.
- **Original source/test order:** [#8280790206](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8280790206); **workflow-only correction order:** [#8281089681](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281089681).
- **Implementation handoffs:** [#8280957047](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8280957047) and [#8281367241](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281367241); **Engineering PASS reviews:** [#8281039588](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281039588) and [#8281439417](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281439417); **PM formal preflight:** [#8281582627](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281582627).
- **CI audit and diagnosis:** [#8281784273](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281784273) and implementation diagnosis [#8281931795](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281931795).
- **Current bounded correction order:** [#8282153844](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282153844).

**PM assessment:** The CI failure is a test-fixture mismatch against the de facto event-sourced projection record contract, not a demonstrated production failure. Canonical `AddUnresolvedThread` replay creates ordered-dictionary records; the failed direct helper fixture supplied PSCustomObjects missing the fields Resolve adds. The saved projection cache is rebuilt from the authoritative ledger and is not the mutable replay input.

The diagnosis also identified a connected identity invariant: Resolve validation requires exactly one open record with the requested ThreadId, while the mutator updates every record with that ID, including a previously resolved entry. The correction must enforce one unique record across the complete collection, require that record to be Open, and mutate only that exact record. This is included so the work does not stop at replacing the failing fixture.

**Active Option C Stage 1 — Implementation**

- **Required parent:** `7f83d74660c5cf3e009fdbc4884d84e649da83b1`.
- **Permitted paths (exactly):**
  1. `LocalAI/Launcher/Engine/RpgCampaignCore.ps1`
  2. `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`

Keep the de facto ordered-dictionary item representation; do not widen production mutation to arbitrary PSCustomObject objects merely to fit a synthetic fixture. Validate exactly one total matching ThreadId and require that record to be Open at both proposal validation and commit/replay. Reject duplicate IDs, including one Open plus one Resolved, before mutation; update only the exact validated target. Direct tests must assert Status, exact `ResolvedAtUtc`, exact `ResolutionSourceEventIds`, and unchanged unrelated thread fields/order.

Add persisted Add → Store → Confirm → ledger replay → Resolve → Store → Confirm → fresh replay/cache-reconstruction coverage for both Qwen and Legacy synthetic campaigns in the shared cross-mode test. Verify durable proposal/event identity, resolution attribution and cache rebuild. Preserve existing collection-shape cases, exact evidence checks, user confirmation, stable ProposalId idempotence, append-only identity and source references.

The existing `Test-Qwen36RpgCampaign.ps1` invokes this shared cross-mode test in CI; do not change the caller or permitted path set.

**Handback:** exact child SHA and sole parent; direct/cumulative path sets; source/test route and object-shape contract; append/replay/cache side-effect analysis; complete test list and actual results. Clearly distinguish static review from executed Windows PowerShell 5.1 tests.

Then independent Engineering review of that exact SHA → fresh PM exact-head preflight. Later CI/package authorization, artifact audit and independent QC each require separate PM authorization.

**No CI rerun, workflow dispatch, tag, package, artifact, QC, merge, release or target operation is authorized now.** Tag -05 and run #53142943055 remain immutable failed evidence.

#### Issue #45 — diagnosis accepted; second Implementation slot queued

- **Purpose:** Qwen3.6 abandoned interactive lease recovery and RPG state reconciliation, especially Phase A/Phase B acknowledgement boundaries, exact identity fencing and safe admission.
- **Branch:** `v016-lease-legacy-admission-compat-2027-01-01`
- **Exact source:** `5b6ce0e86ed4d48c29e554a76628de29e0568cff`
- **Previous parent:** `164b7252a446d44b17e0101931ffa4f0698b3eef`.
- **Failed immutable annotated tag:** `v0.1.6-pm-ci-20270101-22`; tag object `af35ae42effc1db897b71aca7c868519faedae39`, targeting the exact source.
- **Failed push run:** [#53142839517](https://github.com/ianbencher-hash/localai/actions/runs/53142839517), attempt 1; workflow `.github/workflows/test-rpg-demo-v016.yml`, ID 475631629; job `windows-powershell-51`, ID 164564282110.
- **Original five-path order:** [#8274687615](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8274687615); **test-only correction order:** [#8280930554](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280930554).
- **Implementation handoff:** [#8281074175](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281074175); **PM preliminary check:** [#8281153341](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281153341); **Engineering static PASS:** [#8281347354](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281347354); **PM formal preflight:** [#8281456816](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281456816).
- **CI audit / diagnosis-only commission:** [#8281777096](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281777096); **implementation diagnosis:** [#8282039088](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282039088); **PM diagnosis acceptance and sequencing:** [#8282158082](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282158082).

**PM assessment:** The Busy helper behavior is correct and must remain lock-safe: when the mutex is unavailable, no active identity is read and no prior identity may be inferred. The established defect is in result consumers. Pending recovery reads identity fields without checking whether they exist; unresolved-lease display has similar optional-field assumptions and also reads active.json after Busy, outside the mutex, risking a mismatched snapshot. The Free stale-request classifier's mutex reacquisition and no-dispatch proof are sound and must remain.

**Reserved next Option C boundary (not yet authorized):** the diagnosis supports a likely three-path correction, to be issued only when the single Implementation owner completes Issue #40's Implementation → Engineering → PM preflight gates:

1. `LocalAI/Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1`
2. `Tests/Baseline/Test-Qwen36ChatPersistence.ps1`
3. `Tests/Baseline/Test-Qwen36RpgCampaign.ps1`

One coherent correction should make Busy/Free/phase-specific result consumption property-safe; represent Busy as identity-unavailable without an unprotected active.json read; keep Free classification behind the existing mutex-reacquiring stale-request validator; repair display and acknowledgement UI ordering before dereferencing or printing optional IDs; exercise real helper-to-display/RPG-control integration; and expand multi-process Busy, stale-Free and Free-recheck-race regressions.

Preserve the complete eight-field identity fence (RequestId, ConversationId, LeaseId, DispatchId, OwnerPid, OwnerThreadId, OwnerProcessStartTimeUtc, PayloadSha256), Phase A/Phase B distinctions, no-retry semantics, exact archive/campaign finalization, and admission release/reacquire ordering. Do not invent IDs, widen the lease helper contract without evidence, modify the worker serializer without need, or weaken fail-closed behavior.

**Current authority:** diagnosis accepted and queued only. No Issue #45 source edits, child commit, Engineering commission, CI, tag, package, artifact, QC or target action is authorized yet. Do not begin until Issue #40 clears its PM preflight. Tag -22 and run #53142839517 remain immutable failed evidence.

### Single Implementation owner — sequential issue queue

There is **one Implementation owner**, not two parallel Implementation instances. The Project Owner explicitly clarified this, and the same owner confirmed the issues would be handled sequentially. Keep the owner on one active issue at a time.

1. **Issue #40 is active first.** Its bounded source/test correction is authorized by [#8282153844](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282153844), starting from exact parent `7f83d74660c5cf3e009fdbc4884d84e649da83b1`.
2. **Issue #45 is second.** Its diagnosis is accepted by [#8282158082](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282158082), but the correction is not authorized and must not start until #40's child is delivered, independently reviewed by Engineering, and passes fresh PM exact-head preflight.

Do not create a duplicate/parallel Implementation assignment or allow work on #45 to interleave with #40. A PM-to-PM handoff must preserve this queue explicitly rather than treating two issue diagnoses as two simultaneous assignments.

After #40's Implementation child: independent Engineering review of that exact SHA → PM exact-head preflight. Only then issue the #45 Implementation order. Each issue retains separate CI authorization, artifact audit, QC and final disposition.

Both failed tags/runs remain immutable evidence. Neither produced a package, receipt, artifact or QC candidate. No rerun, retag, replacement tag, workflow dispatch, package/artifact generation, QC or target action is authorized by the diagnoses or current #40 source/test order.

### Issue #45 history map — reconstruct the failure and correction

1. [#8274687615](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8274687615) is the original coherent five-path order and the governing unknown-outcome release invariant.
2. [#8280263027](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280263027) is the first implementation handoff for the abandoned-mutex identity-preservation correction (candidate `164b7252...`); [#8280430214](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280430214) is its Engineering PASS.
3. [#8280556721](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280556721) records the prior PM preflight and one-tag authorization for tag -21. The tag/run failed; [#8280689045](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280689045) is the detailed PM audit and diagnosis-only follow-up.
4. [#8280831251](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280831251) is Implementation's route diagnosis. It distinguishes source-predicted normal Phase B automatic finalization from the unlogged runtime return/state. PM accepted the test-contract conflict, not a proven production defect, in [#8280930554](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8280930554), and authorized exactly one test-file correction.
5. [#8281074175](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281074175), [#8281153341](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281153341), [#8281347354](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281347354), and [#8281456816](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281456816) respectively record implementation, PM preliminary check, Engineering PASS and PM formal preflight.
6. Tag -22 failed in run #53142839517. [#8281777096](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8281777096) is the PM CI audit; [#8282039088](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282039088) is the full recovery result/caller diagnosis; [#8282158082](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282158082) accepts it and queues the correction second.

### Issue #40 history map — reconstruct the cross-mode workflow guard

1. [#8280790206](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8280790206) is the source/test correction order following the empty-collection binding failure.
2. [#8280957047](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8280957047) is the implementation handoff; [#8281039588](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281039588) is Engineering PASS on that source/test child.
3. [#8281089681](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281089681) is the PM preflight blocker: the workflow expected eight commits while the candidate was nine ahead. The authorized workflow-only child becomes commit ten, so its guard must require ten.
4. [#8281367241](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281367241) records the exact workflow-only correction; [#8281439417](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281439417) is Engineering PASS; [#8281582627](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281582627) records PM formal preflight PASS.
5. Tag -05 failed in run #53142943055 after parser/chat tests passed; RPG cross-mode failed on the unresolved-thread object shape. [#8281784273](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281784273) is the PM audit; [#8281931795](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8281931795) is the implementation diagnosis; [#8282153844](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282153844) accepts it and authorizes the bounded source/test correction.


### Governing invariant and evidence discipline

For an unknown prior request, preserve the exact RequestId + ConversationId + LeaseId + DispatchId linkage. Phase A means outcome reconciled but no no-retry acknowledgement exists; the global lane stays blocked and the user decision is still required. Phase B means the exact global Boolean-true no-retry acknowledgement is durable; automatic conversation/archive/linked-campaign finalization must complete without asking for a second phrase. Release is last, only after exact identity, unique acknowledgement, ordered status history, matching metadata/archive and any linked RPG campaign are re-read and verified. Any failure, ambiguity, contradiction or partial persistence stays blocked and fail-closed. The full eight-field lease fence also includes OwnerPid, OwnerThreadId, OwnerProcessStartTimeUtc and PayloadSha256.

Mandatory Option C remains: Implementation bounded order → independent Engineering review of exact SHA → fresh PM exact-head preflight → separate CI/package authorization → PM artifact audit → independent QC → any target action only under its own authorization. No approval transfers to a new SHA. Static review, Windows PowerShell 5.1 parsing/tests, CI/package evidence and target validation are distinct evidence levels. Failed tags/runs are immutable. No issue's approval, tag or branch state transfers to the other issue.

### Where the future PM should look

- **First:** this file for current queue/gates; re-fetch the live `main` SHA and both issue branch heads before acting. There is one Implementation owner: #40 is the active first slot; #45 must not start until #40 clears its Engineering review and PM exact-head preflight.
- **Issue #45:** use the history map above, especially #8274687615 (invariant/scope), #8280689045 (prior failed run audit), #8280930554 (test-only order), #8281456816 (preflight), #8281777096 (failed CI audit), #8282039088 (complete recovery result/caller diagnosis), and #8282158082 (accepted diagnosis; queued second, not authorized).
- **Issue #40:** use #8280790206 (source/test order), #8281089681 (stale workflow count correction), #8281367241 (workflow child), #8281439417 (Engineering PASS), #8281582627 (preflight), #8281784273 (failed CI audit), #8281931795 (projection diagnosis), and #8282153844 (active bounded correction order).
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


## 25. Issue #40 accepted diagnosis and bounded correction order — 2027-01-01

This is the current controlling Issue #40 implementation state. It supersedes the prior diagnosis-only stop in #8283797374 and the pre-correction queue wording above.

### Exact evidence and root cause

- Current branch head remains `d38aefbe25716c4acb172a887685671038ae4e20`.
- Failed annotated tag `rpg-shared-core-pm-ci-20270101-06`, tag object `91ec25b755442984a2e10efd4d63b707e6a5af8c`, targets that exact SHA.
- Run [#53155286294](https://github.com/ianbencher-hash/localai/actions/runs/53155286294), push, attempt 1: completed failure. PowerShell 5.1 parse/source/module checks passed; chat/persistence passed 225 assertions; the shared cross-mode test failed at `Test-LocalAIRpgCrossMode.ps1:695`. Installer, package, artifact and downstream boundary steps were skipped; artifact list is empty.
- Complete Implementation diagnosis: [#8284147659](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284147659). Accepted cause is PowerShell pipeline enumeration: one function-emitted string assigned directly becomes scalar, so `[0]` indexes the first character. Both one-item test assignments at lines 694 and 700 require array normalization. Existing production callers already normalize with `@(...)`; no production reader change is justified.

### Explicit scope decisions

1. Defer semantic validation of source references during historical `StateProposalCommitted` replay to separate hardening. Define historical-ledger compatibility before authorizing any change.
2. Set the future input policy that duplicate source IDs inside a newly submitted proposal must be rejected at proposal validation, consistent with TurnRequest's uniqueness rule. Defer implementation/tests to separate scope. The projection reader may still globally de-duplicate references across distinct projection records.
3. Neither issue is part of the current CI correction.

### Active correction order

PM correction order: [#8284337662](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284337662).

- Branch: `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`.
- Required exact parent/current head: `d38aefbe25716c4acb172a887685671038ae4e20`.
- Exactly one normal child commit, with that sole parent.
- Exactly two permitted paths:
  1. `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`: wrap the existing `$oneFactReferences` and `$oneBalanceReferences` helper-call assignments in `@(...)`. Keep both assertions unchanged; no other test change.
  2. `.github/workflows/test-baseline-qwen-chat-rpg.yml`: because the new child increases the cumulative compare count from 13 to 14, change only the shared-core guard expected `ahead_by` 13 → 14 and diagnostic thirteen-commit → fourteen-commit. Keep `behind_by -eq 0`.
- Preserve fixed source ancestor, exact nine-path array/set comparison, protected Qwen payload fence, accepted baseline pin, shared-tag prefix, PM101 package-only branch, triggers, dispatch configuration and all existing steps.
- Direct compare from parent after delivery: 1 ahead / 0 behind / 1 commit / exactly those two paths.
- Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16`: 14 ahead / 0 behind / exactly the original nine unique paths.
- The test file was already an approved cumulative path; no tenth path is added.
- No tests/PowerShell execution, CI, tag, rerun, retry, package, artifact or QC action is authorized by this correction order.

### Next gates and immutable boundary

After delivery, require independent Engineering review of the exact child and a fresh PM exact-head preflight. Any later CI run requires its own separate PM authorization and a new owner-confirmed local plus remote tag-absence check. Do not select or create a new tag now.

The failed tag `rpg-shared-core-pm-ci-20270101-06` and run #53155286294 are immutable evidence; do not delete, move, mutate or rerun them. Issue #45 remains queued second and inactive. Preserve one active Implementation owner.


## 26. Issue #40 PM exact-head preflight PASS — 2027-01-01

This section supersedes the earlier active-gate statements in sections 0 and 25 wherever they still describe `d38aefbe25716c4acb172a887685671038ae4e20` as the current branch head or the correction as pending.

### Exact candidate and verification

- Branch: `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`.
- Exact live head: `7bdb384ea371ece83f4688229064384b3ed9afa2`; raw Git metadata confirms exactly one parent, `d38aefbe25716c4acb172a887685671038ae4e20`.
- Implementation handoff: #8284560012. Independent Engineering static PASS: [#8284735821](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284735821).
- PM formal exact-head preflight PASS: [#8284872432](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284872432).
- Direct compare from the required parent: 1 ahead / 0 behind / 1 commit; exactly `.github/workflows/test-baseline-qwen-chat-rpg.yml` and `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`.
- Cumulative compare from fixed ancestor `b98f9da4ac6b881af39be66bc762961814f37e16`: 14 ahead / 0 behind / 14 commits; exactly the original nine unique paths, no additions or omissions.

### Byte-level correction and preservation

- Reversing only the two `@(...)` wrappers in the test file reproduces its parent blob byte-for-byte; both assertions remain unchanged and enforce one item plus exact identity (`fact-single`, `balance-one`).
- Reversing only the workflow's `ahead_by` 13 → 14 and “thirteen-commit” → “fourteen-commit” substitutions reproduces its parent blob byte-for-byte. The zero-behind guard, fixed source ancestor, exact nine-path fence, protected-payload fence, shared-tag prefix, accepted baseline pin, PM101 package-only boundary, triggers/dispatch and remaining steps are preserved.
- Seven protected Qwen payload blobs are identical between the candidate tree and fixed approved ancestor: RustingStrataLifecycle, Qwen36BaselineConversationStore, Qwen36BaselineChat, Qwen36BaselineCampaignStore, Qwen36BaselineRpg, Qwen35Inference/run.ps1 and Qwen35Inference/module.json.
- Accepted baseline branch `baseline-qwen-chat-rpg-2026-12-29` remains pinned to `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.

### Execution / authorization boundary

- Candidate exact-SHA Actions query: zero runs (all-event query; push and pull-request queries also zero). Combined status has no checks.
- The failed annotated tag `rpg-shared-core-pm-ci-20270101-06`, object `91ec25b755442984a2e10efd4d63b707e6a5af8c`, still targets its original commit `d38aefbe25716c4acb172a887685671038ae4e20`; failed run #53155286294 remains immutable.
- Engineering and PM checks are static only. No Windows PowerShell 5.1 parsing, test execution, workflow execution or CI was performed.
- PM disposition is PASS for exact-head identity, scope, source/workflow reconstruction, preservation and guard calibration only. This is **not** execution authorization. Any future CI/tag/package attempt requires a separate PM authorization and a newly checked tag name with owner-confirmed local and verified remote absence. Do not rerun or alter the failed tag/run.
- Issue #45 remains queued second and inactive. Retain one active Implementation owner.

## 27. Issue #40 separate controlled CI authorization — 2027-01-01

This is the current execution authorization. It does not alter the accepted source candidate or authorize any action beyond the exact tag and one push-triggered workflow run below.

- Exact source: `7bdb384ea371ece83f4688229064384b3ed9afa2`, branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`, sole parent `d38aefbe25716c4acb172a887685671038ae4e20`.
- Implementation #8284560012, Engineering static PASS #8284735821 and PM exact-head preflight PASS #8284872432 are complete. No duplicate Engineering review is required.
- Fresh PM execution-gate verification reconfirmed branch head, direct compare 1/0/1 with exactly the two authorized paths, cumulative compare 14/0 with the original nine paths, accepted baseline pin `4fec072e6a7696074ccc14cc88c2d9d76919d95d`, zero candidate Actions runs and no status checks. Remote matching-ref lookup for tag -07 returned no refs.
- Separate PM authorization: Issue #40 comment [#8285487873](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285487873).

**Conditional operation:** owner must first confirm that `rpg-shared-core-pm-ci-20270101-07` is absent from the local repository. Only then may the owner create and push exactly that one annotated tag, targeting the exact source SHA above. Its one push-triggered `.github/workflows/test-baseline-qwen-chat-rpg.yml` run is authorized for the existing Windows PowerShell 5.1 parser/source/module/pipeline checks, synthetic chat/persistence/RPG tests, installer tests, baseline demo package build and ZIP/SHA-256 receipt upload. If local absence is unknown or the tag exists, stop; do not choose another name.

If the run fails, preserve tag/run/logs/partial artifacts as immutable evidence and stop for diagnosis and a new PM order; no rerun/retry. If it passes, stop at artifact availability for PM artifact/receipt audit; independent QC remains separate. No workflow_dispatch, branch push, alternate tag, source edit, second run, QC, merge, release, target/runtime, campaign, RAG or benchmark action is authorized. Failed tag -06 and run #53155286294 remain immutable.

Issue #45 remains queued and inactive; keep one Implementation owner. No fixed calendar deadline is recorded for this gate. The rolling ~40 aggregate team-working-hour outlook is required in future implementation orders and is not a deadline for this CI run.

## 28. Issue #40 second controlled run failed — Session Journal diagnosis-only gate — 2027-01-01

This supersedes the consumed one-run authorization in section 27. Tag -07 and its single run are immutable failed evidence. The only current authority is the diagnosis-only handoff in Issue #40 comment [#8285637765](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285637765).

### Exact run and result
- Exact branch/source remains `rpg-demo-shared-core-ps51-batch-fix-2027-01-01` / `7bdb384ea371ece83f4688229064384b3ed9afa2`.
- Annotated tag `rpg-shared-core-pm-ci-20270101-07`, tag object `ec98e892a3835d40783b86daec401143e1707489`, dereferences to the exact source SHA.
- The one authorized push-triggered run [#53165949643](https://github.com/ianbencher-hash/localai/actions/runs/53165949643), attempt 1, exact SHA, completed **failure**. Job `windows-powershell-51`, ID `164636910335`.
- Exact checkout and Windows PowerShell 5.1 parser/source/module/pipeline checks passed. The two corrected one-item SourceEventIds tests were passed over. `Test-Qwen36ChatPersistence.ps1` passed with 225 assertions.
- The shared `Test-LocalAIRpgCrossMode.ps1` stopped at line 999, assertion: `Read-only Session Journal exposes explicit proposal commitment.`
- Installer tests, baseline package build, artifact/receipt upload and downstream source-boundary steps were skipped. Run artifact query: zero artifacts. No package or ZIP/SHA-256 receipt exists.

### Initial source hypothesis — awaiting Implementation diagnosis
At the exact source, `Get-LocalAIRpgSessionJournal` calls `Get-LocalAIRpgCampaign`, iterates the complete `campaign.Events` ledger and returns one row per event. It does not filter to one proposal. The test's Qwen campaign already has an initial confirmed Qwen turn proposal; before line 999, the same campaign's Qwen unresolved-thread fixture then confirms two `AddUnresolvedThread` proposals and one `ResolveUnresolvedThread` proposal. Static control-flow predicts four `StateProposalCommitted` events before the journal assertion, while line 999 requires the total to equal exactly one. This strongly suggests a stale test cardinality expectation, not a demonstrated reader defect. The failed run did not print the actual complete event list/count; treat four as a source-derived prediction until confirmed by diagnosis.

### Current authorization and queue
- Diagnosis-only order: #8285637765. Map every producer/writer/replay/projection/reader/display/test consumer; establish actual event IDs, sequence and counts, zero/one/multiple behavior, read-only guarantees, Qwen/Legacy parity, and all subsequent assertions not reached. Recommend one coherent correction path set and regression matrix. No edits or tests.
- Tag `rpg-shared-core-pm-ci-20270101-07` / run #53165949643 remain immutable. Do not rerun/retry, retag, dispatch, create another tag, alter the branch, or start package/artifact/QC actions under the diagnosis-only order.
- Earlier failed tag -06/run #53155286294 also remain immutable. Accepted baseline branch remains pinned at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- Implementation #8284560012, Engineering static PASS #8284735821 and PM exact-head preflight #8284872432 remain valid for SHA `7bdb384...` only; the failed workflow run is new execution evidence, not a reason to repeat Engineering review on the same source. Any correction child requires a new bounded order, fresh Engineering review and fresh PM exact-head preflight.
- Issue #40 remains the sole active workstream. Issue #45 remains queued second and inactive. One Implementation owner only.
- No fixed calendar deadline is recorded. Future implementation orders must include the rolling ~40 aggregate team-working-hour outlook.

## 29. Issue #40 Session Journal diagnosis accepted and bounded correction order — 2027-01-01

This supersedes the diagnosis-only stop in section 28 for **implementation only**. It does not authorize validation or CI. Controlling PM review/correction order: Issue #40 comment [#8285931922](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285931922). Accepted Implementation diagnosis: [#8285870002](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285870002).

### Accepted diagnosis
- Exact current source remains branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`, head `7bdb384ea371ece83f4688229064384b3ed9afa2`.
- The failed run #53165949643, attempt 1, tag -07, failed at cross-mode line 999 with a stale expectation that the read-only Session Journal contains exactly one StateProposalCommitted row.
- Static fixture flow predicts 13 complete campaign events and four committed proposal events (the original Qwen proposal plus primary/unrelated AddUnresolvedThread and ResolveUnresolvedThread). These counts are source-derived, not observed runtime counts. The run did not emit a journal dump/count.
- The reader contract is one row per campaign event in ledger order; no filtering or reader cardinality defect was demonstrated. The renderer's omission of ProposalId is a separate presentation concern, deferred.
- The later cross-mode assertions after line 999 were authored but not executed. Qwen chat/persistence's 225 assertions passed; installer/package/artifact steps were skipped; zero artifacts exist.

### Bounded implementation order
- Required sole parent/current branch head before commit: `7bdb384ea371ece83f4688229064384b3ed9afa2`.
- One normal child commit, exactly two permitted paths:
  1. `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`: replace stale count-only journal assertion with complete 13-row ordered ledger comparison; validate Sequence, EventId, AtUtc, EventType, SourceText and Data; verify exact identity and uniqueness for the four dynamically captured Qwen ProposalIds and their independently generated Legacy equivalents; exercise zero/one/multiple commit cardinalities; snapshot Metadata, Events, Projection and Execution before/after to prove read-only behavior; retain later assertions.
  2. `.github/workflows/test-baseline-qwen-chat-rpg.yml`: synchronized shared-tag guard increment 14 → 15 and diagnostic fourteen-commit → fifteen-commit only. Keep behind zero, fixed ancestor, exact original nine-path set, protected payload fence, accepted baseline pin, tag prefix, PM101 package-only path and all other workflow configuration/steps.
- Direct compare after delivery: 1/0/1 and exactly the two paths. Cumulative from `b98f9da4ac6b881af39be66bc762961814f37e16`: 15/0 and exactly the original nine paths. No tenth path.
- Preserve seven protected Qwen payloads and accepted baseline `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- No production reader/writer, replay, Qwen/Legacy adapter or console UI change is authorized by this test failure.
- Implementation delivery must include exact SHA, sole parent, full diff, compare/path lists and preservation evidence. No parser, test or CI execution during delivery.

### Gates and immutable boundary
- After delivery require independent Engineering review of the new exact SHA, then fresh PM exact-head preflight. No approval transfers to the new SHA.
- Tag `rpg-shared-core-pm-ci-20270101-07` / object `ec98e892a3835d40783b86daec401143e1707489` and failed run #53165949643 remain immutable. Earlier failed tag -06/run #53155286294 also remain immutable.
- No tests, parsing, CI, dispatch, retry/rerun, new tag, package, artifact, QC, merge, release, target/runtime, campaign, RAG or benchmark action is authorized. A future CI attempt needs its own PM authorization and freshly checked local/remote tag absence.
- Issue #40 remains sole active workstream; Issue #45 remains queued second and inactive. One Implementation owner only.
- No fixed calendar deadline is recorded. Future implementation orders retain the rolling ~40 aggregate team-working-hour outlook.


## 30. Issue #40 PM exact-head preflight PASS — 2027-01-01

This is the current formal source gate and supersedes section 29's pending Engineering/PM review wording. Formal PM disposition: [Issue #40 comment #8286182931](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286182931). Controlling correction order: [#8285931922](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285931922). Implementation delivery: #8286029412. Independent Engineering static PASS: [#8286104120](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286104120).

### Exact candidate and compare scope

- Branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01` currently points to `c030cbc60c2db2841c6e54a58b6ba2161218524b`; raw commit metadata confirms the sole parent is `7bdb384ea371ece83f4688229064384b3ed9afa2`.
- Direct compare from the required parent: 1 ahead / 0 behind / 1 commit, exactly `.github/workflows/test-baseline-qwen-chat-rpg.yml` and `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`.
- Cumulative compare from fixed Engineering-PASS ancestor `b98f9da4ac6b881af39be66bc762961814f37e16`: 15 ahead / 0 behind / 15 commits, exactly the original nine unique paths, no additions or omissions.

### Session Journal test and workflow review

- The cross-mode test now compares the complete journal and campaign ledger for matching cardinality and order, per-row Sequence/EventId/AtUtc/EventType/SourceText/Data, and exact EventType order.
- It verifies each committed ProposalId occurs once and the actual set contains no missing, duplicate or extra IDs. Qwen and Legacy capture and verify their own independently generated IDs.
- Both modes cover zero, one and four commits (2, 6 and 13 event rows). Byte snapshots compare Metadata, Events, Projection and Execution around each Session Journal read. Later cross-mode retry/recovery assertions remain present.
- Static source inspection confirms the campaign projection, execution provenance and Session Journal getters read/reconstruct without writing campaign files; the Session Journal returns the complete ordered event ledger. No production source, adapter, replay or UI file changed.
- The workflow changes only the shared-tag count 14 → 15 and diagnostic fourteen-commit → fifteen-commit. Reversing those substitutions reproduces the parent workflow byte-for-byte. Behind-zero, fixed ancestor, exact nine-path fence, payload fence, baseline pin, tag-prefix detection, PM101 package-only path and all other workflow configuration/steps remain unchanged.

### Preservation and immutable evidence

All seven protected Qwen payload blobs match the fixed approved ancestor:
- `RustingStrataLifecycle.ps1`: `b9dd3f37c566d3319decb23d111fbf7e5ed530b5`
- `Qwen36BaselineConversationStore.ps1`: `2471be0dda5a9f1b9c6b6acaa4a1161d4368b98e`
- `Qwen36BaselineChat.ps1`: `444d6e2793a0c029e28a5c81f8e2210b189f5949`
- `Qwen36BaselineCampaignStore.ps1`: `c18cfc2bc947c86ff53e48cbd9fe3fcb346d81bb`
- `Qwen36BaselineRpg.ps1`: `42640a7ca2ccbe8e9c465113931ceb5f50dd5a4f`
- `Qwen35Inference/run.ps1`: `5a303c4f8b17579e92f3fd50eae472e34243ee62`
- `Qwen35Inference/module.json`: `44b66f789536d2580ad66e933d6d76e6b43beb3d`

Accepted baseline branch `baseline-qwen-chat-rpg-2026-12-29` remains pinned at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`. Failed tag -06 remains annotated object `91ec25b755442984a2e10efd4d63b707e6a5af8c`, targeting `d38aefbe25716c4acb172a887685671038ae4e20`; failed tag -07 remains annotated object `ec98e892a3835d40783b86daec401143e1707489`, targeting `7bdb384ea371ece83f4688229064384b3ed9afa2`. Runs #53155286294 and #53165949643 remain failed attempt 1 and each has zero artifacts. Exact candidate push and pull-request Actions queries return zero runs; combined status has no checks.

### Disposition and stop conditions

**PM FORMAL EXACT-HEAD PREFLIGHT PASS** for source identity, authorized scope, Session Journal test coverage, workflow guard calibration and preservation at exact SHA `c030cbc60c2db2841c6e54a58b6ba2161218524b`.

This is static review only. No PowerShell parsing, tests, workflow execution or CI were performed. No tag, dispatch, retry/rerun, package, artifact, QC, merge, release or target/runtime action is authorized. Any future CI requires a separate PM authorization and a fresh tag-name check, including owner-confirmed local and verified remote absence. Failed tags/runs remain immutable. Issue #40 remains the sole active workstream; Issue #45 remains queued second and inactive. Retain one Implementation owner. The rolling ~40 aggregate team-working-hour outlook remains planning context, not a fixed deadline.


## 31. Issue #40 separate controlled CI/package authorization — 2027-01-01

This is the current execution authorization and supersedes the static-only stop in section 30 for exactly the operation below. Formal authorization: [Issue #40 comment #8286250668](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286250668).

### Exact source and fresh execution-gate verification

- Exact source: `c030cbc60c2db2841c6e54a58b6ba2161218524b`, branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`, sole parent `7bdb384ea371ece83f4688229064384b3ed9afa2`.
- Implementation delivery #8286029412, independent Engineering static PASS #8286104120 and fresh PM exact-head preflight PASS #8286182931 are complete.
- Fresh branch read-back matches the candidate. Direct compare is 1 ahead / 0 behind / 1 commit with exactly the workflow and cross-mode test paths. Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16` is 15 ahead / 0 behind with the original nine paths.
- Accepted baseline branch remains pinned at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- Candidate has zero Actions runs and no combined status checks.
- Remote ref lookup for proposed tag -08 returned 404 / absent at authorization time. Local clone remains owner-only and must be checked immediately before tag creation.
- Existing workflow push tag pattern is `rpg-shared-core-pm-ci-*`; workflow_dispatch is expressly outside this authorization.

### Exact one-tag / one-run authorization

Conditional on owner confirming local absence, authorize one annotated tag only:

- Tag: `rpg-shared-core-pm-ci-20270101-08`
- Exact target: `c030cbc60c2db2841c6e54a58b6ba2161218524b`

If the tag exists locally or local absence is unknown, stop; no alternate name. If the remote ref appears before push, stop. After local absence is confirmed, the owner may create and push exactly this annotated tag. Its single push-triggered run of `.github/workflows/test-baseline-qwen-chat-rpg.yml` is authorized for the existing workflow steps only: exact checkout; Windows PowerShell 5.1 parser/source/module/pipeline validation; synthetic Qwen chat/persistence and RPG campaign/cross-mode tests (including all Session Journal and later recovery/retry assertions); disposable installer install/rollback tests; baseline package build; ZIP and external SHA-256 receipt upload; existing in-workflow source-boundary checks.

### Stop conditions and next gates

- If the run fails: preserve tag/run/logs/partial artifacts as immutable evidence and stop for PM audit plus a new diagnosis/correction order. No rerun, retry, dispatch, alternate tag or second run.
- If it passes: stop at artifact availability. PM must audit the exact ZIP and SHA-256 receipt; independent QC remains a separate gate.
- No workflow_dispatch, branch/source change, second tag/run, QC, merge, release, target installation/runtime, campaign, RAG or benchmark operation is authorized.
- Failed tags -06/-07 and runs #53155286294/#53165949643 remain immutable.
- Issue #40 remains sole active workstream; Issue #45 remains queued second and inactive. Retain one Implementation owner. The rolling ~40 aggregate team-working-hour outlook is planning context, not a fixed deadline.


## 32. Issue #40 controlled CI passed; PM artifact/receipt audit PASS — 2027-01-01

This supersedes the pending-run wording in section 31. The one authorized tag/run was consumed successfully, and PM's exact artifact/receipt audit is complete. Formal audit and independent-QC handoff: [Issue #40 comment #8286654228](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286654228).

### Exact tag/run result

- Source: `c030cbc60c2db2841c6e54a58b6ba2161218524b`, branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`.
- Annotated tag `rpg-shared-core-pm-ci-20270101-08`, object `460db352b905beeaa5e2b933711e789e388efe55`, dereferences to exact source SHA.
- One push-triggered run [#53170592830](https://github.com/ianbencher-hash/localai/actions/runs/53170592830), attempt 1, completed **success**. Job `windows-powershell-51`, ID `164651578541`.
- Every workflow step passed: exact checkout; Windows PowerShell 5.1 parser/source/module/pipeline validation; Qwen chat/persistence (225 assertions); Qwen RPG campaign (135 assertions); cross-mode (476 assertions, with Session Journal and later recovery/retry checks); disposable installer/rollback (813 assertions); package build; artifact upload; PM101 nine-path boundary; PR8-parent source boundary.
- Run #53170592830 is the sole authorized run. No rerun or second run.

### Artifact and PM audit

- GitHub artifact: `Baseline_Qwen_RPG_Demo_Kit_v0.1.3`, artifact ID `18413542624`, attached to run #53170592830.
- Artifact archive: 140,101 bytes; GitHub digest and independently computed SHA-256: `3946967e35740c3096b3ad1d822de9df76cba8f2775bc02fc4862b60b93e5010`.
- Outer archive contains the package ZIP and external SHA-256 receipt.
- Package ID/version: `LOCALAI_BASELINE_QWEN_RPG_DEMO` / `0.1.3`.
- Manifest and receipt SourceCommit both equal approved SHA `c030cbc60c2db2841c6e54a58b6ba2161218524b`.
- Package ZIP size: 137,629 bytes, matching receipt ZIPBytes.
- Package ZIP SHA-256: `961723fb09a63b0239e4709786c15661f56a4953eb44bd5cdc3a84e6d1c9f33a`, matching receipt ZIPSHA256.
- All 12 payload files plus the one support file listed in the receipt exist in the package and match all recorded byte counts and SHA-256 values. Manifest PayloadFiles/SupportFiles inventories match the external receipt. Root manifest, README, installer/rollback scripts and wrappers are present.

**PM ARTIFACT / RECEIPT AUDIT: PASS.** Artifact identity, exact source, archive digest, package size/hash, manifest source and all receipt-listed file hashes were independently checked.

### Next gate and boundaries

- **Next:** independent QC of exact source SHA `c030cbc60c2db2841c6e54a58b6ba2161218524b`, tag -08, run #53170592830, artifact ID `18413542624`, package v0.1.3, package SHA-256 `961723fb09a63b0239e4709786c15661f56a4953eb44bd5cdc3a84e6d1c9f33a`. QC should independently inspect source/workflow evidence and the downloaded package/receipt, report PASS/BLOCKED with exact evidence, and must not rerun CI or alter the candidate.
- No target installation, live runtime/inference, RPG campaign, RAG, benchmark, merge or release is authorized. QC is a separate gate.
- Issue #40 remains sole active workstream; Issue #45 remains queued second and inactive. Keep one Implementation owner. The rolling ~40 aggregate team-working-hour outlook remains planning context, not a fixed deadline.
