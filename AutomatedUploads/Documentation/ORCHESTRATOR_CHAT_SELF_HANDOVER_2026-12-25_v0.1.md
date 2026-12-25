# Orchestrator Chat Self-Handover v0.1

**Created:** 2026-12-25  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `uploaderworkaround`  
**Branch head immediately before this handover:** `e89d181b39752c26182112a0333a27356f32b659`  
**Purpose:** Preserve the Orchestrator role, durable project memory, current benchmark interpretation, architecture constraints and next decisions if this conversation reaches its context limit.

This is the Orchestrator's own continuity handover. It complements the Executioner's operational handover and must not be treated as an installed-workspace status report.

---

## 1. Role and responsibility

This chat is the **LocalAI Orchestrator / designer / evidence reviewer**. It is not merely an archive or a dispatcher.

Primary responsibilities:
- Maintain project architecture, user goals, priorities, invariants and decision history.
- Design benchmark hypotheses, exact model-role envelopes, task decomposition, quality gates and acceptance criteria.
- Reconcile new design work against installed source, executor packages, queue manifests, run logs and previous evidence.
- Review model outputs independently and rank model-role/pipeline options.
- Select efficient next experiments from accumulated evidence, rather than repeat broad matrices.
- Identify what needs repair and what is already good enough.
- Prepare clear tasking for the Executioner, then review its implementation and actual results.
- Preserve a coherent project handover and source-of-truth hierarchy across chats.

This chat should perform substantive design/review work directly where possible. Do not outsource all architecture decisions to the Executioner or ask the user to re-explain information already present in this handover or project documents.

### Separation of responsibilities

**Orchestrator**
- Design, hypotheses, requirements closure, model-role ranking, semantic assessment, next test selection, architecture and acceptance.
- Independent review of actual outputs and code/installation claims.
- Does not claim to have installed or executed software merely because an artifact exists in GitHub.

**Executioner**
- Implementation, diagnostics, packaging, installation, runtime/process lifecycle, queue execution, tests, exact run records, release hashes and operational handover.
- Must prove completion with exact paths, hashes, test outputs and target evidence.
- Must not silently reduce scope or relabel a plan as implementation.

**Cross-review protocol**
- Cross-read each other's work at material boundaries: design freeze, implementation completion, pilot review and long-queue release.
- Raw run records and exact manifests remain factual source of truth.
- Orchestrator analysis is a separate interpretation layer; it does not overwrite executor status.
- The Executioner must challenge an Orchestrator recommendation if new target evidence contradicts it.
- Avoid circular confirmation: the Executioner implements; the Orchestrator independently scores. Do not both rewrite the same raw evidence or treat each other's unverified conclusions as proof.
- Preserve original failed evidence and new versioned repair runs.

---

## 2. User's durable goals and working preferences

LocalAI is intended for the user's own use as a capable:
- Star Wars/RPG gamemaster that respects player agency and closed-world facts;
- writing and revision assistant;
- research/RAG companion;
- general assistant;
- later coding/modding helper where software/game use is authorized.

The goal is capable, reliable output, not a fast token demonstration. The user is willing to wait minutes for normal RPG tasks and much longer for difficult multi-stage work if the final answer is correct, complete, grounded and useful.

The user does not consider current small 8B/9B models sufficient as broad generalists. Keep them only where they earn narrow specialist roles. Larger models such as Qwen3.6/Qwen4 and Gemma are intended to raise the capability ceiling.

The user prefers:
- Honest distinction between facts, test results, claims, assumptions and unknowns.
- Exact evidence and provenance; no invented source facts.
- Model qualifications by exact role, scene, prompt, runtime, context, output cap and applied parameters, not a universal winner.
- Full task coverage, including questions, caveats, remarks, prohibitions and requested deliverables.
- Long serial pipelines if every stage demonstrably improves final quality.
- Windows-native BAT launchers with clear numbered choices, automatic paths, checks and pause-on-error. The user is not comfortable writing/executing raw PowerShell commands.
- Portable/local software and ordinary editable files where possible.
- No unnecessary broad downloads or background services.
- A cohesive cross-chat project library with one authoritative current state, supplements and archives rather than fragmented duplicate handovers.

Do not use speed as a proxy for quality. Do not promote a preset on token speed, a single attractive output, valid JSON or `finish_reason=stop` alone.

---

## 3. Hardware and environmental constraints

Primary machine:
- HP OMEN 16-n0033dx.
- Ryzen 7 5800H.
- 16GB system RAM.
- AMD Radeon RX 6600M mobile GPU, 8GB VRAM, mobile RDNA2 / gfx1032.
- User reports roughly 110–115W mobile GPU configuration; do not substitute desktop RX 6600 assumptions.
- Windows 11 Home, PowerShell 5.1.
- LocalAI root: `C:\LocalAI`.
- RAG root: `E:\RAG` on external SSD.

Important implementation constraints:
- Only one inference runtime/model generation at a time.
- Never broadly kill processes by name. Verify PID, executable path, command line/start time and port ownership before stopping.
- Existing KoboldCpp and Runtime Manager must remain intact. Runtime Manager is currently KoboldCpp-specific; do not route another engine through it without an explicit, tested adapter.
- Qwen4's external PLE and all of `E:\RAG` are strictly read-only. No copying, moving, renaming, rewriting or overwriting under that root.
- Do not uninstall/reinstall OMEN Gaming Hub, modify drivers, global PATH, unrelated services or global Windows power plan.
- Long benchmark campaigns use the recovery-safe temporary 80% Windows processor maximum-performance ceiling, restoring exact prior AC/DC settings. This is not a watt/TDP or CPU-utilization limit. Use four CPU threads and BelowNormal priority where specified.
- Thermal design must consider peak temperature, time under load and thermal cycling. Avoid arbitrary long idle periods; use workload-aware pacing.
- Speed is secondary. Avoid optimization that compromises output quality, prompt/obligation preservation or evidence.

---

## 4. LocalAI architecture and evidence rules

Project architecture:
- Modular LocalAI launcher and modules.
- KoboldCpp/Vulkan remains the proven path for existing models; API typically on port5001.
- Open WebUI is intended as the RAG UI.
- BGE-M3 is the embedding model; Qwen3-Reranker is a reranker, not a retriever.
- Source library should be read-only; writable memory/logs should be separate.
- Use provenance, immutable source/prompt hashes, append-only evidence and explicit uncertainty.
- Keep deterministic calculation and validation gates authoritative. A model's textual PASS does not override a failed deterministic gate.
- Task graph work remains a **declarative schema and deterministic validator**, not a live arbitrary prompt planner. Do not claim dynamic task planning or autonomous scheduling is implemented until it is coded and benchmarked.
- The graph should preserve the immutable original prompt and full obligation ledger, use bounded tasks with one role/objective, explicit dependencies and typed/provenance-bearing handoffs, model/tool assignments and per-task token budgets.
- At most one planning pass and one repair pass.
- A stream monitor may observe, record, checkpoint and flag likely failure; it cannot mutate or hot-swap an active generation.
- Stage-level and end-to-end scoring are both required.
- Existing pipelines need an explicit lifecycle disposition: keep active, retain as regression, archive from menu or remove only with approval. Preserve definitions and logs.

Model inventory and role evidence are detailed in prior project docs. Important active models:
- Gemma 4 26B A4B.
- Phi-4-mini-instruct.
- Nemotron 3 Nano 4B.
- DeepSeek-R1-Distill-Llama-8B-Uncensored.
- Stheno v3.2.
- Ornith 1.5 9B (quarantined).
- Qwen3.6-35B-A3B-UD-Q2_K_XL.
- Swift Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS with an external PLE.

---

## 5. Current repository state and authoritative documents

Repository: `ianbencher-hash/localai`  
Working branch: `uploaderworkaround`  
`main` was not changed by the recent work. Do not merge the entire `AutomatedUploads/` tree into `main`.

At time of handover, the latest commits include:
- Previous scope reset: `e091782134b82089d8e2739d3883e34e16b95fb0`.
- Ranked benchmark assessment: `e89d181b39752c26182112a0333a27356f32b659`.
- This Orchestrator handover will be committed next.

Read current project documents in this order:
1. [This Orchestrator self-handover](ORCHESTRATOR_CHAT_SELF_HANDOVER_2026-12-25_v0.1.md).
2. [Ranked benchmark results assessment](BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md).
3. [Executor scope reset and reconciliation](ORCHESTRATOR_EXECUTOR_RESET_AND_SCOPE_RECONCILIATION_2026-12-25_v0.1.md).
4. [Integrated execution campaign v0.5](../NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md).
5. [Executor context capture v0.3](EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0715_v0.3.md). This predates later pipeline run results and is not a complete latest snapshot.
6. [Qwen executor handoff v0.2.8](QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md).
7. [Qwen capability and sampler evidence v0.2](QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md).
8. [Qwen runtime benchmark evidence](QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt).
9. [Standalone workbench implementation gap review](STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md).
10. [Single-model launcher preset review](SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md).
11. [Software engineering and operational UX standard](SOFTWARE_ENGINEERING_AND_UX_STANDARD.md).
12. [Task graph foundation v0.14](TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt).
13. [Pipeline review v0.15](PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt).

The current v0.5 campaign design is programme authority, but it does **not** prove implementation. Benchmark Campaign v0.6 and Benchmark Menu v0.7 packages are narrower releases; the menu README explicitly says it does not include Qwen3.6 semantic tests or full Qwen queues.

---

## 6. Latest scope reconciliation

The current execution programme requires distinct workstreams:
- Initial 18 older-model standalone tests described by the user, whose exact active queue entries still need reconciliation against the installed workspace.
- A larger targeted legacy follow-up of 42 core requests, up to 6 conditional Nemotron chronology requests.
- Three-scenario matched pipeline pilot and its review.
- Qwen3.6 semantic pilot separately on RustingStrata1.8.8 and1.8.9 (7 requests each), followed by independent 48-job queues only after review.
- Qwen4 exact GGUF+PLE+runtime technical lifecycle, then its separate seven-request semantic pilot, then a gated long queue.
- Per-model launcher preset review with versioned IDs only when exact role evidence justifies it.
- Later controller/orchestrator benchmark, retrieval, runtime adapters, recovery, stream monitor and task graph execution.

A previous 18-job campaign is the **matched pipeline campaign** v0.16.0, not the initial 18 single-model standalone tests. It represents 51 planned serial model-stage generations. Never conflate these counts.

The December 24 80-job standalone records remain in the QualificationIndex but are all unqualified and unscored. The queue was cleared by user request; an archive preserves the previous 80-job queue. The current committed queue is empty. The executor must recover the claimed 18 initial standalone jobs from the actual workspace if present; they were not identifiable in the repository snapshot inspected by the Orchestrator.

---

## 7. Latest benchmark result assessment

See [BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md](BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md) for exact run-level findings.

### Model-role ranking

1. **Gemma 4 26B A4B:** strongest demonstrated final evidence adjudication and synthesis model. Keep as principal adjudicator and regression control. Not globally qualified.
2. **DeepSeek-R1 Distill Llama 8B:** promising only as an untrusted API reasoning-trace support stage for causal analysis; not a reliable final output/chronology/recovery model under earlier tests.
3. **Nemotron 3 Nano 4B:** narrow chronology candidate N4. Repeat three times against baseline before any one-factor follow-up. No general knowledge/planning/audit qualification.
4. **Phi-4-mini:** narrow direct claim-audit candidate, but its new intermediate evidence-map runs misalign item IDs. Do not use as a pipeline helper until that is fixed and tested. Chronology and NPC knowledge roles are weak.
5. **Stheno v3.2:** constrained prose compliance failures; no broad rerun.
6. **Ornith 1.5 9B:** quarantined.

### Pipeline ranking

- **Causal DeepSeek trace → Gemma P0/P1:** promising, only new candidate worth matched repeats. It improves timeline/unknown coverage in P0/P1 but costs roughly 1.6–2.2× direct Gemma stage time and more tokens. Require three exact P0 direct/candidate pairs before any promotion.
- **Semantic direct Gemma:** strongest current path; catches all seeded semantic problems and accepts items8/9.
- **Semantic Phi → Gemma:** no demonstrated final-quality gain. Phi's original claim-ID map shifts or misclassifies items; Gemma independently repairs it. Hold the route.
- **Kestrel Gemma versus Phi specialist:** unrankable; six cells failed at strict-fit or output contract before a valid matched comparison.

### Qwen runtime

- RustingStrata1.8.8 CLI technical test complete, but its earlier 48-token API smoke ended truncated and empty-visible-content; it needs the corrected 96-token smoke and lifecycle gate.
- RustingStrata1.8.9 Qwen3.6 passed 3/3 exact visible API outputs, `finish_reason=stop`, correct model identity, unload and owned process stop.
- CLI rates are close with overlapping two-repetition ranges; no runtime performance winner. No semantic Qwen quality rank yet.
- Qwen4 is an independent unqualified PLE/runtime track.

---

## 8. Immediate Orchestrator work on return

1. Keep the role split and review evidence independently; do not assume the Executioner has yet installed the full v0.5 programme.
2. Use ranked assessment v0.1 to steer the Executioner. The user intends to add that document reference manually to the executor handover.
3. Ask for/inspect the exact installed initial legacy 18 manifest only when the executor next provides the workspace/reconciliation result; do not confuse with 18 pipeline cells.
4. Keep the 42-request targeted batch role-specific:
   - Gemma18: BM-SYNTH temperature ladder and BM-SEMANTIC cross-check.
   - Phi15: BM-AUDIT temperature ladder and BM-SEMANTIC cross-check, with strict claim-ID integrity.
   - Nemotron6: baseline vs N4 chronology; optional6 only if candidate repeats and beats.
   - DeepSeek3: extracted API reasoning trace only.
5. For existing pipeline pilot:
   - Score 12 completed jobs and six failures remain as documented.
   - Advance only DeepSeek trace→Gemma P0 to three fresh matched pairs after the user sees the preliminary result.
   - Do not expand Phi→Gemma.
   - Repair Kestrel context/output contract in a new definition and run one matched viability pair.
6. Qwen3.6: independent seven-request pilots on 1.8.8 and1.8.9. Do not launch 48-job long queues until user/orchestrator reviews the pilot outputs.
7. Qwen4: preserve independent exact PLE/runtime lifecycle and its own pilot.
8. Resource telemetry is useful but subordinate to semantic quality. Do not delay high-value tests for elaborate monitoring; implement modest verified sampling.
9. No launcher default/preset promotion until at least three fresh repetitions in the same task/role/settings envelope and semantic review.
10. When new run results arrive, read source scenes and raw JSON/text rather than trust short summaries. Preserve the distinctions between completion, schema/format, task correctness, semantic quality and role utility.

---

## 9. Context/memory limitations and continuity protocol

This handover was assembled from the currently available model context, saved LocalAI project memory, prior conversation summaries, current-turn files and repository artifacts. Some older conversation history is summarized rather than fully visible as a verbatim transcript. Do not claim complete access to every earlier message unless the new chat can actually retrieve it.

The model cannot reliably report a precise remaining context percentage from this handover. Treat this conversation as potentially near its practical limit and rely on this file, the ranked assessment and source artifacts rather than expecting every earlier chat turn to remain available.

On arrival in a new Orchestrator continuity chat:
1. Read this handover and ranked assessment first.
2. Verify the current GitHub branch and latest commit rather than assuming the recorded head is unchanged.
3. Read the executor's newest context capture/handover and reconcile it against the branch, installed package version and latest logs.
4. Keep this chat's design/assessment responsibility separate from the Executioner's implementation role.
5. Do not ask the user to repeat saved project facts or previously supplied constraints.

**Most important invariant:** quality, provenance and completeness dominate speed. Test narrow model roles; preserve the full user request; use deterministic acceptance where possible; never treat a successful process or completed generation as proof of a correct answer.
