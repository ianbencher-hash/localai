# LocalAI Main Project — Rolling PM State

**Last updated:** 2026-12-26  
**Record type:** Live PM continuity / operational state  
**Repository:** `ianbencher-hash/localai`  
**Status:** Working state record on the continuity-document PR branch. This file is not a source-code change and grants no target-machine authorization.

## Mandatory startup procedure for continuity chats

1. Read this file first for the latest recorded PM state.
2. Read [CONTINUITY_CONTEXT.md](./CONTINUITY_CONTEXT.md) for stable architecture, rationale, governance and provenance.
3. Verify live GitHub state before making decisions: default `main`, relevant branch heads, PR status/diffs/comments, and exact source blobs.
4. Treat the newest explicit user decision and latest PM-issued order as controlling. Older summaries, proposals and assistant suggestions are not authority.
5. At the end of every response that adds or changes materially relevant project information, update this rolling record on GitHub. Record what changed, evidence/source, authorization status and next decision. Do not update for unrelated conversation.
6. Never claim a GitHub update succeeded until the tool confirms it. If unable to update, state that clearly and provide the exact proposed update for the next session.

## Current governance and authorization

- **PM:** owns scope, priorities, sequencing, work orders, risk, acceptance and authorization gates.
- **Executioner:** implements and tests bounded tasks only after an issued PM order; does not change programme priorities.
- **Benchmark Reviewer:** independently assesses benchmark evidence; does not own implementation.
- **User:** retains the approval gates specified in the controlling order, including target installation/update, runtime/inference/benchmark execution, queue or lane release, preset promotion and merges where required.
- A document labelled **Proposed for PM issuance** is not automatically an issued order. Preserve this distinction until an explicit PM issuance or user decision resolves it.

## Current repository snapshot

The following is the last live snapshot available to this record; re-check before acting.

- Default `main`: `7e4764ae7cb26f31debb9ca440d52af37dd91248`.
- PR #7: open, unmerged; head `8d164b4fb2d58fef83e7d5c836360f0c6932871d`.
- PR #8: open, unmerged; head `64e15eebab04608872ad076198a9189541f9000f`. Its validated executable/test/workflow head is `89e7873abf1674c20df976b6f0329fd51e1074a7`; later PR head adds documentation only. CI run #116 completed successfully, with 244 installer lifecycle assertions, 43 payload hashes, historical upgrade coverage, unknown-variant fail-closed rejection, Workbench preservation, clean install/idempotence and rollback. Artifact SHA-256: `b0fcee024be105fcc2774d8221a6b3a461b807240e82c6b75addc7be623e62cf`.
- PR #9: draft, documentation-only continuity-context PR; branch `project-continuity-context-2026-12-26`, previously recorded head `21db6c4f289e1340f3938fd204bb5122aa328a43`, base `main` at `7e4764ae7cb26f31debb9ca440d52af37dd91248`. This PM-state file is being added to that documentation branch. No PR has been merged by this record.
- PR #7 and #8 must not be merged, closed or rewritten without explicit authorization.

## Controlling immediate task: legacy Workbench menu suppression

**Candidate work order:** “Preserve the Legacy Workbench Menu Suppression” (full text supplied by the user in the PM conversation on 2026-12-26).

**Status at this snapshot:** The order is labelled **Proposed for PM issuance**. The Executioner was reported as awaiting a PM order. Do not assume it has been issued merely because its text is present. PM must explicitly issue it or record a later user decision superseding it.

**Purpose:** Promote the verified user-local launcher behavior that hides the legacy Standalone Model Benchmark Workbench from ordinary launcher discovery while preserving installed files and evidence.

**Verified source identities from the five-file reconciliation:**
- Tracked `Launcher/Core/Launcher.ps1` blob: `eed682bfc9f564fae95204145f4e55776704accf`.
- Authentic local patched file Git blob: `ce67ef38bca18732baa1c3719dd4634f4b5d0d27`.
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

## Next unresolved PM decision

Determine whether to formally issue the supplied legacy Workbench menu-suppression work order as written, or whether a later PM decision in the latest project-overview synopsis supersedes it. Until resolved, Executioner remains on hold for this task. Do not invent a new Phase 2A or other work order from older context.
