# LocalAI Project Manager Reconciliation and Executioner Directive v0.1

**Date:** 2026-12-25  
**Repository:** `ianbencher-hash/localai`  
**Management branch:** `project-management/2026-12-25`  
**Document basis:** benchmark-review branch head `6d5ce4a5d7bf4e0dc38a5dc383b7330b25e70efe`; uploaderworkaround evidence/source snapshot `15b88a99ee8c5cce900d355c764481e07b74d148`; current GitHub PR and Actions state checked on 2026-12-25.

**Status:** Project-management assessment and implementation directive. This document does not modify LocalAI source code, install software, start queues, qualify models or authorize a benchmark run.

---

## 1. Management mandate and revised role split

This document supersedes older handover descriptions of the Orchestrator's responsibilities where they conflict with the user's current direction.

The roles for the present subproject are:

| Role | Current responsibility |
|---|---|
| **Project Manager** | Own the roadmap, consolidate benchmark and implementation requirements, control scope and dependencies, issue the executioner's bounded work order, track proof of completion and keep the project coherent across chats. |
| **Benchmark reviewer** | Own independent benchmark interpretation, role-specific findings, experiment design, parameter hypotheses and ready-to-implement benchmark definitions. The current review package is the evidence/design handover for this subproject. |
| **Executioner** | Implement the approved design, repair and integrate code, build the installer, test it, validate installation/runtime behaviour and provide exact operational evidence. Do not re-open completed benchmark interpretation unless new raw evidence contradicts it. |
| **Orchestrator** | Reduced consultation role. The user will consult the Orchestrator after the Project Manager has consolidated the benchmark package, identified outstanding executioner issues and issued the implementation order. The Orchestrator is not being asked to re-run this project review or take back project-management duties. |
| **User** | Final authority for project goals, approvals and material trade-offs. |

The earlier Orchestrator self-handover describes a broader design/reviewer role. That is historical context, not the current division of labour. The benchmark chat has already taken on much of the independent evidence assessment and benchmark-design workload. This Project Manager role integrates that work and directs implementation.

The intended sequence is therefore:

1. Benchmark reviewer completes evidence assessment and produces implementation-ready benchmark handover.
2. Project Manager reconciles that handover against the actual repository, implementation and outstanding requirements, then prepares the consolidated executioner directive.
3. User takes the directive, benchmark definitions and Project Manager assessment to the Orchestrator for a focused consultation about the incumbent executioner's remaining work and procedure.
4. The incumbent executioner completes the bounded subproject and produces a verified handover.
5. Following acceptance, the incumbent can be retired and replaced by a new executioner for the next workstream.

Do not move the incumbent out in the middle of this implementation. Do not send the Orchestrator back through the full 80-run and 18-cell evidence set simply to reconstruct work that is already indexed.

## 2. Executive management decision

The integrated **Execution Campaign Specification v0.5 remains the core programme**. The Benchmark Campaign Protocol Amendment v0.1 is additive and must be reconciled into the implementation plan before campaign manifests are frozen.

The amendment must not silently inflate or replace the v0.5 core. Implement the lane/cell machinery and represent the extra work as separately identified, versioned and gated lanes. The cleanest packaging decision is:

- The integrated v0.5 implementation must contain the engine capability, schemas, recovery, review UI and regression tests needed for the core campaign and its supplemental lanes.
- The existing 42-request legacy core and up-to-6 conditional Nemotron follow-ups remain exactly as specified.
- Additional speculative/refinement probes and the component-economy pilot are represented as separately versioned v0.5.1 manifests or equivalent additive campaign definitions. They use the same lane/cell infrastructure, are visible in the campaign/review system, and are not silently added to the core 42/48 counts.
- Supplemental lanes begin in a held or pilot-pending state. They are not auto-executed, do not receive three repetitions automatically and cannot promote a profile without their evidence gates and human review.

This satisfies the amendment's requirement that the capability ship with the integrated release, without turning every proposed hypothesis into an unconditional queue.

**Do not freeze queue manifests until the initial-18 recovery question, the amendment lanes, exact presets, dependencies and gate states are all represented in one requirements-to-lane ledger.** A manifest with a missing lane is not complete merely because its existing job count matches a previous document.

## 3. Repository, branch and implementation status

The following are distinct branches and must not be treated as interchangeable.

| Branch / PR | Verified position | Management interpretation |
|---|---|---|
| `main` | Default/source branch; head `7e4764ae7cb26f31debb9ca440d52af37dd91248`. | Maintained source baseline. It contains only part of the Qwen4 work visible in the upload snapshot; it is not the integrated v0.5 programme. |
| `uploaderworkaround` | Head `15b88a99ee8c5cce900d355c764481e07b74d148`. | Upload-intake/evidence/source snapshot. It contains the reviewed raw evidence and newer source snapshots, but is not a maintained source branch or proof of target installation. Do not merge it wholesale. |
| `benchmark-review/2026-12-25` | Final handover head `6d5ce4a5d7bf4e0dc38a5dc383b7330b25e70efe`. | Documentation/evidence-index branch only. It does not contain an implementation installer. |
| `execution-campaign-v0.5-integrated` / PR #4 | Head `be3a85b6006519d7c489be3b41562ef3b8f3f2a2`; PR #4 is open and draft, based on an older `uploaderworkaround` commit `890a5f21ef4c5fac3e27522bd721966285884174`. | Substantial staged integrated implementation, but not a completed deliverable. It is divergent from the current upload-intake snapshot and must be reconciled before reuse. |
| `benchmark-campaign-v0.6` / PR #3 | Head `4e5c11f35b5efa3541f73b28b9bb86b383e0c74f`; PR #3 is open and unmerged. | Narrower matched-pipeline campaign, thermal-pacing and menu work. Useful source/reference material, not the complete v0.5 programme. |

### PR #4 validation defect

The integrated v0.5 branch's latest recorded Windows workflow was run `51759990770` (job `160012710160`). It passed:

- Windows PowerShell 5.1 parser checks for the campaign/runtime scripts.
- Execution Campaign diagnostics: PASS 23, FAIL 0.
- v0.6 campaign integration diagnostics: PASS 18, FAIL 0.
- Matched pipeline diagnostics: PASS 22, FAIL 0.
- Selected-model preset diagnostics: PASS 15, FAIL 0.
- Thermal pacing diagnostics: PASS 9, FAIL 0.

It then **failed** during installer build/preflight. The installer parser reported an unexpected token `Package`, a malformed `*` expression and subsequent syntax errors. The artifact upload was skipped. This is a packaging blocker, not a failure of the preceding diagnostic suites.

PR #3's narrower v0.6/v0.7 workflow passed and produced installer artifacts. That does not close the missing v0.5 Qwen, legacy, full lane/fallback and component-economy scope.

The integrated branch and current uploaderworkaround branch share an older base and have diverged: the comparison shows 133 commits on the integrated side and 107 on the current uploaderworkaround side since their merge base. Do not merge these branches blindly. The upload-intake branch includes raw evidence and snapshots; the integrated branch contains staged implementation work. Reconcile at file/change level.

**Branch order for the executioner:** work from a clean successor branch based on the maintained `main` source baseline, selectively porting only reviewed implementation changes from PR #3/PR #4 and required upload-snapshot source files. Preserve the old branches and PRs for comparison. Do not merge the full `AutomatedUploads/` tree or the whole `uploaderworkaround` branch into `main`. The executioner must report the chosen base SHA and a file-level port/reconciliation map before continuing large integration work.

No branch, PR or CI result proves that the corresponding files are installed on the user's OMEN.

## 4. Current benchmark and queue evidence

### 4.1 December 24 standalone campaign: 80 records

The indexed campaign contains 80 run records across Gemma, Phi, Nemotron and Stheno. All 80 have normal finish status and no recorded truncation. In the original QualificationIndex, all remain:

- `HumanSemanticReview=Pending`
- `TaskSuccess=NotScored`
- `QualificationStatus=UNQUALIFIED`
- `Confidence=INSUFFICIENT_SINGLE_RUN`

The quick-score and ranked assessments provide provisional human interpretation, not formal qualification-index updates. Use the existing score register and evidence index. **Do not rerun the 80-job campaign or re-read every raw output as a preliminary exercise.** Fetch individual indexed records only where a code contract, parameter or handoff needs verification.

Current role dispositions remain narrow: Gemma is the strongest adjudication/synthesis candidate; Phi is a direct bounded audit candidate, not a trusted evidence-map helper; Nemotron is a chronology-only candidate; DeepSeek is an untrusted reasoning-trace candidate; Stheno is not qualified for strict automated writing/integration; Ornith remains quarantined. No universal model winner or launcher-default promotion is supported.

### 4.2 December 25 matched pipeline campaign: 18 cells

The v0.16.0 matched campaign already ran 18 cells with 51 planned serial stage generations: 12 completed and 6 failed.

- **Kestrel:** not rankable. Its six cells failed at strict context fit or output-contract gates before a valid matched final-output comparison existed. Neither Gemma nor Phi lost a quality comparison.
- **Causal analysis:** DeepSeek reasoning trace → Gemma P0 is the only new route with a credible quality signal. It is analysis augmentation, not context relief. It materially increases Gemma's input context and whole-route generation cost. The project has not established that the improvement justifies the added cost.
- **Semantic claims:** Phi evidence-map → Gemma did not add reliable final quality and had item-ID/source mapping defects. Keep this route held. Direct Gemma remains the current semantic control.

Do not repeat all 18 cells. A three-pair fresh P0 causal comparison is a conditional follow-up only, after the user has seen the actual outputs and approved the quality/cost trade-off. Preserve P1/P2 as distinct sampler conditions, not repetitions.

### 4.3 The separate initial 18 standalone jobs are unresolved

The manifest `InitialStandalone18_SourceRecovery_v0.1.json` declares 18 jobs but contains **zero** job definitions and status `BlockedMissingAuthority`. Its recorded recovery attempts did not find the exact standalone queue in the current repository or retained queue archives.

This is not the same as the 18-cell pipeline campaign, the 42-request targeted legacy batch, the archived 60-job batch or the completed 80-run campaign.

**Executioner must inspect the actual installed workspace and recover the user's original 18 standalone entries**, preserving exact model, scene, role, preset, context, output allowance and conditions. If they cannot be recovered, report `BLOCKED` with the searches and evidence. Do not invent replacement jobs and do not silently substitute another campaign.

### 4.4 Targeted legacy batch: 42 core, up to 6 conditional

The prepared `LegacyTargetedCore42_v0.5.1.json` contains 42 jobs:

| Model | Jobs | Role/question |
|---|---:|---|
| Gemma 4 26B A4B | 18 | Evidence hierarchy/synthesis: BM-SYNTH temperature-only ladder, then BM-SEMANTIC cross-validation. |
| Phi-4-mini-instruct | 15 | Bounded BM-AUDIT claim audit, then BM-SEMANTIC cross-validation with exact item-ID/quote integrity. |
| Nemotron 3 Nano 4B | 6 | Official reasoning baseline N1 versus N4 chronology condition, three fresh repetitions each. |
| DeepSeek R1 Distill 8B | 3 | BM-TRACE-001 API `reasoning_content` only; ordinary assistant final excluded. |

The manifest is `Prepared_Gated`; it is not an active queue. Six additional Nemotron one-factor requests are conditional on N4 repeating and beating N1. If that condition is not met, retain the follow-ups as held. Do not use old N0 observational output as the official baseline.

### 4.5 Qwen status

**Qwen3.6 / RustingStrata 1.8.9**
- Exact model and runtime identity recorded.
- 3/3 visible API smoke passed with `finish_reason=stop` and exact API model identity.
- Explicit unload succeeded and the owned process was stopped.
- A separate short CLI benchmark completed.
- This establishes technical eligibility for semantic-pilot consideration only, not semantic quality or role qualification.
- The prepared 1.8.9 seven-request pilot is still unrun and currently held for exact chat-template/token-count and target context/memory fit requirements. The 48-job matrix is gated until the pilot is reviewed.

**Qwen3.6 / RustingStrata 1.8.8**
- CLI technical benchmark exists.
- Earlier 48-token API smokes ended with `finish_reason=length` and empty visible content. They are invalid smoke passes.
- Requires a corrected 96-token visible-output smoke 3/3, exact API identity, unload confirmation and owned-process stop before its independent semantic pilot.
- Its seven-request pilot and 48-job matrix must remain separate from 1.8.9.

**Qwen4 / RustingStrata 1.8.9 / external PLE**
- Keep this a distinct model + two-shard GGUF + read-only external PLE + runtime lifecycle.
- The prepared `Qwen4_RuntimeEntry_v0.5.1.json` says `UnqualifiedOnTarget`, specifically because the second shard was not verified in the target installation and no target-side Qwen4 load had been demonstrated in that evidence snapshot.
- The seven-request pilot and 48-job matrix are held behind the independent PLE/runtime gate.
- Later commit subjects mention Qwen4 shard/PLE checks and a gated pilot, but a commit subject or existence of pilot source is not a substitute for a durable target-side run record. The executioner must reconcile those later source claims against exact run IDs, target hashes, API identity, unload and owned-stop evidence before changing the gate.
- `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file` must remain strictly read-only. No copy, move, rename, overwrite, rewrite or delete operations under `E:\RAG`.

For both Qwen models, a failed scene/context cell must not abort unrelated pilot scenes or preset lanes. A shared model/runtime/process identity failure must stop all dependent cells. Do not reduce scene output caps or silently change contexts to force a run.

## 5. Protocol amendment reconciliation

### 5.1 Context relief and downstream workload relief

The benchmark amendment corrects an important scoring mistake: **total helper-generated tokens are not the primary efficiency metric for RPG/state work.**

Separate two route types:

1. **Analysis augmentation:** the downstream model receives the original source/task plus helper output. This may improve analysis, but often increases its prompt. DeepSeek trace → Gemma is currently this type. It is not a context-saving route.
2. **Context compaction / working-state replacement:** a helper reads accumulated history and creates a compact source-linked packet. The downstream model receives the packet and the same task **instead of** receiving the full repeated history again. The original canonical source remains archived and retrievable.

For RPG/state components, the primary measures are exact target-tokenizer counts for the direct and assisted rendered downstream prompts, the amount of context saved, context headroom after the unchanged output allowance/reserve, retention of all hard obligations/current state/uncertainty, source-ID integrity and final quality against the original source. Record helper prompt/completion tokens separately. Secondary measures include verified downstream extraction/classification/reasoning work displaced, repeated or corrected helper work, downstream completion tokens, repairs and verification. Whole-route token/resource totals are diagnostics, not the sole success criterion.

Do not append a compact packet to the full history in the assisted arm. That tests augmentation, not replacement. Do not declare a context-relief win from character counts, packet length or output brevity. Use the exact rendered prompt and actual target tokenizer/template. If telemetry or tokenizer parity is unavailable, record it as unknown/provisional.

For the RPG working-state packet, preserve as applicable: current scene/time/location and present NPCs; player state and explicit player-agency boundary; event chronology and source IDs; time uncertainty and unresolved contradictions; per-NPC knowledge boundaries; inventory/equipment/credits/ownership/transactions; relationships; open objectives/promises/questions; and canonical references to older source records. Maintain a read-only canonical event/source archive and a separately versioned active working state. Test incremental deltas rather than rewriting the full history every turn.

### 5.2 Mandatory speculative and refinement lanes

A tunable campaign must retain:
- a stable baseline/control;
- at least one previously promising setting/bundle repeated under matched context/output conditions;
- at least two distinct exploratory compound bundles across the campaign where the selected runtimes expose meaningful controls, including at least one genuinely high-exploration condition;
- one-sample viability review before an exploratory lane is promoted to three fresh repetitions;
- one-factor or small fractional follow-up only after a compound candidate repeats.

These are distinct lane families. A temperature-only ladder alone does not satisfy exploration. Do not combine sampler changes with a runtime/context/offload change and claim the result isolates a sampler field. Same-scene sampler comparisons use the same context and unchanged output cap. All requests/settings/model/runtime/scene/prompt hashes and unsupported/unapplied fields must be recorded.

**Selected exact refinement hypotheses:**

| Candidate | Exact hypothesis | Gate / treatment |
|---|---|---|
| Gemma G5 / prior Speculative-B | temperature 0.5, top_p 0.9, top_k 40. Repeat against installed G0 (1.0 / 0.95 / 64) on BM-SYNTH and BM-SEMANTIC at fixed context 3072 and unchanged output caps. | Existing December 24 records are references, not fresh repetitions. Begin with a matched viability sample; expand to fresh repetitions only after review. If repeatable, isolate temperature first, then top_p/top_k. |
| Gemma G4 / prior Speculative-A | temperature 1.2, top_p 0.98, top_k 80. This is the high-exploration bundle. | Same-scene fixed context/output as control. Do not simply rerun the old 6144-context synthesis result; it is confounded and had a source-hierarchy concern. Use a task where the high-exploration hypothesis can answer a real question, starting with a viability sample. |
| Phi P4 / prior Speculative-A | temperature 1.2, top_p 0.98, top_k 40, repetition 1.0, presence 1.0. | One same-context BM-AUDIT viability sample is acceptable. Exact original claim IDs, one-to-one mapping, quotes and classifications are hard gates. Hold if mappings shift; do not revive the Phi semantic-helper route. |
| Nemotron N4 | temperature 0.3, top_p 0.9, top_k 40, repetition 1.05, presence 0.5 versus official N1 reasoning baseline (1.0 / 1.0, thinking on). | This is already represented in the 6-job core comparison at fixed context 3072, three fresh requests per condition. Only run the six one-factor follow-ups if N4 repeats and beats N1. |
| DeepSeek P0 | temperature 0.6, top_p 0.95, API reasoning trace only. | Keep as baseline. An exploratory trace-only bundle is conditional on a valid/useful baseline trace; exact exploratory values must be frozen as a versioned hypothesis before queueing. Missing reasoning_content is TRACE_UNAVAILABLE. Never pass ordinary assistant content downstream. |
| Qwen3.6 / Qwen4 | Existing thinking baseline and compound A/B/C bundles are already specified separately for each model/runtime. | Amendment requests a separate higher-exploration D viability lane after the seven-request pilot has been reviewed. Do not add D to the approved 48-job matrix or auto-run three D repetitions. The reviewed handover does not give exact D parameter values. Implement the lane slot/schema, but keep it held until an exact model-specific D request is approved and versioned. Do not invent or silently infer D settings. |

This gives the campaign multiple concrete exploration/refinement paths without forcing tests on every model. Stheno and Ornith remain excluded from speculative work unless a new bounded role hypothesis is justified.

The 42 core + up-to-6 conditional legacy scope stays intact. Additional probes are versioned and independently gated. The executioner must not inflate the whole campaign to satisfy a speculative-preset count.

### 5.3 Component-economy pilot

The amendment and delta handoff add three narrow component tests to the same lane/cell infrastructure. They must remain separate from the main legacy/Qwen long queues.

**BM-TRACK-001 — narrow state tracking**
- Candidate pilots: one Phi-4-mini run and one Nemotron run using Nemotron's official baseline, not N4 automatically.
- Track AX-17 / AX17-440 and reject AX-71 decoys.
- Preserve exact target ID/serial, last verified evidence E06 at Dock 3 at 08:34, seal S-72 intact only at that time, unknown later location, source IDs and uncertainty.
- Do not infer loading, driver action, departure or route.
- Compare with deterministic exact-ID extraction if practical.
- If only one candidate passes every hard check, that candidate may receive three fresh same-condition repetitions. If both fail, hold the role; do not soften the scene.

**BM-DISTILL-001 — provenance-preserving context distillation**
- First qualify the compact packet itself with deterministic checks and human review.
- The packet is limited to 160 words and must preserve C01–C07, source IDs, F05/F06 together, unknown device-clock offset, no confirmed root cause/resolution and no reboot/reset/ER-5 switchover.
- Downstream paired test: direct Gemma receives full source + fixed task; in the assisted arm, the distiller receives the same source and Gemma receives only the compact packet + identical task.
- The final contract, Gemma profile, output allowance and context policy remain identical.
- Score both final answers against the original source, exact downstream prompt tokens/context headroom, obligation/source/uncertainty retention, helper correctness, downstream re-derivation, verification/repair and whole-route costs.
- Select the helper after BM-TRACK and the relevant legacy role evidence. Do not assume Phi or Nemotron is already qualified as a distiller.

**BM-ROUTE-001 — synthetic controller fixture**
- Deterministic routing arithmetic/policy fixture only.
- Scenario A routes DISTILL-4B then AUDIT-26B; Scenario B routes directly to AUDIT-26B.
- It does not qualify a real model and the synthetic capability registry must never be added to the active real model-role registry.

### 5.4 Pipeline correction and attribution

Preserve the existing three-scenario pilot evidence and definitions. Make these corrections in the new implementation:

- The existing “Gemma control” Kestrel route is a multi-stage route, not a single-Gemma baseline. Add a third, separately labelled direct single-Gemma comparator using the same input, facts, calculation plan and 450–700 word final contract. Gemma is the only generative model in this comparator; deterministic calculation checks may remain.
- Select context only through exact fit and target-memory approval. 6144 is a candidate, not a proven-safe Kestrel context. If no feasible context is approved, hold the comparator as HeldNoSafeContext, not as a quality failure. Never shrink the output allowance.
- Kestrel's old six failed cells are not model failures. Repair the strict-fit and Phi timeline output-contract issues in new versioned definitions; begin with one matched viability sample only.
- Score every stage's technical and contract state, semantic contribution, handoff identity/provenance/coverage, and final end-to-end outcome. A later Stheno failure must not erase earlier independent component scores or be blamed on an upstream stage without evidence.
- Keep direct Gemma as the semantic-claims control. Phi map → Gemma remains held; do not expand it.
- Keep causal DeepSeek trace → Gemma P0 as conditional. It costs materially more and increases the downstream prompt; do not claim context relief. Fresh matched P0 repeats require the user's explicit acceptance of the quality/cost trade-off after seeing the outputs.
- The DeepSeek handoff regression must deliberately use different ordinary assistant content and reasoning_content strings. Prove the effective downstream handoff equals the exact reasoning_content bytes, the source label identifies that API field, the SHA-256 hashes those bytes, the next prompt contains the trace but not ordinary content, and missing reasoning_content fails closed. Preserve the old December 25 raw records unchanged despite the historical logging defect.

## 6. Executioner work order: sequence and gates

The executioner should implement the integrated capability once, not produce a string of menu-only or pilot-only releases that leave the larger programme unfinished.

### Phase 0 — branch and requirements checkpoint

Before substantial further coding:

1. Save/checkpoint the current local and Git branch state. Report uncommitted changes, active branch, head SHA and any local installer/package.
2. Reconcile the maintained source baseline (`main`) with PR #3, PR #4 and the upload-intake snapshot by exact changed-file lists. Record which changes are to be ported and why.
3. Create/use a clean successor implementation branch based on maintained source. Preserve old branches and PRs unchanged. Do not cherry-pick all of `uploaderworkaround`.
4. Build one requirement-to-artifact ledger covering every v0.5 requirement, this amendment, this delta handoff, the recoverable initial 18, Qwen gates, component tests, the existing pipeline evidence and installer/target proof.
5. Resolve the initial standalone 18 from the actual installed workspace. If impossible, retain the blocked manifest and evidence; do not invent jobs.
6. Freeze a reconciled v0.5/v0.5.1 specification and lane manifest before generating queue jobs. Every lane must have its own gate, dependencies, hold reason, queue state and exact request identity.

No live benchmark queue starts during this phase.

### Phase 1 — integrated lane/cell engine and strict context handling

Implement and regression-test:

- campaign/lane/cell identifiers, dependencies, approvals, statuses, RunIds, attempts and immutable history;
- pilot viability gates, explicit human approval and exact-identity pilot reuse rules;
- independent per-scene/context/preset cells and independent exploratory/conditional lanes;
- local failure holds only the affected cell/lane; shared model/runtime/API/process identity failure holds all dependent lanes;
- unattended execution continues remaining approved independent lanes without mid-queue Y/N prompts;
- held jobs and their reasons remain visible and retained; repaired settings create new versioned lanes/batches and new RunIds;
- explicit resume/recovery that never overwrites old attempts;
- exact rendered prompt/tokenizer/context fit plus unchanged requested output cap and safety reserve;
- no automatic MaxTokens reduction, prompt truncation or silent context change in benchmark mode;
- same-scene sampler-only comparisons preserve context/output cap;
- temporary, journaled context override and clean restore of original launch profiles/model identity at safe boundaries;
- Qwen context restart refreshes API model ID from the new server state before dispatch;
- Qwen pilot scene isolation: one held scene does not abort other independently fit scenes/probes;
- append-only requests/responses, source and prompt hashes, per-stage token records, finish reason/truncation, checkpoint/recovery and human review.

If an exact tokenizer/chat-template path is unavailable, record the limitation and uncertainty explicitly. Do not invent exact counts. Long queues remain held until fit is established under the documented pilot policy.

### Phase 2 — model/runtime-specific technical gates and pilots

**Qwen3.6 1.8.8:** correct visible 96-token smoke 3/3, exact API model identity, unload and owner-verified stop before semantic pilot. Keep 1.8.8 separate from 1.8.9.

**Qwen3.6 1.8.9:** retain the passed technical identity/smoke/unload/stop evidence. Resolve exact rendered prompt/context fit and run its seven-request viability pilot with independent scene/cell holds. Human review required before its 48-job lane can be released.

**Qwen4:** verify both GGUF shards and the external PLE by exact path/size/hash; demonstrate the independent RustingStrata 1.8.9 disk- PLE load; capture measured memory/page state and thresholds; confirm exact API model identity; run visible 96-token smoke 3/3; confirm unload and exact owned-process stop; record durable target evidence. After every context restart, refresh and revalidate the API model ID, model shards, PLE, runtime, context and process ownership. No Qwen4 semantic generation before all gates pass. A Qwen4 failure must not block Qwen3.6.

### Phase 3 — legacy and supplemental benchmark manifests

Preserve the exact 42 core job definitions and their model-specific scene/preset assignments. The six Nemotron follow-ups remain conditional on N4's repeatable win.

Add separate supplemental manifests for:
- Gemma G5 refinement and G4 high-exploration viability;
- Phi P4 same-context BM-AUDIT viability;
- any supported DeepSeek exploratory trace probe after a valid P0 baseline;
- Qwen D viability only after exact D values are approved;
- BM-TRACK, BM-DISTILL and synthetic BM-ROUTE.

Do not make supplemental lanes prerequisites for unrelated core lanes. Do not auto-run conditional follow-ups. Do not add Stheno/Ornith just to fill a matrix.

### Phase 4 — pipeline evidence and pilot gates

- Keep historical v0.16.0 results immutable and do not rerun all 18 cells.
- Prepare the Kestrel repair definitions and third direct-Gemma route. Start with one viability pair; hold if fit/contract/target memory cannot be established.
- Keep Phi semantic helper route held.
- Keep causal P0 repeats held for explicit user approval of the cost/quality trade-off.
- Implement component-economy result fields and exact direct/assisted downstream comparison. Do not reduce the result to one efficiency boolean.

### Phase 5 — installable integrated release

The integrated release must include all necessary code, manifest/schema changes, BAT-first user entry, rollback/recovery, docs and regression tests in one coherent package.

- Windows PowerShell 5.1 parser tests and static contract/JSON/hash validation.
- Lane isolation, shared runtime failure, strict fit/no reduction, context restoration, API identity refresh, pilot reuse, trace-byte/hash provenance, claim-ID integrity, component packet integrity, checkpoint/recovery and resume tests.
- Clean-base installation, exact recognized-version upgrade/preflight, idempotent second run and rollback tests.
- Verify package file inventory, lengths and SHA-256 independently.
- Run at least one current-baseline benchmark and one explicit optimization attempt; compare quality/reliability, not only speed.
- Preserve the exact local Standalone Workbench v0.17.0 runner/module pair and its cooldown/nightly behaviour. Do not replace it with v0.16.x or overlay its timer with a different pacing system.
- Provide BAT-first numbered choices, automatic paths, clear gate states, pause-on-error and no requirement for the user to edit or invoke raw PowerShell commands.

The current PR #4 installer parser defect must be repaired before any package is called complete.

### Phase 6 — target validation and campaign release

Static tests, CI, package creation, installation on a clean CI workspace, installation on the user's target and semantic model qualification are separate states.

The user-facing order must be:

1. Read-only preflight and report of exact installed versions/source hashes.
2. Explicit installer apply/rollback choice.
3. Target validation of the installed files and runtime lifecycle.
4. Only then, separate explicit approval for each semantic pilot lane.
5. Human review of pilot outputs.
6. Separate approval before each long queue.
7. Continue only approved independent lanes and preserve all held/failed evidence.

No automatic benchmark queue starts from installer application.

### Phase 7 — final handover

The executioner must supply exact branch/head SHA, base SHA, files changed, package version, installer ZIP path/hash, complete test results and evidence paths, installed-target version/status, all target runtime/semantic gates, queue manifest hashes and statuses, skipped/blocked lanes with reasons, rollback status, known limitations and BAT-first launch instructions.

Every original requirement must end in one of:
- **DONE + VERIFIED** with exact artifact/path/hash/test/target proof;
- **IMPLEMENTED, NOT TARGET-VERIFIED** with the missing gate stated;
- **BLOCKED** with the diagnostic and next safe action;
- **DEFERRED** with explicit reason and approval boundary.

A plan is not implementation. A CI package is not target installation. A visible completed answer is not semantic qualification.

## 7. Explicit prohibitions

- Do not rerun the December 24 80-job suite.
- Do not rerun all 18 v0.16.0 matched-pipeline cells.
- Do not replace the missing initial standalone 18 with the 18 pipeline cells, 42 legacy jobs, 60 archived jobs or 80 completed jobs.
- Do not rerun the old all-active-pack 60-job batch.
- Do not merge `uploaderworkaround` or its `AutomatedUploads/` tree wholesale into `main`.
- Do not claim the v0.5 programme is implemented because PR #3's v0.6/v0.7 menu or pipeline work passed CI.
- Do not claim PR #4 is packaged while installer preflight fails.
- Do not infer Qwen4 target qualification from source files, commit messages, model-card claims or a gated pilot definition.
- Do not launch a Qwen 48-job queue before the exact runtime gate, seven-request semantic pilot and human review.
- Do not combine Qwen runtime identities or route Qwen engines through the KoboldCpp Runtime Manager without a tested adapter.
- Do not pass DeepSeek ordinary assistant content or regex-extracted think text downstream in the trace-only role.
- Do not use the Phi evidence-map helper route without exact source/item-ID integrity; current disposition remains held.
- Do not promote presets or model roles from one good sample, valid JSON, normal process exit, finish_reason=stop or token speed.
- Do not silently alter installed preset IDs, numeric settings, scene prompts, output caps, source facts, historical run records or old pipeline definitions.
- Do not modify the Qwen4 PLE or any other user data under `E:\RAG`.
- Do not uninstall/reinstall OMEN Gaming Hub, alter drivers, global PATH, unrelated services or the global Windows power plan.
- Do not stop processes by name. Verify exact process ownership and port before unload/stop.
- Do not add arbitrary long idle phases. Respect workload-aware pacing and thermal cycling; use the recovery-safe temporary processor-ceiling transaction for sustained batches and restore exact prior AC/DC values.
- Do not describe missing telemetry as a measured temperature, VRAM, memory or efficiency result.

## 8. Operational constraints that must remain intact

Target: HP OMEN 16-n0033dx, Ryzen 7 5800H, 16GB RAM, RX 6600M mobile 8GB VRAM/gfx1032, Windows 11 / PowerShell 5.1.

- One inference runtime and one generation at a time.
- Four CPU threads and BelowNormal priority where specified.
- Sustained benchmark batches use the recovery-safe temporary 80% Windows processor maximum-performance ceiling, not a TDP or utilisation cap. Restore exact previous AC/DC values on success, failure and recovery.
- Thermal assessment considers peak, time under load and cycling. Avoid unnecessary long idle waits.
- KoboldCpp and its Runtime Manager remain intact.
- Qwen/RustingStrata and KoboldCpp lifecycle are mutually exclusive unless a future explicit adapter demonstrates safe ownership.
- User data and model assets stay outside Git; do not move or rewrite model files.
- Source libraries remain read-only; writable run/memory state is separate.

## 9. Collaboration and staffing decision

**Do not hire another implementation employee during this subproject.** The incumbent has already produced substantial useful work, and changing executioner ownership mid-integration would add another handover boundary before the existing one is resolved.

Keep the current executioner focused on the bounded v0.5/v0.5.1 delivery above. After the package, target state and handover have been independently reconciled and accepted, retire the incumbent and hire a new executioner for the next workstream. The Project Manager will maintain continuity through this branch/document and the final executioner handover. The benchmark reviewer remains available for future evidence/design work; the Orchestrator is consulted at the point the user specified.

A separate permanent QA employee is not necessary yet. The Project Manager will perform the requirements/branch/installation-state reconciliation and use the benchmark reviewer for semantic evidence review. Reassess independent release-audit staffing only if the final package or target evidence shows a specific gap that cannot be closed through this division.

## 10. Authoritative reading order

1. [Executioner read-first benchmark handoff](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/EXECUTIONER_READ_FIRST_BENCHMARK_HANDOFF_2026-12-25.md)
2. [Benchmark Campaign Protocol Amendment v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/BENCHMARK_CAMPAIGN_PROTOCOL_AMENDMENT_2026-12-25_v0.1.md)
3. [Executioner Benchmark Delta Handoff v0.2](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_DELTA_HANDOFF_2026-12-25_v0.2.md)
4. [Execution Campaign Specification v0.5](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md)
5. [Independent Benchmark Review v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/INDEPENDENT_BENCHMARK_REVIEW_2026-12-25_v0.1.md)
6. [Ranked Benchmark Results Assessment v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md)
7. [80-run Quick Score Addendum v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md)
8. [Executioner Evidence Index v0.1](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/EXECUTIONER_BENCHMARK_EVIDENCE_INDEX_2026-12-25_v0.1.json)
9. [Orchestrator Executor Scope Reset](https://github.com/ianbencher-hash/localai/blob/benchmark-review/2026-12-25/AutomatedUploads/Documentation/ORCHESTRATOR_EXECUTOR_RESET_AND_SCOPE_RECONCILIATION_2026-12-25_v0.1.md)
10. [Task Graph Foundation v0.14](https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/LocalAI/Documentation/TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt)

**Source precedence:** raw run records, exact scenes/configuration and target evidence are factual sources. The benchmark assessments are interpretation. The v0.5 specification governs core programme structure; the protocol amendment governs context-relief and speculative/refinement requirements; this Project Manager directive reconciles them into work order, branch discipline, gates and completion proof. Older handovers are historical where superseded.

---

**End of Project Manager Reconciliation and Executioner Directive v0.1.**
