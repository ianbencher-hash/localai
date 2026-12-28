# LocalAI Main Project Continuity Context

**Snapshot:** 2026-12-26  
**Purpose:** Preserve durable project intent, historical reasoning, governance, and source-provenance context for future continuity chats.  
**Status:** Context document only. It supplements current code, benchmark evidence, and the Project Manager's latest state/authorization record.

**Current operational state:** Read [PM_STATE.md](./PM_STATE.md) first for the rolling PM status, controlling order, authorization gates and next decision. Update that record after every materially relevant PM response.

## 1. How to use this document

This document explains why the project is shaped as it is. It is not an implementation manifest and does not prove that a feature is installed or qualified.

For a new session, use this authority order:

1. Live repository branches, commits, PRs, exact source files and package contents.
2. Current target evidence supplied by the user: exact local hashes, logs, installer results, runtime responses and benchmark outputs. GitHub source does not prove local installation.
3. Latest Project Manager state and authorization record.
4. LOCALAI_SHARED_CHAT_CONTEXT.md for the earlier compressed continuity baseline.
5. This document and the private historical conversation archive for design rationale.
6. Older assistant suggestions are proposals only unless the user explicitly adopted them or later evidence confirms them.

Label important claims confirmed, user-reported, inferred, planned, untested or superseded. Never promote a static check or CI result into a target-machine PASS.

## 2. Historical source and privacy

The private Library archive "llm project related conversations(1).zip" was inspected on 2026-12-26.

- SHA-256: 45022525e85f65570e60eea6cb35a72ab511b819259412d116b43a9f134098fc
- Size: 1,903,148 bytes. ZIP integrity passed.
- 17 distinct conversation IDs, each with TXT and Markdown representations: 34 archive members, not 34 independent chats.
- Conversation creation dates span 2026-12-12 through 2026-12-20; latest export updates are dated 2026-12-20.
- The archive predates the current GitHub implementation and formal PM / Executioner / Benchmark Reviewer role split.

The raw archive remains private. Do not upload transcripts or the raw ZIP to this public repository; some chats contain unrelated personal and RPG material. This document retains only durable engineering requirements and public-safe summaries.

The 17 chats comprise three explicit LocalAI setup / RAG / benchmark conversations; ten evolving "Reddit Filtering Requirements" conversations that also contain substantial LocalAI pipeline, benchmark, thermal, recovery and launcher discussions; and four Star Wars RPG chats. The existing LOCALAI_SHARED_CHAT_CONTEXT.md already condenses much of this historical material and repository/model context through its stated cutoff. This file adds rationale and the Dec 26 GitHub/governance layer rather than replacing it.

### Historical source register

| Conversation | Date range | Main relevance |
|---|---|---|
| Assess local LLM setup | Dec 13–20 | Hardware fit, model capability versus latency, RAG goals, Windows-native setup. |
| Benchmark Scene Continuation | Dec 15–20 | Multi-stage analysis/review/writing experiment, incomplete benchmark result, calculation verification and token budgeting. |
| Local LLM RAG Setup Guide | Dec 15–20 | Read-only source library, retrieval expectations, staged model roles, logs and disagreement/revision handling. |
| Reddit Filtering Requirements (base and 1–9) | Dec 17–20 | Mixed engineering thread: RAG/pipelines, thermal management, benchmarking, recovery and a separate feed-filtering idea. |
| Start Star Wars RPG (5–8) | Dec 12–17 | Private campaign continuity and examples of demanding LocalAI use cases. |

The titles are source references; raw export IDs and transcript bodies remain private. RPG story details are deliberately excluded.

## 3. Durable project goals and design principles

### Local-first, Windows-native, low-complexity

The original objective is a practical, private local-LLM environment that can operate independently as far as practical and eventually support offline use. Preferred defaults are Windows-native tools, readable/editable BAT and PowerShell, plain text / Markdown / JSON / JSONL, minimal additional runtimes, and recoverable steps. Avoid unnecessary Linux servers, background services, opaque installers, XML/ZIM dependencies and elaborate setups that are hard to inspect.

Quality matters more than token speed. Waiting minutes for an interactive result or allowing a long job to run overnight can be acceptable when quality gain is real. This does not justify uncontrolled CPU load, unbounded context or unverified installation complexity. Large downloads and indexing must account for rural download speeds, data limits, storage headroom and temporary write requirements. Give realistic size estimates before recommending large downloads.

### Read-only sources; separate writable memory

A foundational requirement from the first RAG discussions:

- Source/reference material stays read-only to the model and tools.
- The model may retrieve and analyze sources, but must not edit originals.
- Generated memories, logs, indexes, intermediate files and outputs belong in separate writable locations.
- Preserve provenance and source originals; write cleaned derivatives elsewhere.
- Distinguish direct source evidence from summaries, interpretations, model-generated notes and hypotheses.

The desired RAG capability is ambitious: retrieve and compare relevant material from books, language references, factual sources and project corpora to support analysis before editing or answering. This is a design target, not a claim that a current model can reason perfectly over an entire corpus.

### Corpus format decisions

Early discussions considered ZIM/Kiwix collections and a separate local retrieval service, but the user rejected a Linux-server dependency as a poor default. Work moved toward bulk plain text where available.

The source correction is explicit: the relevant collection was PlaintextWikipedia by ffatty, not FineWiki. Keep .txt.gz originals rather than creating duplicate expanded text files. Finnish JSON required a separate conversion path. The user later confirmed the final universal converter worked. Treat that conversion work as completed historical work unless asked to revisit it.

Do not infer the active source-library path from old handovers. The RAG root was later migrated to E:\RAG. Check current configuration before path-sensitive work; do not write to E:\RAG without explicit authorization.

### Specialized model roles and auditability

The early conversations established a multi-stage design rather than expecting one small model to do everything:

- Independent analysts produce separate conclusions.
- Reviewers challenge evidence, omissions, assumptions and arithmetic.
- Analysts get a bounded opportunity to revise after critique.
- The final writing model receives verified facts and constraints, not an unfiltered stream of speculative debate.
- A deterministic controller records stages and evidence externally.
- Disagreements and unresolved points remain visible; do not force consensus where evidence is insufficient.

An unresolved character-knowledge example established a general contract: retain initial positions, critique, revisions, source checks, final status and the evidence that would justify revisiting the issue. Campaign-specific names and plot details are intentionally omitted.

These ideas evolved into the current pipeline, task-graph, output-contract, recovery and verification work. Early debate BAT scripts are historical design material, not proof of installed or current implementation.

### Deterministic verification

A model could reason through a calculation and still produce an incorrect or unsupported final answer. The user explicitly wanted deterministic calculation verification as a separate control. Treat extracted numerical claims, operands, units, tolerances and verifier results as independent evidence. A model's confidence or internal reasoning does not replace deterministic calculation. Preserve unsupported values as unsupported rather than guessing.

### Handoffs and context budgets

Token limits repeatedly affected multi-stage experiments. Durable requirements:

- Allocate input and output budgets per model/stage, not one generic allowance.
- Preserve user obligations, caveats, questions and remarks through handoffs.
- Compact handoffs without deleting downstream-critical facts.
- Preserve the exact final output separately from condensed continuation memory.
- Condense source records once; do not recursively summarize summaries until useful information disappears.
- Make outputs incrementally visible where practical and write inspectable stage logs.
- Model KV cache is not the RAG index or external source library.

Check current implementation before applying these historical designs. The early scripts are not production specifications.

### Benchmarking and model qualification

The user wants evidence that models work for intended roles, not a generic leaderboard or raw token-speed ranking. Historical requirements included role-specific scenes, model-specific presets, controlled comparisons and deliberately speculative settings. Preserve positive and negative evidence. A failed result can still reveal a model limitation.

Do not silently retire old benchmark evidence. If a benchmark leaves the active menu, preserve its source, outputs, settings and identity in the archive. Keep exact model identity, input hash, preset, runtime, context, sampler settings, token budgets, finish reason, output integrity, classification and deterministic verifier results.

A helper model succeeds only when its cost is outweighed by reliable downstream workload reduction or quality improvement, with correct handoffs and no evidence loss. Token reduction alone is not success.

The Standalone Model Benchmark Workbench is a legacy, model-centred KoboldCpp benchmark environment for the original model set. Do not add Qwen3.6 or Qwen4 to it merely because they are part of the wider programme.

### Thermal and hardware constraints

Historical target-machine evidence recorded CPU temperature reaching about 101°C during sustained CPU-heavy indexing with other workloads active. The user also reports thermal sensitivity in CPU-heavy games and rare thermal shutdowns. These are user-reported operating facts, not universal hardware specifications.

- Cap CPU threads and lower process priority for sustained CPU-heavy work where practical.
- Avoid unbounded long-duration CPU saturation.
- Pacing should consider peak temperature, duration, repeated thermal cycling, fan behaviour and workload; more idle time is not automatically safer.
- Do not fabricate sensor readings. Sensor-aware control remains unqualified until its source and target behaviour are demonstrated.
- Do not casually remove/reinstall OMEN Gaming Hub or alter drivers, fan curves, BIOS or global power settings.
- Keep inference/model processes serialized unless separately validated.

Current hardware summary: HP OMEN 16-n0033dx, Ryzen 7 5800H, RX 6600M mobile RDNA2 with 8 GB VRAM, 16 GB system RAM. The user's particular GPU power configuration was reported above generic reference assumptions; distinguish local measurement from card-wide claims.

## 4. Adjacent workstreams

### Feed / Reddit / weather filtering

The ten-chat Reddit Filtering Requirements thread is not merely a Reddit task. It also contains a separate personal information-aggregator idea across Reddit feeds, RSS/news and weather.

Durable requirements include user-invoked bounded runs (historically around two or three per day), not an always-on crawler; separate interest profiles and criteria; deduplication and ranking to avoid a firehose; and preserving native forecast resolution. Do not interpolate a three-hour forecast and present it as though the source provided hourly forecasts.

Keep this adjacent workstream separate from current LocalAI core scope. A shared dashboard may eventually be sensible, but it needs an explicit programme decision.

### RPG as an evaluation workload

General LocalAI requirements illustrated by the RPG chats:

- Do not choose the user's player-character actions, speech or decisions.
- Track chronology, location, inventory, currency, relationships and unresolved threads when that workflow is explicitly in scope.
- Separate established facts, character knowledge, beliefs, suspicions, inference and GM hypotheses.
- Retrieve prior evidence before making continuity claims.
- Do not turn a speculative plot suggestion into an established fact.

The RPG transcripts contain campaign-specific material. Keep it in private project memory/archive, not the public LocalAI repository.

## 5. GitHub and governance snapshot (2026-12-26)

The connected public source repository is ianbencher-hash/localai. Repository contents, staging branches, open PRs and local installation remain distinct.

### Branch and PR state checked live on Dec 26

- Default main HEAD: 7e4764ae7cb26f31debb9ca440d52af37dd91248.
- PR #7, branch execution-campaign-v0.5-clean-main: open and unmerged; head 8d164b4fb2d58fef83e7d5c836360f0c6932871d, based on the above main SHA. It contains the clean execution-campaign reconciliation and Windows PowerShell 5.1 installer lifecycle tests. It excludes target installation, inference, semantic queue release, preset promotion and E:\RAG changes.
- PR #8, branch qwen36-semantic-pilot-readiness-v0.1: open and unmerged; head 64e15eebab04608872ad076198a9189541f9000f, based on PR #7 head. It prepares a bounded Qwen3.6 / RustingStrata 1.8.9 seven-request semantic pilot, but does not authorize target install, runtime start, inference, queue release, pilot execution, full matrix, preset promotion, Qwen4 changes or merge.
- PR #6, branch project-management/executioner-order-2026-12-25: open and unmerged; documentation-only PM assessment and Executioner evidence-reuse / continuation protocol.

These are point-in-time identities. Recheck live GitHub before any branch or source action. An open PR is not an approved merge or installed feature.

### Formal roles

- Project Manager (PM): owns programme scope, priorities, sequencing, work orders, risks, acceptance and authorization gates.
- Executioner: performs bounded source reconciliation, implementation, integration, tests, packaging, checkpointing and target-safe operator workflows after authorization. Does not independently change programme priorities or promote models.
- Benchmark Reviewer: independently interprets benchmark evidence and assesses qualification. Does not edit implementation code or redesign the launcher as part of evidence review.
- Continuity / project-assistance chat: preserves history, checks source provenance, provides scoped consultation and prepares proposals. It does not replace PM authority, Executioner implementation ownership or Benchmark Reviewer independence.
- User: retains approval for target install/update, reboot, live runtime/inference, semantic pilot or queue/matrix release, model/preset promotion and merges where the PM gate requires it.

A proposed work order in a continuity note is not an issued authorization. Keep actual orders and acceptance with PM materials.

### Qwen and legacy Workbench separation

The Standalone Model Benchmark Workbench v0.17.0 belongs to the original model-centred KoboldCpp path. It is protected legacy infrastructure, not deleted or overwritten to make room for newer campaign menus.

Qwen3.6 and Qwen4 use separate RustingStrata paths; they are not members of the legacy Workbench registry. Qwen4 must first work and be benchmarked through its existing RustingStrata route. General-launcher integration is a later requirement. Qwen3.6's current PR #8 work is a separate semantic-pilot readiness lane; do not infer Qwen4 qualification from it.

Keep KoboldCpp and RustingStrata lifecycle ownership explicit and avoid conflicting model servers/inference processes.

### Repository, staging and target distinction

- main is canonical default source, subject to live verification.
- PR branches contain proposed source and tests, not necessarily merged or installed.
- uploaderworkaround is an intake/staging branch; do not merge it wholesale.
- AutomatedUploads/intake files, an installer package, PR source and the user's C:\LocalAI working copy are different things.
- An inventory snapshot is metadata, not a complete backup; entries may be not-compared and excluded directories may be absent. E:\RAG is outside the tracked snapshot.
- Exact local bytes and line endings matter. Recalculate SHA-256/Git blobs and document CRLF normalization.

## 6. Five-file source reconciliation (2026-12-26)

The user's five-file archive passed supplied SHA-256 and inventory identity checks. The resulting classifications are:

| File | Interpretation | Handling |
|---|---|---|
| Workbench v0.16.4 documentation | Authentic historical snapshot; later tracked document adds a queue-wide 80% processor-ceiling clarification. | Preserve as historical evidence; do not replace newer docs with it. |
| Model inventory notes | Authentic older inventory; later reconciliation distinguishes reported downloads from inspected files and records Qwen3.6/Qwen4. | Preserve as historical evidence; do not use as current inventory. |
| Launcher/Core/Launcher.ps1 | Authentic local patch. It skips module ID standalone-model-benchmarks during menu discovery, logs that it is hidden, and leaves Workbench files/evidence intact. | Promote this behavior through a separate narrow source change; do not replace the tracked file with the older local copy. |
| PipelineRunner/module.json | Authentic old manifest. PR #7 / PR #8 base adds SelectedModelConfiguration.ps1 and ThermalPacing.ps1 to RequiredPaths. | Manifest synchronization is separate. The existing Execution Campaign installer checks existence but does not hash or replace this file. |
| PipelineRunner/run.ps1 | Authentic runner source matching the installer baseline after CRLF-to-LF normalization. PR #8 adds a one-line StrictMode-safe variable-existence check. | Use the existing Execution Campaign v0.5 installer; no independent overwrite. |

Branch-specific manifest facts, checked live on Dec 26:

- Default main manifest blob: 998ef2fa42a3021b562fd71928b94337a01f7d5d. It does not yet include the two additional RequiredPaths.
- PR #7 / PR #8 base branch manifest blob: 701cb6705240926ee3095d9878f5db126b23a232. It adds Launcher/Engine/SelectedModelConfiguration.ps1 and Launcher/Engine/Compute/ThermalPacing.ps1.
- Supplied local older manifest blob: 2075f2d37ab5fe8d5e54146121588f224dac3bfa.

Do not describe the PR branch manifest as already present on default main.

The tracked Launcher/Core/Launcher.ps1 blob on main, PR #7 and PR #8 is eed682bfc9f564fae95204145f4e55776704accf and does not contain the local Workbench suppression block. The supplied patched file blob is ce67ef38bca18732baa1c3719dd4634f4b5d0d27.

No source, installer, target, benchmark, queue or repository branch was modified during the five-file review.

## 7. Follow-up boundaries

1. Promote the launcher menu suppression through a narrow tracked-source change with regression coverage proving that only the intended module ID is hidden and its files are untouched.
2. Handle the PipelineRunner manifest through a separate exact-baseline synchronization/package decision. The current installer does not update it.
3. Use the existing installer for PipelineRunner/run.ps1; no separate runner patch is justified by the supplied archive.
4. The next archive update should contain only new chats since the previous cutoff, deduplicated by conversation ID.
5. This document does not authorize target install, runtime start, inference, benchmarks, queue/lane release, preset promotion, merge or E:\RAG modification.

## 8. Next-export protocol

For a future private export:

- Include only chats after the previous cutoff unless correcting a specific older source.
- Deduplicate TXT/Markdown representations by conversation ID.
- Record archive filename, ZIP SHA-256, conversation title, created/updated dates and scope category.
- Read actual user decisions/outcomes; do not assume an assistant recommendation was adopted.
- Add only durable new facts, corrections, decisions and unresolved items. Preserve dated history and explicit supersession.
- Keep raw archives and private RPG transcripts in the private Library, never the public repository.

---

**Last reviewed:** 2026-12-27.  
**Authority:** Context and rationale only. Current PM orders, source code, benchmark evidence and user authorization remain controlling.


## 9. Comprehensive product direction and durable requirements (2026-12-27)

LocalAI's product design is to define the **complete intended product**, not merely polish or reorganize the current launcher. Keep the following distinct:

1. Complete product end-state.
2. First usable release, which is deliberately constrained to fixed workflows and deterministic campaign generation, with an approved condition set, controlled single-module tests and fixed/simple pipeline workflows.
3. Verified current implementation at exact repository, package, installed-target, runtime and semantic evidence levels.

The controller and session-memory architectures are long-term destinations. An adaptive autonomous controller or fully generalized orchestration platform is not implied for the first release. Direct model chat remains independently usable; pipeline stages are internal work, and the final result returns to the originating user conversation.

Every benchmark path must converge on one supported benchmark execution boundary. Benchmark work has a mandatory, owner-configurable temporary Windows maximum processor-performance ceiling with 80% initial default. This particular cap applies to benchmark execution only, not ordinary assistant chat or RPG inference. AC and DC are treated independently; LocalAI never raises a side above either the configured request or that side's original value. Exact power scheme/original values are journaled before change, application is read back before inference, restoration is verified, and external changes are never silently overwritten. Unresolved restoration conflicts remain visible and block subsequent benchmark work until safely recovered. Campaigns freeze the requested value and policy revision. The valid configurable range and 100% semantics remain design decisions.

Benchmark evidence must distinguish the immutable planned manifest/job from each unique execution attempt and its append-only stage/generation records. Retries and resumes do not rewrite the plan. Provenance includes source/runner, manifest, scene/rubric, effective request, model/runtime/profile and actual deviation identities.

Memory is a state/provenance architecture rather than summarization alone. Immutable source history remains recoverable; structured events preserve what was said or executed and their provenance/status; active continuity is a rebuildable projection; indexes are discovery layers. A recorded statement is not automatically a committed fact or state change. Corrections append evidence-linked events; summaries cannot manufacture authoritative RPG chronology, inventory, money, payer or relationships. Internal stages retain their records, but user-facing results return to the originating conversation.

The comprehensive RPG end-of-session checkpoint is taken on the last round of the user's playing session for the day, regardless of round 20 or an in-world calendar transition. It is independent of configurable round checkpoints (such as 5, 11 and 20), the computer clock and fictional dialogue. Design must represent an explicit, unambiguous session-end signal.

Capability classification uses two axes: **functional disposition** (retain, integrate differently, redesign, replace, archive, new) and **roadmap status** (first release, later release, deferred, future possibility). The current PM/QC/Design/Engineering structure provides principles for authority, independent verification, handoffs and human approval; it is not a mandatory first-release product feature. Any book/simulation purpose remains a philosophical hypothesis/future possibility, separate from observable organizational evidence and not a proven core product purpose.

These requirements guide the comprehensive Design goal-line. They do not approve implementation or target activity. The goal-line must be reviewed and accepted by PM before Engineering defines implementation architecture or bounded orders.


## 8. Broker/HGC failure and process-boundary clarification — PM Decision 21 (2026-12-28)

PM Decision 21, Issue #5 comment [8146343272](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146343272), accepts QC-ENG-ARCH-009 as PARTIAL with no FAIL. The following are the PM-selected requirements for a separate controlled documentary revision; they are **not yet final architecture acceptance, implementation or target proof**.

### HGC loss while Broker survives

HGC remains the only admission/outcome/retry/lease authority; Broker remains the only normal process/thread/Job control owner. Broker cannot accept new prepare/launch/resume work without live authenticated HGC authorization. If the one-use durable resume acknowledgement was not validated, Broker must not resume; it may clean up only its exact suspended child through retained handles and must confirm exit. If the acknowledgement was already validated, that single authorized resume may proceed exactly once despite subsequent HGC loss. A bounded workload already resumed continues under existing Broker/Job supervision to terminal process/descendant/output evidence; HGC loss alone is not cancellation. Broker retains facts but cannot declare outcome, authorize retry, release the lane/P6-A lease or restore policy. Relaunched HGC reattaches to the same ProcessExecutionId/MessageId and reconciles the existing journal. Unresolved evidence remains OutcomeUnknown/BlockedUnresolved. No independent Guardian or Session 0 service is added.

### Restricted HGC recovery observation

HGC observer rights remain SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION. Positive recovery observation requires a durable, integrity-protected Broker ProcessStartedInJob record with exact PID/creation FILETIME and matching launch/Job identity evidence. HGC rechecks exact PID/creation identity and uses only documented limited-rights observations. Launch hashes, working-directory/environment identity and workload IDs are compared from the durable Broker record against HGC's immutable intent; HGC does not claim to read remote command line, working directory or environment. If the durable identity record or any required independent fact is unavailable, incomplete or ambiguous, no candidate is promoted and the state remains UnknownOrUnstable/BlockedUnresolved. No PROCESS_VM_READ, control or Job rights are added.

### Resume authorization versus native API evidence

The HGC-side durable event is named ResumeAuthorizationCommitted and its counter ResumeAuthorizationCommitCount. One DispatchId identifies the single-use authorized attempt, but its existence is not proof of native ResumeThread API entry or child resumption. Broker separately records actual ResumeThreadApiEntered and ResumeThreadApiReturned evidence/counters; ProcessResumedCount advances only when the native return reports previous suspend count exactly 1. Uncertain Broker evidence remains OutcomeUnknown under the same DispatchId, without retry or resource reuse.

### Standard-stream handle inheritance

Use PROC_THREAD_ATTRIBUTE_HANDLE_LIST with the existing STARTUPINFOEX Job-list attribute and STARTF_USESTDHANDLES. Whitelist only child stdout/stderr capture handles and an adapter-defined stdin handle where required. The exact selected child-side handles are inheritable and bInheritHandles=TRUE is used only with that list. Job, Broker control, IPC and journal handles remain non-inheritable and excluded. Failure is pre-CreateProcessW fail-closed; there is no broad-inheritance fallback.

The next PM action is a separate PM-owned documentary revision of the three PR #20 dependent documents, stacked on exact PR #20 head. PR #20 itself and all earlier pinned PRs remain unchanged. A separate exact-pin QC follow-up is required after the new revision. No implementation, test construction/execution, target operation or release authorization follows from PM Decision 21.
