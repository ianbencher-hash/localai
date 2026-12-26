# Project Manager Assessment and Executioner Order
**Version:** 0.1  
**Date:** 2026-12-25  
**Project:** LocalAI  
**Prepared by:** Project Manager  
**Status:** Active implementation direction; supersedes stale chat-level sequencing where conflicts are identified below.  
**Review basis:** benchmark evidence and handoffs on `benchmark-review/2026-12-25`, source snapshot `uploaderworkaround@15b88a99ee8c5cce900d355c764481e07b74d148`, and current GitHub branch/PR/CI metadata checked on 2026-12-25.

---

## 1. Executive decision

The benchmark handoff is accepted as the current benchmark-evidence and protocol authority, subject to the reconciliation decisions in this document.

The integrated v0.5 campaign remains the correct programme. It must **not** be replaced by the narrower v0.6 pipeline/menu delivery, and it must **not** be expanded into one uncontrolled queue. The protocol amendment is to be implemented as additional, separately gated lanes using the same lane/cell infrastructure. The existing v0.5 42-request legacy core and up-to-6 conditional Nemotron follow-up retain their stated counts and release gates.

The implementation must distinguish:

1. **Analysis augmentation:** a helper adds information or analysis while the downstream model still receives the full source/history.
2. **Context compaction/replacement:** a helper creates a compact, provenance-bearing active-state packet and the downstream model receives that packet instead of repeatedly receiving the full history.
3. **Workload relief:** verified analytical/extraction work has been transferred from the downstream model, whether or not its input context is smaller.
4. **Whole-route cost:** helper and downstream tokens, latency and resource use, recorded as diagnostic/economic measures rather than the sole definition of success.

For RPG state/memory work, downstream context relief is the primary efficiency objective. A helper is not rejected merely because it emits tokens; equally, a short packet is not accepted if it loses facts, agency boundaries, uncertainty, chronology, source IDs or other obligations.

The project is currently at **implementation reconciliation and repair**, not release or benchmark execution. The v0.5 integrated branch has implementation and diagnostic work, but its installer build failed in CI. Do not describe it as packaged, installed, target-verified or benchmark-ready until those states are independently evidenced.

## 2. Current repository and delivery state

### 2.1 Branch roles and immutable reference points

| Branch / ref | Current observed head or basis | Role and instruction |
|---|---|---|
| `main` | `7e4764ae7cb26f31debb9ca440d52af37dd91248` | Canonical source/release branch. Preserve existing active Workbench and unrelated project work. |
| `uploaderworkaround` | `15b88a99ee8c5cce900d355c764481e07b74d148` | Evidence/source intake snapshot. Treat as raw staging, not proof of installed target state. Do not merge the entire branch. |
| `benchmark-review/2026-12-25` | `6d5ce4a5d7bf4e0dc38a5dc383b7330b25e70efe` | Reviewer handoff/evidence index and protocol documentation. Use it as a read-only review source. |
| `benchmark-campaign-v0.6` | `4e5c11f35b5efa3541f73b28b9bb86b383e0c74f` | Narrow v0.6 matched-pipeline/thermal/menu implementation line. PR #3 is open and unmerged. |
| `execution-campaign-v0.5-integrated` | `be3a85b6006519d7c489be3b41562ef3b8f3f2a2` | Broad integrated v0.5 implementation attempt. PR #4 is draft, open and unmerged. |
| `project-management/2026-12-25` | created from reviewer head above | This assessment and the formal execution order. It is documentation only. |

The v0.6 and integrated v0.5 lines have diverged from their common staging base. The review branch is not an implementation branch. Selective reconciliation is required; a branch-level merge between these lines is not an acceptable substitute for source review.

**Source policy:** implementation must be reconciled into a clean branch based on the intended canonical source baseline. Port only reviewed implementation files and required tests/assets. Do not pull the uploader branch's logs, old queue snapshots, unrelated uploads or duplicated intake content into the product. Keep canonical `LocalAI/` implementation files distinct from duplicated `AutomatedUploads/` source/evidence copies.

### 2.2 Pull requests and CI

**PR #3, v0.6 matched pipeline / thermal / menu:**
- Open and unmerged; base is `uploaderworkaround`, head is `benchmark-campaign-v0.6`.
- Its scope is the matched 18-cell pipeline screen, 51 planned serial stage generations, workload-aware pacing, menu and single-request preset bridge, plus the separately described v0.7 menu overlay.
- Its PR body reports successful Windows PowerShell 5.1 validation, installer build, clean-base installation/idempotence, staging preflight and Standalone Workbench v0.17.0 preserve-only checks (including reported v0.7 run 51788460231).
- This is **not** the integrated v0.5 campaign. It does not implement the Qwen semantic pilots/48-cell matrices, targeted legacy 42–48 batch, or full lane/cell fallback programme.

**PR #4, integrated execution campaign v0.5:**
- Draft, open and unmerged; base is `uploaderworkaround`, head is `execution-campaign-v0.5-integrated`.
- Its workflow run 51759990770 passed parsing, campaign diagnostics (23/23), v0.6 integration diagnostics (18/18), matched-pilot diagnostics (22/22), selected-model preset diagnostics (15/15), and thermal diagnostics (9/9).
- The installer build/preflight step then **failed**. The Windows PowerShell parser reported errors including unexpected token `Package`, a missing expression following `*`, and an installer parser failure. Installer artifact upload was skipped.
- Therefore PR #4 is not a completed package, and no target install follows from these CI checks.

**Order:** repair the installer-generation/parsing defect on a reconciled implementation branch, then rerun all package, clean-install, idempotence, preserve-only, rollback and manifest checks. A green diagnostics phase followed by a failed package build is a failed delivery.

## 3. Authority and responsibility boundaries

This is the working responsibility split for this subproject.

**Project Manager (this role):** owns programme scope, priority, cross-document reconciliation, requirements ledger, implementation orders, branch/delivery-state control, risk and resource decisions, and release acceptance. The PM does not silently rewrite benchmark interpretation or promote models.

**Orchestrator:** reduced to consultation and specialist review at agreed gates. It is not the default project coordinator and is not responsible for rescuing scope drift after every implementation step. Consult it after this repair package is coherent, for benchmark-specific procedure, unresolved semantic judgements and the next executioner handoff.

**Benchmark reviewer:** owns independent interpretation of raw benchmark evidence, scoring rubric and model/role dispositions. The 2026-12-25 reviewer handoff is complete enough to guide implementation. Do not ask the reviewer to repeat the 80-run scoring exercise or reread all 98 archived raw runs without a specific evidence contradiction.

**Executioner:** owns code, integration, regression tests, packaging, target installation, runtime/process lifecycle, exact run records and implementation handover. It must not redesign the programme, change queue scope unilaterally, reinterpret benchmark outcomes, or describe staged code as a target result. If it discovers a real technical contradiction, it must stop the affected task, record exact source/test evidence, and request a bounded scope decision.

**User:** retains final approval for user-visible destructive changes, semantic trade-offs called out below, target installation where required, and release of long queues behind human-review gates.

Cross-review occurs at design/manifest freeze, package completion, target technical pilot, semantic pilot review and long-queue release. It is not required for every small code edit.

## 4. Benchmark evidence: accepted interpretations

The following are accepted as current evidence dispositions, not universal model rankings.

- **Gemma 4 26B A4B:** primary evidence adjudication/synthesis candidate and direct control. No general qualification or launcher-default promotion yet.
- **Phi-4-mini:** bounded direct claim-audit candidate only, with stable original claim IDs and source-quote mapping as hard gates. The Phi evidence-map → Gemma route is held; it misaligns item IDs and adds context without a demonstrated final benefit.
- **Nemotron 3 Nano 4B:** chronology-only candidate. Exact N4/Spec-B versus official N1 baseline must repeat under matched conditions before any one-factor follow-up. No wider audit, planning or knowledge role.
- **DeepSeek R1 Distill 8B:** API `message.reasoning_content` trace-only candidate, not a final-answer model and not a generic context compressor. Missing trace means `TRACE_UNAVAILABLE`; never fall back to assistant content or regex-extracted think text.
- **Stheno v3.2:** no strict writer/integrator/revision qualification. Keep out of mandatory pipelines for this campaign.
- **Ornith 1.5 9B:** quarantined due looping, truncation and unsupported attribution. No current test or pipeline assignment.
- **Qwen3.6 / RustingStrata 1.8.9:** target technical smoke, unload acknowledgement and exact owner-aware stop passed. Eligible for a semantic pilot only; no semantic role qualification.
- **Qwen3.6 / RustingStrata 1.8.8:** not eligible yet. The prior short API smoke returned no visible completion with `finish_reason=length`; require corrected 96-token visible smoke and lifecycle confirmation before semantic pilot entry.
- **Qwen4 + external PLE:** not target-qualified. The second model shard has not been verified on the target. Its independent PLE/runtime/API identity, visible smoke, unload and exact-stop gate must pass before any semantic request.

### 4.1 Do not repeat completed evidence

- Do not rerun the December 24 80-request standalone campaign. All 80 remain unqualified in the official QualificationIndex; the separate human-style score addendum is provisional and does not change that state.
- Do not rerun the full December 25 18-cell matched pipeline screen. It produced 12 completed and 6 failed cells; six Kestrel failures were predispatch/contract/fit failures, not valid comparative model outputs.
- Do not treat P0/P1/P2 as repetitions. They are distinct sampler conditions.
- Do not reread every raw archived output as a setup ritual. Use `EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json` to fetch precise records if a code test or evidence contradiction requires them.

### 4.2 December 25 matched-pipeline dispositions

**Causal DeepSeek trace → Gemma:** P0 is the only support-route candidate worth preserving for a controlled comparison. Its apparent quality signal is promising, but it increased Gemma's prompt from 741 direct tokens to 1,429 assisted tokens in that screen. It is analysis augmentation, **not context relief**. The helper adds considerable generation cost. Keep the six fresh P0 matched repeat jobs staged and held pending explicit user review of the actual output quality/cost trade-off. The next-stage Gemma must independently verify against the original source.

**Phi map → Gemma semantic audit:** hold; do not expand. It increased downstream prompt size, had unreliable item-ID mapping and produced no reliable final-quality improvement. Phi direct claim-audit qualification is separate and remains testable.

**Kestrel RPG continuity:** not rankable from the six failed cells. Gemma control jobs exceeded the 4096 context envelope using their unchanged requested output and reserve; Phi candidates separately failed one output contract and strict fit. Repair exact context/contract feasibility in a versioned scene/manifest. A model that never generated is not a semantic failure.

Add a genuinely direct, single-stage Gemma comparator in a separately labelled Kestrel lane. It must receive the same original input, facts, calculation plan, player-agency and time/knowledge constraints, and the same 450–700 word output contract. If no supported context safely fits, mark `HeldNoSafeContext`; do not reduce output allowance to force dispatch.

## 5. Reconciled v0.5 programme

The v0.5 specification remains the core programme authority. The protocol amendment supplements it. The executioner delta handoff v0.2 specifies implementation corrections. These are to be implemented together, not treated as competing specifications.

### 5.1 Core standalone batch

Preserve the exact **42-request core**:
- Gemma: 18 (12 synthesis temperature ladder + 6 semantic cross-validation).
- Phi: 15 (9 bounded audit temperature ladder + 6 semantic cross-validation; exact claim-ID/source-quote integrity is a hard gate).
- Nemotron: 6 (three N1 baseline and three N4/Spec-B chronology repeats).
- DeepSeek: 3 trace-only requests using the API `reasoning_content` field.

The **additional Nemotron one-factor 6** is conditional. Release it only if N4 repeats and beats N1 on the same chronology scene at context 3072. Then isolate temperature and top-p separately as specified. If it does not repeat and beat the baseline, leave the six jobs held; do not run them to fill the count.

The 42-job manifest on the staging snapshot is present with status `Prepared_Gated`; 27 jobs are initially prepared and the Gemma/Phi cross-validation cells are correctly deferred until their first-wave winners are selected. No semantic jobs are authorized merely because manifests exist.

### 5.2 The missing initial standalone 18

A separate campaign manifest `InitialStandalone18_SourceRecovery_v0.1.json` records 18 declared requests but **zero recovered jobs**, status `BlockedMissingAuthority`. This is not the 18-cell December 25 pipeline screen and is not the 42-request legacy core.

Do not substitute the pipeline 18, legacy 42, old 60-job queue or December 24 80-run suite. Recover the original exact model, scene, role, preset, context, output cap and conditions from retained authoritative records before defining any of those jobs. Until recovered, keep this one lane blocked and continue other independently approved work.

### 5.3 Qwen pilots and long matrices

Keep Qwen3.6 1.8.8, Qwen3.6 1.8.9 and Qwen4 as distinct identity lanes.

- For 1.8.9, do not repeat technical smoke unless an identity/hash or environment change invalidates it. Proceed to its seven-request semantic viability pilot after exact current scene/template/context preflight.
- For 1.8.8, first complete its corrected technical visible-output smoke and unload/stop gate. Only then run its own seven-request semantic pilot.
- Qwen4 must pass its separate model-shard, PLE, runtime, memory/page, API identity, visible 96-token smoke 3/3, unload and owner-aware stop gate before its seven-request semantic pilot.
- Review each seven-request pilot before releasing its matching 48-cell long matrix. A pilot request may count as repetition 1 only when the complete request/runtime/model/scene/preset/context/output identity matches exactly.
- One blocked scene or preset holds only dependent cells. Other independently valid scenes/lanes continue. A shared model/runtime/process identity failure stops dependent cells.
- Do not silently lower context, output allowance or requested sampler settings to make a cell pass. Record unsupported/unapplied settings explicitly.
- Qwen4's PLE path `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file` is strictly read-only. Never copy, move, rewrite, rename, overwrite or delete anything under `E:\RAG`.

The long matrices remain conditional. Neither is to be launched before pilot review and explicit lane release.

## 6. Protocol amendment: context relief and component economy

### 6.1 Required evaluation distinction

Every helper/pipeline comparison must report direct and assisted downstream prompt tokens using the **actual target model tokenizer and fully rendered chat template**, not character estimates or handoff length.

Record at minimum:
- `DirectDownstreamPromptTokens`
- `AssistedDownstreamPromptTokens`
- `DownstreamPromptTokensSaved`
- `DownstreamPromptReductionPercent`
- `DirectDownstreamContextHeadroomTokens`
- `AssistedDownstreamContextHeadroomTokens`
- `MaximumStageContextRequiredTokens`
- `HardObligationCoverage`
- `SourceIdCoverage`
- `UncertaintyRetention`
- `HelperWorkCorrectness`
- `DownstreamReDerivationRequired`
- `DownstreamHelperWorkRepeated`
- `DownstreamCompletionTokensDirect`
- `DownstreamCompletionTokensAssisted`
- `RepairAndVerificationTokens`
- `WholeRoutePromptTokens`
- `WholeRouteCompletionTokens`
- `FinalQualityDisposition`
- `ContextReliefDisposition`
- a separate `WorkloadReliefDisposition`

Also retain helper prompt/completion, handoff size, omitted-but-allowed/required information, stage switching, latency and validated resource telemetry. Missing telemetry remains unknown. Never derive a boolean `efficient=true` from output length alone.

A `CONTEXT_RELIEF_WIN` requires materially smaller assisted downstream prompt/context **and** correct final output with all required obligations, provenance and uncertainties intact. A `WORKLOAD_RELIEF_WIN` may be assigned without context reduction only when verified downstream analytical work was displaced and did not need to be repeated, corrected or reconstructed. A quality improvement at additional cost is a quality/cost trade-off, not an efficiency win.

### 6.2 BM-TRACK-001

Use one bounded tracking responsibility, not a broad planning or audit task. Test Phi-4-mini and Nemotron 3 Nano once each against the existing AX-17/AX17-440 evidence scene. Hard checks include exact ID/serial, E06 at Dock 3 08:34 as last confirmed evidence, seal S-72 intact only at 08:34, no post-08:34 confirmed location, no AX-71 decoy leakage, no invented loading/driver/departure/route, and preservation of source IDs.

Score component correctness and source/ID integrity separately. If exactly one candidate passes every hard gate, give it three fresh same-condition repetitions. If both fail, hold the role; do not soften the scene. Compare with deterministic exact-ID extraction if implementation cost is modest.

### 6.3 BM-DISTILL-001

Test a provenance-preserving compact carry-forward packet of maximum 160 words. It must preserve C01–C07, source IDs, F05/F06 together, unknown device-clock offset, no confirmed root cause/resolution and no reboot/reset/ER-5 switchover.

First gate the packet itself with deterministic checks and human semantic review. Only a correct packet proceeds to paired downstream continuation:
- Direct arm: Gemma receives full source plus fixed task.
- Assisted arm: a small-model distiller receives the same source; Gemma receives **only the compact packet plus the identical task**, not the full source again.

Keep final task, Gemma profile, output allowance, context policy and contract identical. Score both final answers against the original source and C01–C07. Count helper, downstream, verification and repair stages separately. The active packet is a navigational working view, not a replacement for a read-only canonical event/source archive. Test incremental packet updates; do not rewrite the whole campaign history every turn.

Choose the distiller candidate after BM-TRACK and the relevant Phi/Nemotron role evidence. Do not assume the same helper wins both tasks.

### 6.4 BM-ROUTE-001

Implement only the deterministic synthetic routing fixture: Scenario A routes DISTILL-4B then AUDIT-26B; Scenario B routes directly to AUDIT-26B. It tests controller arithmetic/policy only. It must not enter the real model-role registry or qualify a model.

These three component-economy pilots must use the same v0.5 lane/cell engine, be separately gated and must not block the main approved lanes.

## 7. Mandatory speculative and refinement work

This is a campaign acceptance requirement, not an invitation to run every imaginable setting on every model.

Every tunable campaign must contain:
1. A stable baseline/control.
2. A matched refinement of at least one previously promising exact setting/bundle.
3. At least two distinct exploratory compound bundles across the campaign where selected runtimes expose meaningful controls, including at least one genuinely high-exploration condition.
4. A viability sample for each exploratory lane before repetitions. Hard identity/schema/provenance/fit/output failures hold that lane. One semantically weak but technically valid sample is normally held for review; one targeted repeat may be approved if it answers a useful question.
5. Three fresh matched repetitions only for a credible, reviewed promising condition. Follow with one-factor or small fractional ablation only after the compound result repeats.

Exploratory lanes are independent and versioned. They do not automatically expand the 48-cell Qwen matrices or the 42-request legacy core.

### 7.1 Evidence-derived refinements

- **Gemma:** preserve installed baseline G0 (1.0 / 0.95 / 64). Repeat the exact prior G5/Spec-B bundle (0.5 / 0.9 / 40) against G0 at fixed context 3072 on BM-SYNTH-001 and BM-SEMANTIC-001. Use old runs only as prior evidence, never as fresh repetitions. If repeatable, isolate temperature first, then top-p/top-k as justified.
- **Gemma high exploration:** retain the old G4/Spec-A (1.2 / 0.98 / 80) as a distinct high-exploration hypothesis. Its historical context was confounded. Any retest must use matched context/output settings and a task where this hypothesis answers a real question. Do not rerun it on synthesis merely to collect another sample when the known source-hierarchy regression makes that test uninformative.
- **Nemotron:** preserve official N1 baseline and exact N4/Spec-B values (0.3 / 0.9 / top-k 40 / repetition 1.05 / presence 0.5). First run the six-request matched comparison already in the 42 core. If N4 repeats and beats N1, release the conditional six one-factor comparisons. Do not use old N0 observational values as official baseline. Do not repeat the already failed N3 chronology condition and call it new evidence.
- **Phi:** preserve direct audit baseline and temperature ladder 0.0 / 0.2 / 0.4. P4/Spec-A (1.2 / 0.98 / 40 / repetition 1.0 / presence 1.0) is optional, one viability sample only, at exactly the matched control context and with strict claim-ID/quote/classification gates. Hold immediately if IDs, quotes or classes shift. Do not revive Phi map → Gemma.
- **DeepSeek:** preserve P0 (0.6 / 0.95) as trace-only baseline. A distinct exploratory trace bundle is optional only after a valid, useful P0 trace and must use the unchanged scene/context/output allowance. Exact values must be versioned and justified before queue freeze. Missing trace fails closed.
- **Qwen3.6/Qwen4:** keep existing A/B/C bundles and exact identities. After seven-request pilot review, prepare a separate high-exploration D **viability** cell as a versioned post-pilot lane. D is not part of the approved 48-cell matrix, and is not automatically expanded to three repeats. Only a technically valid and semantically interesting D sample can be proposed for three matched repeats and later ablation. The present reviewed Qwen supplement defines A/B/C but does not give approved numeric D values; the executioner must not invent D. Submit a proposed exact D payload, hypothesis and supported-field check to PM/reviewer for approval before it is queued.
- **Stheno/Ornith:** no speculative work absent a new, bounded role hypothesis. Do not run them to satisfy a quota.

The first package must contain the engine/schema/manifest capability for independent exploratory and refinement lanes. It need not automatically execute every optional probe in the initial unattended run.

## 8. DeepSeek provenance regression and pipeline acceptance

The implementation must prove exact API-field provenance, not just inspect a pipeline definition flag. Add a regression fixture where assistant `content` and API `reasoning_content` intentionally differ. Assert:
- effective handoff text/bytes equal the exact `reasoning_content` bytes;
- source is labelled as API message `reasoning_content`;
- SHA-256 hashes those exact bytes;
- the next-stage rendered prompt includes the trace and excludes ordinary assistant content;
- missing reasoning field fails closed as `TRACE_UNAVAILABLE`.

Historical December 25 raw records remain immutable and must keep their known misleading `EffectiveHandoffOutput` field flagged as a logging defect. A later source repair does not retroactively fix those historical records.

For any pipeline record, score every stage's technical, contract and semantic state, each handoff's identity/provenance/coverage, final deterministic/semantic acceptance and end-to-end state separately. A later writer/integrator failure must not retroactively erase evidence about an earlier component, nor should an earlier component be blamed without a traced failure.

## 9. Implementation order

The executioner is to follow these steps. Do not start model inference before the static and recovery gates pass.

### Phase 0 — source and requirements reconciliation

1. Read the benchmark reviewer read-first handoff, protocol amendment, executioner delta v0.2, v0.5 spec, ranked assessment, quick-score addendum and evidence index.
2. Use the evidence index to access exact records only when needed. Do not rediscover the repository or rescore all 80 outputs.
3. Write a requirement ledger mapping each v0.5 and delta/amendment requirement to source file, implementation file, regression test, manifest cell/lane and current status.
4. Reconcile the implementation branch against canonical source `main` and the reviewed source snapshot. Record file-by-file provenance and preserve existing user changes. Do not merge entire `uploaderworkaround`, `AutomatedUploads/` or PR branches wholesale.
5. Recover the original initial standalone 18 exactly or leave it blocked. Never substitute another 18.
6. Confirm target Workbench/runtime versions from the user's actual workspace only when target evidence is available. CI fixtures do not establish target install state.

### Phase 1 — implementation and static acceptance

Implement all core v0.5 facilities and required amendments in one coherent package:
- lane/cell manifest engine with explicit status, dependencies, holds, approved-lane continuation, shared-runtime circuit breaker, checkpoints/resume/repeat and immutable attempt history;
- per-scene exact rendered-template/tokenizer fit planner and strict output allowance with reserve; reject before dispatch rather than lower MaxTokens;
- owner-aware context/runtime transitions, identity refresh after restart, unload/stop/recovery;
- independent Qwen3.6, Qwen4 and KoboldCpp adapters; do not route Qwen through the KoboldCpp Runtime Manager;
- Qwen per-scene/preset hold isolation, Qwen4 API identity refresh after each context restart, recovery fixtures and exact pilot reuse matching;
- trace-only DeepSeek byte/source/hash handoff regression;
- Kestrel direct single-Gemma comparator and stage/end-to-end attribution;
- component-economy schema and gated BM-TRACK/BM-DISTILL/BM-ROUTE fixtures;
- independent speculative/refinement lane support and exact request/effective-setting provenance;
- append-only evidence, JSONL/run index, recovery-safe Windows processor-ceiling transaction, package manifest/hash verification;
- BAT-first numbered menu, read-only preflight, explicit APPLY/rollback, automatic paths/logs, pause-on-error.

Retain user's platform constraints: one inference generation at a time; sustained benchmark batches use the recovery-safe temporary 80% Windows processor maximum-performance ceiling and restore exact prior AC/DC values; four CPU threads and BelowNormal priority; no persistent global power-plan changes; no broad process-name kills; verify process identity/ownership/port before stopping. Thermal pacing must reflect workload, temperature/time-under-load and thermal cycling rather than arbitrary long idle waits. Do not alter OMEN Gaming Hub, drivers, global PATH or unrelated services. Do not modify external PLE or RAG content under `E:\RAG`.

Before calling the package ready, include current benchmark diagnostics and at least one measurable optimization attempt. Test installer on clean base, exact staging/preflight workspace, idempotent repeat and interrupted-install rollback. Preserve the exact Standalone Workbench v0.17.0 pair only when the exact runner/module identity matches; do not replace its cooldown/nightly behaviour.

### Phase 2 — technical lane preparation

- Qwen3.6 1.8.9: reuse passed technical gate only while exact hashes and environment remain unchanged.
- Qwen3.6 1.8.8: repair/perform corrected visible smoke and lifecycle.
- Qwen4: target shard/PLE/runtime identity and memory/page lifecycle gate. PLE read-only.
- Validate KoboldCpp baseline and restore exact pre-run profiles/runtime after all paths.
- All job manifests must retain explicit gate states, not just Boolean ready flags.

### Phase 3 — controlled semantic order

1. Qwen3.6 1.8.9 seven-request pilot; independent human review.
2. Qwen3.6 1.8.8 seven-request pilot only after its technical gate.
3. Qwen4 runtime gate, then its seven-request pilot only after independent qualification.
4. Release each 48-cell matrix only after its own seven-request pilot is reviewed and approved.
5. Run the 42-request legacy core in serial unattended mode with independent failure continuation and checkpoint per job. Hold dependent follow-up cells until their winner-selection conditions are met.
6. Run optional, separately gated exploratory/refinement viability probes after their relevant baseline/scene has been reviewed. No speculative lane automatically blocks core.
7. Run component-economy pilots (BM-TRACK, then BM-DISTILL candidate selection and downstream pair, plus synthetic BM-ROUTE fixture) as independent gated lanes.
8. Run repaired Kestrel P0 viability with the direct single-Gemma comparator in a distinct route. Continue only if safe context, output fit and contract pass.
9. Keep the causal P0 matched six-job repeat lane held until the user reviews the actual answers and accepts the quality/cost experiment. Keep Phi→Gemma semantic route held; no expansion.

Exact wave scheduling may be adjusted for valid technical dependencies, but not by omitting requirements or conflating their statuses.

### Phase 4 — release and handover

Produce a concise but complete handover with:
- canonical branch and exact head SHA;
- package version and installer SHA-256;
- changed files and payload manifest hashes;
- tests, workflow IDs, PASS/FAIL evidence and exact failure reasons;
- clean install, idempotence, rollback, preserve-only results;
- target install and target technical qualification as separate explicit states;
- exact model/runtime/PLE identities and lifecycle outcome;
- queue manifest IDs, cell states, RunIds and semantic jobs actually run;
- lane-by-lane completed/held/pending/blocked disposition;
- benchmark outputs and human review state;
- omitted work and blockers;
- BAT-first launch instructions;
- exact next decision required from PM/user.

Never use one unqualified word such as “done” for source code, package, installation, technical readiness, semantic quality or role qualification. Use: `DONE+VERIFIED`, `IMPLEMENTED_NOT_TARGET_VERIFIED`, `BLOCKED`, `HELD_FOR_REVIEW`, `DEFERRED`, or another explicitly defined state.

## 10. Acceptance checklist

The implementation cannot be accepted unless all applicable items pass:

| Gate | Acceptance evidence |
|---|---|
| Source reconciliation | Clean branch based on declared baseline; file provenance/allowlist; no intake-tree wholesale merge |
| Requirement coverage | Ledger maps every v0.5/delta/amendment requirement to code, test and queue lane |
| Lane isolation | One held scene/preset does not stop unrelated approved lanes |
| Shared-runtime circuit breaker | Runtime identity failure holds all dependent cells, not unrelated lanes |
| Strict fit | Exact rendered prompt + unchanged output allowance + reserve; no silent reduction |
| Context transitions | Identity/context revalidated after each reload/restart |
| Qwen recovery | Scene/preset isolation, resume, repair-new-ID, and exact pilot reuse fixtures pass |
| DeepSeek | Exact reasoning bytes/source/hash; ordinary assistant content excluded; missing trace fails closed |
| Kestrel | Separate direct one-Gemma comparator; held rather than failed when no safe context |
| Component economy | Context relief and workload relief distinct; direct/assisted token counts exact; obligations/provenance/uncertainty retained |
| Speculative/refinement | Stable anchor, matched prior-winner refinement, >=2 compound exploratory bundles and >=1 genuine high-exploration viability lane represented |
| Evidence | Immutable records, hashes, append-only results and provenance |
| Recovery/safety | One generation; owner-aware stop; temporary 80% ceiling restoration; profiles/runtime recovered after success/failure/interruption |
| Installer | Windows PS 5.1 parse, payload inventory/hash, clean install, idempotent rerun, exact preserve-only check and rollback |
| User UX | BAT-first, numbered actions, automatic paths, clear holds, no unnecessary mid-queue questions |
| Handover | Branch/SHA/package/hash/test/target/run-state/next-actions report |

Three fresh independent exact-condition semantic passes plus human review are required before any role preset promotion. No current evidence authorizes global model ranking or launcher-default promotion.

## 11. PM decisions, open matters and staffing

### Decisions made here

- The v0.5 programme remains authoritative; the protocol amendment is additive and mandatory.
- The 42 core and conditional Nemotron +6 stay intact. Exploratory/refinement work is separately gated, not allowed to inflate the core queue.
- Qwen high-exploration D requires an exact proposed payload and review before queue freeze; no guessed parameter values.
- BM-TRACK/BM-DISTILL/BM-ROUTE are represented in the same engine but do not block the core campaign.
- DeepSeek P0 matched repeats remain held for user review of the true quality/cost trade-off.
- The initial standalone 18 remains blocked until its original exact definition is recovered.
- No merge to `main`, no installation, and no semantic queue release is authorized by this document alone.

### Matters for Orchestrator consultation after this package

1. Confirm the exact parameter proposal for Qwen D high-exploration viability and whether the Gemma G4 exploratory retest has a useful existing scene.
2. Review the benchmark-specific release order after the executioner has a reconciled manifest and passing installer.
3. Review Kestrel context feasibility and repaired P0 scene contract.
4. Review any user-approved DeepSeek P0 quality/cost repeat.
5. Check the component-economy scoring rubric and final packet-review procedure.

The Orchestrator is not to be sent an unbounded “take over coordination” task. Supply this PM order, implementation status and specific decisions.

### Staffing recommendation

Do **not** introduce a replacement executioner in the middle of this bounded delivery. The present executioner has already built substantial implementation context; replacing it now would create a second handover and likely repeat the same source/scope drift. Keep it on this one explicitly bounded repair and completion task, with PM-owned scope and independent acceptance.

After this subproject is accepted and the current executioner is retired from it, onboard a new executioner for the next implementation subproject. The successor should receive this PM document, the final accepted source SHA, a clean read-first handoff and a closed requirement ledger. The benchmark reviewer remains the independent evidence specialist; the Orchestrator remains a consultant at design/review gates. No extra hire is required now.

---

## 12. Controlling references

1. `AutomatedUploads/Documentation/EXECUTIONER_READ_FIRST_BENCHMARK_HANDOFF_2026-12-25.md`
2. `AutomatedUploads/Documentation/BENCHMARK_CAMPAIGN_PROTOCOL_AMENDMENT_2026-12-25_v0.1.md`
3. `AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_DELTA_HANDOFF_2026-12-25_v0.2.md`
4. `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md`
5. `AutomatedUploads/Documentation/BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md`
6. `AutomatedUploads/Documentation/BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md`
7. `AutomatedUploads/Documentation/INDEPENDENT_BENCHMARK_REVIEW_2026-12-25_v0.1.md`
8. `AutomatedUploads/Documentation/BENCHMARK_REVIEWER_CONTINUITY_HANDOVER_2026-12-25_v0.1.md`
9. `AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json`
10. `AutomatedUploads/Documentation/EXECUTOR_6_RETROSPECTIVE_AND_CAMPAIGN_RECONCILIATION_v0.1.md`
11. `AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md`
12. `AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md`

**End of Project Manager Assessment and Executioner Order v0.1.**
