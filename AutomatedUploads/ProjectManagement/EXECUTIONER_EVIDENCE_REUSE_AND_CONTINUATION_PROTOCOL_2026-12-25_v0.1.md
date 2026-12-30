# Executioner Evidence Reuse, Task Continuity and Report-Failure Protocol v0.1

**Date:** 2026-12-25  
**Authority:** Supplementary operating procedure under GitHub Issue #5 and the Project Manager order v0.1.  
**Audience:** Current and future Executioners, and any replacement Executioner conversation.  
**Status:** Controlling for handover, evidence retrieval and progress reporting. It does not change benchmark scope, acceptance criteria, runtime configuration, or user-machine authorization.

## 1. Purpose

Recent Executioner conversations have repeatedly reached very long activity sequences and then failed while producing the final response ("Connection interrupted. Waiting for the complete answer"). The repository shows that useful work can continue and be committed despite the chat response failing. The failure is therefore not, by itself, evidence that implementation was lost. The risk is that an Executioner spends further time reconstructing the same narrative, reopens settled benchmark analysis, or leaves work uncommitted while trying to finish a large report.

This procedure makes the repository and concise checkpoints authoritative. It also prevents repeated benchmark rediscovery. **Do not treat a new Executioner chat as a new benchmark review or a new project start.**

## 2. Current verified snapshot at issuance

This is a dated orientation snapshot, not a substitute for live verification at the start of a task.

- Implementation branch: execution-campaign-v0.5-integrated.
- Current branch/PR #4 head at issuance: 4a81022a0343c0730f0334c5b0f0f5f17152281b.
- Code-bearing parent: d3c634c27b195e14324f1b9c3737ab7f5b3c6959; the head is a ledger-only child.
- Exact-code-head Windows CI: [run 51840078489](https://github.com/ianbencher-hash/localai/actions/runs/51840078489), SUCCESS. Campaign diagnostics 79/79; v0.6 integration 18/18; matched pipeline 26/26; selected presets 15/15; thermal pacing 9/9; package build/preflight and artifact upload passed.
- Package ZIP SHA-256: fadb83e0d1b79e92330f3626d392530494eed1052b2603b49a685cac0e087fe9. Uploaded artifact digest: 579de1ce4c59ed87b4880347c2bdd57d43c1140914662b773aade0dd521b8bd0. Artifact ID: 17870265405.
- PR #4 is still OPEN / DRAFT / UNMERGED and targets uploaderworkaround, not canonical main. This is a release blocker. Do not retarget or merge blindly.
- The latest requirement ledger is v0.1.3. Read the actual file and verify its head references before relying on any status.
- PR #6 is the documentation-only PM branch/PR based directly on main; this procedure is added there as a supplementary document.

### Current gate summary

| Workstream | Current disposition |
|---|---|
| Approved legacy core | Exact 42-request core preserved; conditional Nemotron +6 remains gated. |
| Original standalone 18 | BLOCKED pending recovery of its exact authoritative definition. Do not substitute another 18. |
| BM-TRACK / BM-ROUTE | Implemented; not target-verified; human/review gates remain. BM-ROUTE is synthetic and makes no model calls. |
| BM-DISTILL | Implemented; not target-verified. Helper selection, packet approval and both Gemma comparison arms remain held. No inference or outcome review has been run. |
| Kestrel direct single-Gemma | Implemented, one-shot and held. Its exact calculation-plan file is absent from the repository; preflight must fail closed until the authoritative file is supplied. |
| Qwen per-scene context and restart identity | Implemented and Windows-CI tested, not target-verified. The only qualified context tier for both Qwen3.6 and Qwen4 is 4096. Non-fitting scenes must be held without reducing output allowance. |
| Gemma speculative/refinement | G0/G5 historical archive pair is evidence for review, not a current exact-budget repeat; review/repeatability remain pending. G4 is a separate one-shot viability job held for review. |
| Qwen D | Proposal only, not approved, not an executable job and not released. The exact proposal is recorded in the latest Issue #5 checkpoint. Do not alter or queue it without PM/reviewer approval. |
| Installer lifecycle | Build/preflight passes. Clean install, idempotent second install, exact Standalone Workbench v0.17.0 preserve-only behavior, and interrupted-install rollback still require validation. |
| User target | No target installation, semantic batch, queue release, preset promotion, or edits under E:\RAG are authorized. |

If the live repository has moved, report the new head and update this snapshot in the next checkpoint. Never silently treat this snapshot as current.

## 3. Mandatory evidence-reuse reading order

At the start of every continuation, use this sequence:

1. **Issue #5**, including the controlling order and the newest PM/Executioner checkpoint comments. The most recent checkpoint supersedes old SHA/status snapshots, but does not silently change programme scope.
2. **PM order:** AutomatedUploads/ProjectManagement/PROJECT_MANAGER_ASSESSMENT_AND_EXECUTIONER_ORDER_2026-12-25_v0.1.md.
3. **Benchmark handoff set:**
   - AutomatedUploads/Documentation/EXECUTIONER_READ_FIRST_BENCHMARK_HANDOFF_2026-12-25.md
   - AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_DELTA_HANDOFF_2026-12-25_v0.2.md
   - AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md
   - AutomatedUploads/Documentation/BENCHMARK_CAMPAIGN_PROTOCOL_AMENDMENT_2026-12-25_v0.1.md
4. **Evidence index:** AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json. It identifies the reviewed source snapshot, exact paths and blob SHAs for 80 standalone runs and 18 matched-pipeline runs.
5. **Human interpretation documents:** BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md, BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md, and ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md, only for the specific decision being implemented.
6. **Current implementation:** requirement ledger, campaign manifest, exact engine/controller/test files and installer payload declarations on the live implementation head.

Do not reread a document merely because a new chat has started. Reuse the indexed copy and its SHA. Re-fetch a source only when the file/hash changed, the exact evidence is materially needed for the next code/test, or a specific contradiction has been identified.

The uploaderworkaround source snapshot 15b88a99ee8c5cce900d355c764481e07b74d148 is a reviewed evidence-intake source, not installed-state authority and not a branch to merge wholesale.

## 4. Benchmark evidence: what must not be recreated

### 4.1 The archived 80-run standalone suite

The 80-run suite is complete. Its records remain unqualified / TaskSuccess NotScored / human review pending. A normal finish_reason=stop is not semantic success. Use the evidence index to retrieve only the exact JSON/TXT records needed for a narrowly stated verification. Do not launch another 80-run suite or rescan the full log directory.

### 4.2 The completed 18-cell matched-pipeline screen

The original screen has already run. It is not the blocked initial standalone 18. Do not repeat the screen or substitute another set of 18. Use the evidence index and the ranked assessment for existing results. A promising route is not proof of context relief: distinguish analysis augmentation from replacement/compaction and verify the actual rendered downstream prompt size.

### 4.3 Kestrel and Gemma comparisons

The direct single-Gemma comparator was added because the earlier Kestrel pipeline results did not provide a valid direct one-model control. Its full-source, facts, calculation-plan and final-output contracts are intentionally matched. It is one-shot and held. The missing calculation-plan source is a hard preflight blocker; do not fabricate or substitute it.

The archived Gemma G0/G5 pair may be used as historical evidence only with its exact original conditions. It used a 2048-token output allowance, whereas the current scene cap is 1100. It is therefore not an exact current-cell repeat and cannot establish current-condition repeatability or promotion. Do not rerun it automatically. G4 is a separate controlled viability job, held and limited to one generation.

### 4.4 Component and Qwen lanes

- BM-DISTILL static fixtures prove contracts and arithmetic only. They do not prove helper quality or Gemma comparison outcomes. Both the helper and the paired Gemma jobs remain subject to explicit human gates.
- Qwen context planning is already implemented. Do not reimplement it unless a code review finds a concrete defect. Only the manifest-declared 4096 tier is qualified for each Qwen model. Non-fitting jobs are held; output budgets are never silently clamped.
- The Qwen D sampler proposal is awaiting PM/reviewer decision. Do not create a job, add a new preset to a runnable queue, or infer approval from the proposal being present in the manifest/ledger.
- Keep the exact 42-request legacy core, conditional Nemotron +6, existing Qwen 48-cell matrices, and all model identity tracks unchanged.

## 5. Exact evidence retrieval rules

1. Begin with the requirement ledger row and identify the exact claim to verify.
2. Use the evidence index to locate the run/file and confirm its blob SHA. Fetch only the required JSON or text record.
3. For matched pipelines, fetch only the named RunId(s) or indexed raw record(s). Do not enumerate all pipeline logs.
4. For code claims, inspect the exact live implementation and its test, not an upload duplicate or an old branch copy.
5. Keep four evidence states distinct: **archived benchmark evidence**, **current code/manifest**, **CI/static fixture evidence**, and **target-machine/semantic evidence**. None substitutes for another.
6. Never infer missing tokenizer counts, API usage, model identity, context, runtime telemetry, or installed state. Missing data remains unknown/null and the affected claim stays held.
7. Reopen benchmark interpretation only when the PM asks for it or a concrete contradiction materially changes a queued design. State the contradiction and exact source records; do not restart the whole review.

## 6. Bounded implementation and checkpoint protocol

Each increment must have one clear acceptance target. Examples: Qwen context planning; one Gemma lane; one installer recovery test family; source reconciliation. Do not merge unrelated changes into a large batch.

For every increment:

1. Verify live branch head, PR #4 head/base/state, and CI run association before editing.
2. Identify the exact requirement and current status in the ledger. State what is already implemented so it is not rebuilt.
3. Inspect only the relevant engine, manifest, tests, installer source/payload list, and indexed evidence.
4. Make the smallest complete implementation change. Preserve all existing hard gates and no-silent-budget-reduction rules.
5. Run Windows PowerShell 5.1 parse/static/contract tests relevant to the change. Where applicable, run the package build/preflight and add at least one evidence-based refinement or optimization attempt. Do not claim target verification from CI.
6. Commit and push the coherent increment. Update the requirement ledger to the exact code-bearing head and record any ledger-only child commit separately.
7. Verify the CI run against the exact code-bearing head. Record the package ZIP SHA, uploaded artifact digest and artifact ID separately.
8. Post a concise checkpoint comment to Issue #5 before composing a chat summary.

### Chat update format

The user-facing update should be 10–15 lines, containing only:
- live branch/head SHA and PR #4 state/base;
- new commit(s) and one-line purpose;
- exact CI run/head match and test totals;
- package hash/artifact only if changed;
- requirement status changes;
- remaining blockers/held decisions;
- next concrete action.

Do not emit a running diary of every search, design thought, repeated check, or file retrieval. A completed test or commit belongs in GitHub, not in a long narrative response.

## 7. Connection interruption and continuation

When the interface reports "Connection interrupted. Waiting for the complete answer":

- Allow one automatic reconnect attempt to complete the already-started response.
- Do not repeatedly regenerate the same oversized report or keep adding narration.
- If the response fails again, stop the response. First confirm that the latest code, tests, artifact and requirement ledger are committed and that the Issue #5 checkpoint is current.
- Resume in the same Executioner conversation with a short instruction to continue from the live GitHub state and the newest PM comment. Use a fresh chat only when the prior chat is genuinely unusable or has reached its context limit.
- If an actual GitHub Actions run or bounded code/test operation is still running, wait for that operation's result. Do not confuse waiting for CI with waiting indefinitely for a chat response.
- A broken response does not authorize a new project start, new benchmark interpretation, branch reset, or duplicate work.

## 8. Remaining work sequence at issuance

The latest checkpoint records Gemma speculative/refinement lanes implemented and held, with the exact Qwen3.6 D proposal awaiting PM/reviewer approval. The remaining implementation sequence is:

1. PM/reviewer decision on the exact Qwen3.6 D proposal. Until a positive decision is recorded, it remains proposal-only and non-executable.
2. Reconcile the integrated implementation onto a clean branch based on current canonical main, with file-by-file provenance and dependency review. PR #4 targeting uploaderworkaround remains a release blocker; do not retarget or merge wholesale.
3. Test the final Windows PowerShell 5.1 installer against clean temporary targets: first install; second-install idempotence; exact Standalone Workbench v0.17.0 preserve-only fixture; interrupted-install rollback.
4. Update the final ledger and handover so every requirement maps to source, implementation, tests, lane/cell and an explicit status.
5. Request only the specific Orchestrator/reviewer gates named in the PM order, after the reconciled manifest and package are ready.

No target installation, model inference, semantic queue release, preset promotion, or E:\RAG modification is authorized by this document. Preserve one-generation-at-a-time execution, exact runtime/process ownership, workload-aware thermal pacing, reversible temporary 80% processor-ceiling handling/restoration, and all other PM hardware constraints.

---

**Supersession rule:** This protocol remains in force for future Executioner conversations unless the Project Manager posts a later explicit amendment. Its dated repository snapshot must be refreshed from live GitHub state; its evidence-reuse and interruption rules remain applicable.
