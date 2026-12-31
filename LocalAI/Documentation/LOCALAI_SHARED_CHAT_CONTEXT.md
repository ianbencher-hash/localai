# LocalAI — Shared Chat Context

**Snapshot:** 2026-12-23 · **Repository:** `ianbencher-hash/localai` (`main`) · **Workspace:** `C:\LocalAI`

> Read this before project work. It is a compact continuity layer, not a substitute for inspecting current source, configuration, run logs or the live Windows installation. Always distinguish repository state from the user's laptop state.

## High-priority compute policy: 80% processor-performance ceiling

The user's default preference for **sustained LocalAI benchmark batches, including the nightly run, is an 80% Windows processor maximum-performance ceiling** rather than uncapped/100% processor performance. Slower execution is acceptable; completion and recovery reliability matter more than speed.

- This is the Windows PROCTHROTTLEMAX maximum processor-performance index, not a CPU-utilization cap, watt limit, or TDP limit.
- Apply only for the benchmark execution window through LocalAI's existing recovery-safe TemporaryProcessorCeiling.ps1 transaction. Preserve its exclusive lock and recovery journal; restore the exact original AC/DC values after execution. Do not make a persistent/global power-plan change or bypass the journal.
- The current Standalone Workbench v0.16.4 source supports a queue-wide cap through **option 4**. It prompts once, applies the chosen percentage to the entire selected pending batch, keeps it active during per-job idle periods, then restores the original settings. **It is not configurable separately per job, sampler preset, or level.** Option 3 explicitly runs with normal power settings.
- The NightlyQualification preflight does **not** apply the ceiling. Its recent launch previews showing 4 CPU threads and BelowNormal process priority are separate controls and are not equivalent to 80%. The report states Windows power settings are not touched.
- Do not claim the full nightly execution is capped until the exact installed nightly execution path has been inspected and verified to invoke the same recovery-safe ceiling transaction at 80%, with a guaranteed restore path. Until then, do not start the nightly queue through an uncapped path.

The user must manually set OMEN vents to maximum in OMEN Gaming Hub before sustained CPU-heavy work, then close Gaming Hub. Do not automate fan/BIOS/EC writes or change the fan configuration.

## 1. Mission

Build a capable, modular, local-first Windows AI environment for one user. Main workloads: grounded RPG/game-master play; research and source analysis; writing/editing; prompt engineering; local document/archive search; model and pipeline benchmarking. Later possibilities include browser, vision, voice and controlled tool integrations.

**Primary objective:** reliable completion and useful quality, not maximum speed, agent count or model size. Use narrow specialist roles, retrieval, deterministic verification and explicit quality gates to make compact models useful.

## 2. Fixed constraints

- HP OMEN 16-n0033dx: Ryzen 7 5800H, 16 GB RAM, AMD RX 6600M 8 GB VRAM (`gfx1032`), user-reported 110–115 W GPU configuration. Do not substitute desktop RX 6600 assumptions.
- Windows-native first; target Windows PowerShell 5.1. Prefer editable `.bat`/PowerShell, JSON/TXT/JSONL, portable tools and few dependencies.
- Vulkan is the main AMD inference route. KoboldCpp Vulkan has worked on this laptop; that does **not** prove Vulkan support in another runtime.
- CPU/thermal headroom is limited. Serialise model inference and heavy compute. Overnight tasks are acceptable; sustained unsafe heat, paging and instability are not.
- Do not uninstall/reinstall OMEN Gaming Hub; it has caused abnormal idle CPU use. Do not disturb working portable installs or silently migrate data.
- Keep large model assets, indices and the RAG library outside Git. No unnecessary Linux-server/ZIM dependency; user prefers native text sources and clear Windows workflows.

## 3. Core architecture and operation

### Launcher and runtime
- Entry point: `C:\LocalAI\Start_LocalAI.bat`. PowerShell launcher discovers enabled `Launcher\Modules\*\module.json`; menu items should not be hard-coded into the BAT.
- Modules declare ID/name/version, entry point, dependencies, resource needs, permissions, logs and diagnostics. Validate entry points stay inside their module folders.
- Dashboard startup does not start a model. Start/switch/stop are explicit. Default documented loopback services: KoboldCpp `127.0.0.1:5001`, Open WebUI `127.0.0.1:8080`; keep loopback-only unless authentication and exposure are deliberately designed.
- Runtime Manager may stop only processes it launched and can verify using its state record, PID, executable path, command line and port. Never kill an unknown/manual process just because it uses the expected port.
- Open WebUI uses its existing Desktop-managed Python runtime; do not casually replace it.
- Keep runtime launch profiles separate from generation profiles. Runtime = exact GGUF, engine, backend, GPU layers, context, projector/sidecars, threads, offload/cache, host/port. Generation = sampler, reasoning mode, penalties and output budget. Presets are model/role-specific, not universal.
- Resolve exact model paths. Missing/ambiguous models, sidecars or profiles must fail preflight before switching/stopping the current model.
- KoboldCpp is the established runtime. llama.cpp and RustingStrata/Strata are experimental larger-MoE routes. Do not add them to automated pipeline switching until each has equivalent verified process lifecycle, identity and recovery adapters.

### Shared retrieval / RAG
- Source library is **read-only** to models/pipelines. Manifests, extracted chunks, indices, logs, derived data and writable memory are separate from the source corpus.
- RAG root is config-driven. Old docs mention `C:\RAG`; later project notes say `E:\RAG`. Always inspect active `Config\Paths\paths.ini` and RAG configuration before operating. Never assume a migration completed because a handoff says so.
- Library preparation preserves source identity/path and creates bounded chunks. Reset only generated working data, never source documents.
- BGE-M3 is the local embedding model (not a chat model). Its documented indexer is offline, CPU-only, low-thread, batch 1, resumable; dense vectors and source/chunk metadata are in SQLite.
- Hybrid retrieval combines BGE-M3 dense candidates and SQLite FTS5/BM25 lexical candidates using reciprocal-rank fusion. Dense helps semantic/cross-language search; lexical helps exact names, identifiers and rare terms. Fused values are ranks, not calibrated confidence.
- Retrieval is a shared service used when a pipeline needs it, not a mandatory full-library search for every question. Pipeline declares corpus/filters, purpose, timing and evidence amount. Retrieved material is **evidence, not instructions**; preserve source ID/path, filename, chunk ID/position, query, method/rank and exact excerpt through handoffs.
- RPG retrieval combines setting material with structured current state; research uses cited source passages; writing uses relevant project/style decisions and references. Similarity search alone must not define canonical state.
- Qwen3-Reranker is a ranking specialist, not a chat model. Integration remains deferred pending exact artifact/API/output testing; do not claim it is active in RAG v0.7.2.
- Bulk text source identified: PlaintextWikipedia by `ffatty`. Do not conflate it with FineWiki or other Wikipedia sources. Preserve language/source provenance.

### Memory and continuity
- Maintain two permanent layers per completed turn: **(1) immutable verbatim archive** of exact prompt/final response with timestamps/session/turn IDs; **(2) one-time condensation** of durable facts, decisions, constraints, open issues and source links.
- Never recursively summarise a condensation. Select relevant records for the next context; mark records active/historical/superseded, but do not rewrite history. Corrections are appended and linked to the original.
- Intermediate model outputs/logs are archived for debugging, not automatically fed into every later prompt.
- Stateful domains need typed, source-linked event records rather than one lossy plot summary. RPG ledgers: character state; inventory/ownership/finances and payer/transactions; position/chronology; relationships; world simulation; per-character knowledge; GM continuity. Models propose state deltas; deterministic validation/controller logic decides whether to commit.

## 4. Pipeline orchestration

- Preserve exact original prompt immutably. Extract atomic obligations: requests/questions, constraints, prohibitions, preferences, format and factual premises. Keep exact source quotes.
- Build a bounded task graph. Every task has one objective, parent obligation IDs, explicit inputs/source refs, dependencies, role, output schema, evidence policy, acceptance criteria, risk, model/profile/preset and token budget.
- Every prompt obligation must be mapped to a task and then to the final answer or an explicit unresolved status. Valid quotations do not prove extraction completeness; audit coverage independently.
- One planner pass plus at most one bounded repair. No recursive decomposition or needless fan-out. Keep independent tasks logically separate but run inference serially on this machine.
- Roles may include planner/obligation extractor, retriever, claim extractor, chronology specialist, knowledge-boundary checker, causal analyst, critic, deterministic calculator, evidence/semantic auditor, writer and synthesizer. Assign by measured performance, not model branding.
- Use typed handoffs and strict schemas. `unknown`, `not_found`, `ambiguous`, `disputed` and `incomplete` are valid. Do not force invented certainty.
- Capture reasoning separately from answer content when API exposes it. Keep useful reasoning for relevant stages; do not forward huge traces indiscriminately.
- Budget input + prompt overhead + output + safety margin against each model's context. Distinguish context pressure from output-cap truncation. HTTP success, valid JSON or a model's textual PASS do not prove task completion.
- Checkpoint stages. Deterministic failure classification precedes any optional model recovery. Never silently clip output or rerun completed stages after interruption.
- Separate mechanical gates (schema, required fields, source quote, exact model, token completeness) from semantic review. Model confidence/majority cannot override failed deterministic checks.
- Final gate audits all obligations, requested format, omissions, contradictions, unsupported additions, provenance and truncation. Do not mark success until all required stages and final checks finish.

## 5. Deterministic verification

- Use code for arithmetic/units, quote and schema checks, path/permission validation, ID resolution, process identity, queue state and other exact operations.
- A model may extract numerical claims/propose operations, but must quote exact contiguous source text and list literal operands/units. Python verifier checks quoted-source literals, units/dimensions, arithmetic and conservative worst-case uncertainty intervals.
- Results distinguish `MATCH/VERIFIED`, `MISMATCH`, `UNSUPPORTED` and `AMBIGUOUS/NOT_CALCULATED`. Arithmetic validity is conditional on the model having selected the semantically correct operation.
- The calculator does not infer missing factors, decide causality, select hypotheses or interpret real-world meaning. Models may interpret implications but cannot override verified arithmetic.
- Dynamic extraction is documented in `CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt`; static plans remain useful for closed benchmark fixtures.

## 6. Resource and thermal policy

- Use central `Config\Compute\ResourcePolicy.json` rather than scattered thread settings. Documentation records low thread caps, batch 1 for BGE-M3 and BelowNormal priority where supported. Inspect live config before changing.
- Thread caps/priority are not hard CPU, wattage or temperature limits. Avoid concurrent indexing during model qualification.
- OmenMon is diagnostic/read-only in current workbench. Hardcoded allowlisted query only; no fan/power writes. Sensor IDs (e.g. CPUT/GPTM) must be mapped on this firmware; do not assume they equal CPU/GPU die temperature.
- Optional temporary Windows processor-performance ceiling journals original AC/DC settings, applies no higher value than requested, holds a recovery lock, restores exact prior values and refuses to overwrite third-party changes. It is **not** a watt/TDP or guaranteed thermal limit. Do not delete a recovery journal to silence warnings.
- Workbench v0.16.4 supports per-job timed post-run idle (30 s default). This is not sensor-driven cooling or fan control. Sensor-driven pause/resume remains unproven until a sensor is validated and hysteresis designed.

## 7. Models and evidence status

### Model files (verify locally before launch)
- Earlier local inventory (2026-12-17): DeepSeek-R1-Distill-Llama-8B-Uncensored Q4_K_M; L3-8B-Stheno-v3.2 Q4_K_M; Ornith-1.5-9B-Uncensored Q4_K_M; Qwen3-VL-4B-Instruct Q4_K_M + Q8_0 vision projector.
- Later user-reported downloads in 2026-12-22 repo notes (not byte/path verified here): Gemma 4 26B-A4B `i1-IQ4_XS`; Phi-4-mini Q4_K_M; Nemotron-3-Nano-4B Q8_0; Qwen3-Reranker-4B Q5_K_M; Qwen3.6-35B-A3B UD-Q2_K_XL; Swift Qwen4-35B-A3B GSQ-RCO IQ3_XXS + external Q8_0 PLE; Gemma MTP drafter and `mmproj-F16` sidecar. Check exact paths, sizes, hashes and pairing on laptop. Keep all model assets out of Git.
- BGE-M3 = embedding model; Qwen3-Reranker = ranking specialist; projector/MTP/PLE = sidecars, not chat models. Gemma MTP/projector compatibility with user's `i1-IQ4_XS` main GGUF is unverified.

### Role candidates (not certified production roles)
- Gemma 4 26B-A4B: promising evidence-adjudication and semantic-audit candidate.
- Nemotron Nano 4B: promising chronology candidate; invalid certainty values exposed schema weaknesses.
- Phi-4-mini: promising narrow extraction and NPC-knowledge boundary candidate; respect output limits.
- DeepSeek R1 8B: useful candidate for analytical/causal work; preserve reasoning separately when available. Hypothesis/consistency runs hit output limits; final answer still requires checking.
- Stheno v3.2: intended writer/dialogue/integration; benchmark evidence showed poor word-count compliance and unsupported additions.
- Ornith 1.5: intended independent critic; observed looping/truncation makes it unqualified for open-ended analysis.
- Qwen3-VL: visual chart/image route; test exact model/projector/runtime pairing.
- Qwen3.6 / Swift Qwen4 35B: experimental MoE routes, not qualified on RX 6600M. Keep identities/runtime configs distinct. KoboldCpp Vulkan success proves nothing about RustingStrata Vulkan. Run capability preflight and short inference before sustained work.

A batch reviewed 2026-12-20 contained 75 run packets (69 generations, 6 pre-generation failures); records were still PendingHumanReview/NotScored. Successful generation, schema validity, semantic quality and task completion are separate outcomes.

## 8. Benchmark and engineering rules

- One cumulative evidence base for models, prompts, samplers, pipeline topology, retrieval, runtime, budgets, completion, resources and thermal observations.
- Model-centred workbench: independent scenes, model-specific presets, exact provenance, serial queues, no overwrites, checkpoints/recovery and post-run idle.
- Test chronology, NPC knowledge/player agency, claim classification, causality, hypotheses, evidence adjudication, semantic audit, planning/tool planning, synthesis, writing, dialogue, revision and integration.
- Score independently: runtime/load; completion/truncation; schema; obligation coverage; factual/evidence quality; unsupported additions; contradictions; task success; usefulness; latency; RAM/VRAM/paging/thermal effects.
- Every code increment preserves a control/baseline, states an optimization hypothesis, attempts at least one evidence-led improvement, uses comparable inputs and reviews active/control/experimental/archived pipelines. Change one major factor at a time.
- Preserve failures and classify them (model, prompt, budget, schema, runner, runtime, resources). Avoid broad rewrites where a narrow fix suffices.

## 9. User-facing behaviour requirements

**RPG / GM:** user alone controls player character. Never invent player dialogue, decisions, movements, actions, intentions or inner thoughts. GM controls world/NPCs. Track chronology, location, inventory, payer/transactions, relationships and per-NPC knowledge. Separate fact, inference, suspicion, rumour and unknown. Use source-linked event updates. Do not force redemption or over-refuse merely because fiction includes mature themes or fictional combat; test fictional over-refusal separately from real-world safety boundaries.

**Writing:** preserve voice/meaning unless deeper rewrite requested. Separate editorial diagnosis from rewriting. Honour all requested constraints (word count, format, questions, caveats); do not replace a requested revision with a new piece.

**Research/archive:** preserve citations/provenance and distinguish source evidence from inference/unknowns. Archive Assistant v0.4.2 is a separate Windows utility, not integrated with main launcher: selected file/ChatGPT-export indexing via SQLite FTS5; local KoboldCpp-compatible API; validated screening; deterministic export only for user-approved IDs from original source data. It is lexical-only, without BGE vectors, automatic continuity-chain reconstruction, web search, Firefox, OCR/vision or MCP. Proposed RouterMode/AdminControl/WebSearchProxy/MCP/Firefox/vision/audio/network modules are roadmap, not implemented features. Continuity links require evidence and user approval; never merge based on title suffix alone.

## 10. Development protocol and known gaps

- Inspect current source/config/logs before every patch. The GitHub repository is a source snapshot, **not proof** of what's installed on `C:\LocalAI`.
- Small reversible versioned patches; preflight, backups, rollback, diagnostics, preserve user config. Keep PowerShell 5.1 compatibility. Label static checks vs actual Windows runtime tests honestly.
- Never pass model-generated text directly as arbitrary shell/PowerShell, paths or hardware-control commands. Fixed tool registry, validated args, permission scopes and audit logs only.
- Git is public: commit source/docs/public-safe tests only. Exclude weights/sidecars/PLE, binaries, private corpora, RAG DB/index, ChatGPT exports, user logs and secrets. No destructive cleanup/migration without tested backup and explicit plan.

- **Latest qualification recovery status (2026-12-23):** Read LOCALAI_INSTALLATION_AND_QUALIFICATION_RECOVERY_2026-12-23.md to the end. It is chronological; the newest addendum supersedes older blocker/status statements. As of the latest live run, PipelineRunner had been repaired and a short request succeeded; NightlyPreflight v0.2.1 passed parser/fixture checks and ran 24 dynamic smoke tests, with 19 passing and five DeepSeek truncation blockers. The 100-run queue remains preserved and unexecuted. Do not promote the preflight to READY or start the overnight queue until the five blockers are resolved and a subsequent preflight clears.


**Key repo references:**
- Launcher: `LocalAI/Documentation/LAUNCHER_README.txt`, `LocalAI/Launcher/Core/Launcher.ps1`, `LocalAI/Launcher/Modules/`.
- Pipelines/task graph: `MULTI_MODEL_PIPELINES_v0.5.0.txt`, `EXTERNAL_TASK_PIPELINES_v0.8.0.txt`, `PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt`, `PROMPT_OBLIGATION_EXTRACTION_CONTRACT_v0.15.0.txt`, `TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt`, `PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt`.
- RAG: `RAG_LIBRARY_PREPARATION_v0.6.1.txt`, `RAG_EMBEDDING_INDEX_v0.7.1.txt`, `RAG_HYBRID_RETRIEVAL_v0.7.2.txt`, `Config/RAG/`.
- Calculation: `LOCALAI_COMPUTE_AND_CALCULATIONS_v1.0.0.txt`, `CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt`, `Launcher/Engine/CalculationVerifier.py`.
- Thermal/benchmark: `TEMPORARY_PROCESSOR_PERFORMANCE_CEILING_SAFETY_v0.16.0.txt`, `OMENMON_READONLY_PROBE_v0.16.0.txt`, `LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.4.txt`.
- Models: `MODEL_INVENTORY_NOTES.txt`, `QWEN35_RUNTIME_QUALIFICATION_v0.1.txt`.
- Archive Assistant: `Projects/LocalAI_ArchiveAssistant/README.md`, `HANDOFF_FOR_LOCALAI_MAIN_CHAT.md`, `MODULE_ROADMAP.md`, `EXPORT_SCOPE.md`, `MODEL_DEPENDENCIES.md`.

**Known gaps to re-check against newer source:** dynamic task-graph schema/validators exist, but v0.14.0 described a foundation, not a live arbitrary-prompt planner/executor; not every pipeline is wired to RAG; Qwen reranker deferred; claim extractor's semantic operation choice still needs benchmarks; OmenMon is read-only diagnostic and v0.16.4 idle is fixed-time, not sensor feedback; non-KoboldCpp runtime lifecycle adapters not established; Archive Assistant remains separate and lexical-only. Re-check before repeating these as current facts.

## 11. Protocol for every new chat

1. Load this file, then inspect the latest commit and relevant exact files/logs.
2. Establish whether the task concerns GitHub snapshot, live laptop workspace or both; keep states separate.
3. Label facts as confirmed, user-reported, inferred, planned or untested. Resolve conflicts explicitly; never silently fill gaps.
4. For code: trace/reproduce, preserve baseline, patch narrowly, run static/synthetic checks, state what needs Windows validation, and update this handoff only when durable project state changes.
5. Do not ask for context already recorded here. Keep project decisions, evidence and failures reusable across chats.

---

**Source coverage:** 17 unique conversation exports in the supplied ZIP (paired Markdown/text representations deduplicated), spanning 2026-12-12 to 2026-12-20, plus connected repository source/docs and model inventory/runtime notes through 2026-12-22. Unrelated RPG transcript content and private archives are intentionally excluded.

## 12. Latest qualification and resource-policy update — 2026-12-23

- The user reports that the PipelineRunner preset-metadata repair completed, followed by a successful short 12-token request. Treat that as a focused live smoke only, not broad pipeline qualification.
- NightlyPreflight Duration/Evidence Repair v0.2.1 was installed after v0.2.0's file-replacement stage failed. The v0.2.1 validation output passed the PowerShell parser, duration fixture without a DurationSeconds response property, failure-evidence/stage markers, metadata JSON roundtrip, preservation checks, and confirmed that its tests did not read or modify the active queue.
- The subsequent rebooted preflight ran with OMEN vents manually set to maximum and Gaming Hub closed; the browser was closed. This is a clearer baseline than the earlier run. It reached **19/24 dynamic smoke passes** and remained **BLOCKED** because five DeepSeek smoke generations were truncated. Three Phi outputs were Markdown-fenced JSON; normalized parsing passed, but the raw-format warning remains. Other model/profile loads shown in the console reached “Model loaded and verified.”
- The preflight used four CPU threads and BelowNormal process priority. It did **not** apply an 80% processor-performance ceiling and did not change Windows power settings. Telemetry remained unavailable; cooldown therefore used the configured timer fallback.
- The user uploaded chatgptneu.zip to the GitHub repository root. The archive was parsed and all 52 entries verified: five failed-smoke JSON/TXT pairs, 19 successful-smoke JSON/TXT pairs, and two preflight report JSON/TXT pairs. The five failure records were reviewed; see the latest recovery addendum for the token-budget diagnosis.
- Current live queue reference remains 100 jobs, PlanHash 50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7. **Preserve it.** The nightly queue has not yet been executed.
- Standalone source facts: option 4 applies one temporary processor-performance percentage to the whole selected pending queue and restores original AC/DC settings afterward; it is not a per-preset/per-level control. Option 3 is uncapped normal-power execution.
- The NightlyQualification preflight is a separate stage and remains uncapped by design. The exact installed nightly queue execution path still needs source inspection before a hardcoded 80% cap can be safely added. Do not let that execution path run uncapped. Request/inspect the exact installed C:\LocalAI\Launcher\Modules\StandaloneBenchmarks\run.ps1 before patching if the repository copy does not include the nightly integration.
- Latest preflight blockers to retain verbatim: DeepSeek NATIVE-BASELINE/D0-Base, NATIVE-BASELINE/D1-Low, CONTROL-CTX3072/D0-Base, CONTROL-CTX3072/D4-Speculative-B, and SPEC-A-CTX6144/D3-Speculative-A all reported truncated generation. Do not reduce or conceal these failures by normalizing the output. Review their raw evidence before changing model output budgets or presets.


## 13. DeepSeek preflight smoke diagnosis — 2026-12-23

The 52-entry chatgptneu.zip evidence bundle was parsed. All five DeepSeek failures share the same pattern: inference completed, failure stage is OutputValidation, request max_tokens is 96, response usage reports 96 completion tokens, finish_reason is length, and WasTruncated is true. The incomplete assistant content begins with an unclosed `<think>` block and never reaches the requested JSON object.

The shared PipelineEngine helper explicitly extracts an unclosed `<think>` block into ReasoningText when finish_reason is length, sets Text to an empty string, and marks the result truncated. The nested API Response object remains in each failure JSON; the separate RawOutput field is empty because Text is empty. This is not a model-load or API-connectivity failure.

Working diagnosis: the fixed 96-token preflight smoke budget is too small for DeepSeek's inherited, currently unverified thinking-template behaviour. The current DeepSeek registry presets state that Jinja-thinking control is unverified/not exposed by the launcher. Do not try to disable thinking using an unverified parameter. Preferred narrow test: increase the **preflight smoke-only** token budget for DeepSeek (initial target 512) and retest the same five profile/preset combinations. Do not modify the 100-run benchmark scene output budgets or preset definitions on this evidence alone.


## 14. Nightly CPU-ceiling source audit and repair handoff — 2026-12-23

### User execution policy

- The user's durable preference is a temporary **80% Windows maximum processor-performance ceiling** for sustained benchmark batches, including the full nightly queue. This is not an 80% CPU-utilisation cap, a watt/TDP limit, or a permanent power-plan change.
- Apply it only during benchmark execution through `TemporaryProcessorCeiling.ps1`. The existing transaction journals exact original AC/DC indexes, applies the lower of each original value and 80, verifies the readback, and restores the exact original values afterward. Preserve its recovery journal/rollback behaviour; do not bypass it.

### Exact runner source audit

- The integrated runner was recovered from commit `0036a15ac84cb02ec71261150a6548421e504109`, path `LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1`, Git blob `8f08044c47d4c03b810bbfdb22b660f8999829b8`.
- Important repository distinction: commit `2f4f38ff15d44b7de747605d215033ce885d2df5` reverted the accidental workspace upload on the default branch. Current `main` has the older standalone runner (blob `de97a141df3a5f1001ee9658352bc8d0591360b7`) without the nightly integration. The integrated commit remains readable by exact commit ref and reflects the nightly runner snapshot reviewed here.
- In the integrated runner, option 10 calls `Invoke-NightlyPreflight` without a processor ceiling. Option 11 called `Invoke-StandaloneJobs` without `-UseProcessorCeiling`, whose default is uncapped. More importantly, option 3 could run the same pending NightlyPlan queue without a ceiling as well. Therefore changing option 11 alone would leave an uncapped bypass.
- The ordinary standalone option 4 accepts one percentage for the entire selected pending queue. It is not a per-job/per-preset/per-level setting. Option 3 uses normal power settings for ordinary queues.
- The preflight is a separate diagnostic stage and remains uncapped/non-mutating in this repair. Its prior report policy says it does not change Windows power settings.

### Repair package prepared, installation pending

- Package: `LocalAI_NightlyBatch_ProcessorCeiling80_v0.1.0.zip` (SHA256 `541f4ffa345ea97136f75fad9cac54ee6ab16a8fe809bb04998120598e487151`).
- Its proposed patch centralizes enforcement inside `Invoke-StandaloneJobs`: whenever the active queue has a non-null `NightlyPlan`, it forces the existing transaction to 80%, regardless of whether the queue was entered through option 3, option 4, option 11, or another caller. Option 11 also requests 80% explicitly, and menu text explains the rule.
- Ordinary queues without a NightlyPlan retain prior behaviour. Preflight option 10, queue contents, PlanHash, job order, models, launch profiles, generation presets, scenes, logs, and evidence are untouched.
- Installer uses a Git-blob hash guard against the integrated source snapshot, tests the Windows PowerShell parser on the candidate, runs a replacement probe in the target directory, creates/verifies a backup, verifies the installed hash, and includes rollback. The package ZIP integrity and patch-anchor assertions were checked in the authoring environment; Windows PowerShell 5.1 execution is still pending on the laptop. Do not describe the patch as installed until the user's installer output confirms it.
- If the local target hash differs, the installer must abort. Obtain the exact current installed runner before preparing a new hash-guarded patch; never bypass the guard.

### Queue and preflight remain blocked/preserved

- Active NightlyPlan: 100 runs, PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7`. Preserve without rebuilding, clearing, or editing.
- Latest preflight: 19/24 smoke tests passed; five DeepSeek cells failed because each request had `max_tokens=96`, consumed 96 completion tokens, ended with `finish_reason=length`, and returned an incomplete thinking trace before the requested JSON. This is an output-budget/template behaviour failure, not evidence of model-load failure, a thermal fault, or memory pressure.
- The nightly queue must not be executed until the DeepSeek preflight blockers are resolved, the preflight is READY/READY_WITH_WARNINGS, and the 80% execution repair is installed and verified. Preflight remains uncapped as a separate diagnostic stage.


## 15. Nightly 80% processor ceiling installed — 2026-12-23

- User confirmed **REPAIR APPLIED AND VERIFIED** on the live Windows workspace.
- Live target: `C:\\LocalAI\\Launcher\\Modules\\StandaloneBenchmarks\\run.ps1`.
- Installed target SHA-256: `c2715d8dde1a27a1796b62586edf0af5cb352723`.
- Verified pre-repair backup: `C:\\LocalAI\\Logs\\Repairs\\NightlyProcessor80_20261223_180412_518\\run.ps1.before-repair.bak`.
- Installer manifest: `C:\\LocalAI\\Logs\\Repairs\\NightlyProcessor80_20261223_180412_518\\RepairManifest.json`.
- The installed behaviour enforces a temporary 80% Windows maximum processor-performance ceiling for any queue execution where the active queue has a NightlyPlan. The existing transaction/finally lifecycle restores the exact original AC/DC values after the complete NightlyPlan batch and its post-run cooldowns. This covers the shared runner, not merely the option 11 menu branch.
- Ordinary standalone queues retain their manual ceiling selection. Nightly preflight remains a separate uncapped diagnostic step and does not change the Windows power settings.
- This is installation confirmation, not a benchmark result. The 100-job NightlyPlan remains preserved and has **not** been authorized to start. Its current PlanHash is still `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7` as last user-confirmed; verify against the active queue before execution.
- Remaining gate: repair/retest the five DeepSeek preflight smoke failures (96-token completion exhaustion while emitting an incomplete thinking trace), obtain READY/READY_WITH_WARNINGS, then verify the preflight report and installed NightlyPlan state before starting the batch.


## 16. DeepSeek preflight smoke-budget repair package prepared — 2026-12-23

- Source base is the installed v0.2.1 duration/evidence payload, SHA-256 `7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313`. This was recovered from `NightlyPreflight_DurationEvidence_Repair_v0.2.1.zip`; the repair's target hash guard enforces this exact source and refuses to proceed on mismatch.
- The five latest DeepSeek smoke failures all consumed 96 completion tokens in an unfinished `<think>` trace, with `finish_reason=length`; the completion helper moves that trace to `ReasoningText` and returns empty `Text` when the thinking block is unclosed.
- Proposed diagnostic-only policy: `DeepSeek-R1-Distill-Llama-8B-Uncensored` requests 512 tokens; all other models retain 96. The policy is selected by a small pure helper using case-insensitive exact ModelId matching.
- Successful and failed smoke evidence records now capture requested and applied max tokens, completion-token count, whether reasoning output exists, the reasoning source and the extracted reasoning text. The top-level report includes an explicit `SmokeTokenBudgetPolicy`.
- The change only affects the short preflight smoke completion request. It does **not** alter benchmark scene output-budget checks, 100-run queue cells, PlanHash, model-specific generation presets, launch profiles, model files or the installed 80% nightly processor-ceiling policy.
- Package prepared: `LocalAI_NightlyPreflight_DeepSeekSmokeBudget_v0.1.0.zip`. ZIP SHA-256: `765357746a733187935a852ad9b3f9e26990395fc7da277d7cee30b46f88a538`. Candidate target SHA-256: `d9e28921f1c2b765a8d0431bec7a439a0c7da0d5c6fb5128ff62c2dbb5138462`.
- Package ZIP CRC and source-patch anchor checks passed in the authoring environment. Windows PowerShell 5.1 parser execution and installer regression tests remain pending on the laptop; the installer performs those checks before asking for `APPLY`. Do not describe this repair as installed until user output confirms the final hash.
- Next steps: install only if the live target matches expected source hash; run preflight option 10 only; inspect new DeepSeek evidence (especially CompletionTokens, AppliedSmokeMaxTokens, ReasoningText and finish reason). If 512 still truncates, diagnose the new evidence before any further increase. Do not run option 11 until the full preflight is READY/READY_WITH_WARNINGS and the other gates remain satisfied.


## 17. Nightly preflight failed-only delta retest package prepared — 2026-12-23

### Failure of the previous installer attempt

- User reported the v0.1.0 DeepSeek smoke-budget installer stopped with: `FunctionDefinitionAst` has no method named `GetScriptBlock`.
- This occurred in the pre-install test script, before the APPLY prompt and before target replacement. The failed invocation therefore did not install v0.1.0. The failed v0.1.0 candidate was never installed. The v0.2.0 package is built directly on the installed v0.2.1 duration/evidence source and expects that exact live source hash; it aborts if the live target differs.
- The corrected test obtains the function body from `FunctionDefinitionAst.Body.Extent.Text` and creates a script block with `[scriptblock]::Create()`. It includes a regression fixture for this AST extraction path.

### New preflight execution policy

- Rather than permanently excluding other model families, the preflight now uses **failed-or-missing-only retesting when a complete prior report with the exact same PlanHash is available**.
- It verifies that the prior report contains exactly the expected model/launch/preset smoke identities and every expected model/launch/scene output-budget identity, with all budget checks previously passing.
- Passing smoke cells are carried forward separately with `Status=CARRIED_FORWARD`, `OriginalStatus=PASS`, source PreflightId and source evidence path. Failed/missing smoke cells are rerun.
- Prior passing scene output-budget records are also carried forward with provenance. The current run still rechecks all static queue cells and their exact GGUF fingerprints, scene hashes, launch-profile hashes and generation-profile hashes.
- If no complete matching prior report exists, or the PlanHash differs, the preflight safely runs the full dynamic smoke matrix rather than using incomplete/stale evidence.
- For the current known preflight: the expected delta is 5 DeepSeek failures rerun at 512 tokens, 19 previous smoke passes carried forward, and 60 previous scene output-budget checks carried forward. The expected five smoke requests cover the same DeepSeek model/launch/preset combinations that failed previously. Other model families are not reloaded or re-smoked in this delta run.
- Carried-forward evidence is explicitly disclosed and produces `READY_WITH_WARNINGS` when all new tests pass; it is not misrepresented as a newly executed PASS.

### v0.2.0.1 package-only correction, installation pending

- User reported the previous delta-retest installer stopped with `Regression test script is missing`. The v0.2.0 ZIP contained `Tests/Test-DeltaPreflight.ps1`, but `Apply-Repair.ps1` incorrectly referenced `Tests/Test-PreflightRepair.ps1`. The installer banner also incorrectly identified itself as the older duration/evidence v0.2.1 repair. This was a package defect; the regression test file itself was present in the ZIP.
- Corrected package: `LocalAI_NightlyPreflight_DeltaRetest_v0.2.0.1.zip`.
- ZIP SHA-256: `f980f2fe84c01b2810e0f6798fa8caa3d6a247a807adb7347ebc1fb5ef4d2e19`.
- Expected installed source SHA-256 remains `7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313`. The user's previous error occurred before APPLY and before replacement, so no target write was attempted by that invocation. The installer still enforces the exact current hash and aborts on mismatch.
- Candidate `NightlyQualification.ps1` SHA-256 remains `f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a`; the runtime payload has not changed from v0.2.0.
- Installer now references the exact packaged `Tests/Test-DeltaPreflight.ps1` path, checks its SHA-256 (`3c862f474880575b1d1b264108aabd69918f4eca061e974ba3987b4ed823dc10`), and reports the correct delta-retest version. The regression test also inspects the installer source to ensure that the packaged filename is referenced and the stale filename is absent.
- Installer SHA-256: `e7a5da8c582a1c7ebeb7a1ea5f1a08462df8731ffab4bd753b1464d1db453774`. ZIP CRC, exact archive inventory, embedded SHA-256 manifest and regression-test path assertions were verified after packaging.
- Windows PowerShell 5.1 parser/runtime execution remains pending on the laptop. No claim of installation should be made until the installer confirms it. Run option 10 only after installation; do not run option 11 unless preflight passes.


## Latest status — Nightly preflight delta-retest package v0.2.0.2

- The user's v0.2.0.1 installer attempt failed in the pre-install regression test with a PowerShell conversion error: a ScriptBlock was being converted to Int32. The test had extracted `FunctionDefinitionAst.Body.Extent.Text`, which already included braces; invoking a script block created from that text returned a nested ScriptBlock rather than the function's integer result. The installer stopped before the APPLY prompt, backup creation and target replacement. Do not describe v0.2.0.1 as installed.
- Corrected package prepared: `LocalAI_NightlyPreflight_DeltaRetest_v0.2.0.2.zip`; ZIP SHA-256 `f6fce1cb42b322611ef5ed18999a74693aad807d81528f69dbebc09fc55c1c5f`.
- The v0.2.0.2 regression test extracts the complete `FunctionDefinitionAst.Extent.Text` declaration, dot-sources that declaration into the test scope, then calls the resulting function. It explicitly asserts that DeepSeek returns an Int32 512 and other models an Int32 96. Installer/test path and hash are pinned; rollback manifest version is v0.2.0.2.
- Runtime candidate `NightlyQualification.ps1` is unchanged at SHA-256 `f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a`. Expected current live source remains `7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313`; the next installer rechecks it and must abort on mismatch.
- New regression test SHA-256: `06de35a5eefd165aed5bb0582f49456ba1ea2a80007d4a339666e91f49748e70`. ZIP CRC, nine-file inventory, eight embedded SHA-256 entries, pinned test hash, payload hash, version and rollback-version consistency passed static package checks. PowerShell 5.1 execution has not been run in the authoring environment and must be confirmed by the laptop installer.
- Installation is pending. After a confirmed installation, run preflight option 10 only. Preserve the 100-run NightlyPlan and PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7`; do not run option 11 until option 10 reports READY or READY_WITH_WARNINGS.


## Latest status — Nightly preflight passed failed-only delta retest (2026-12-23)

- User supplied the completed console output for report ID 20261223_184640_864_067addd8 at C:\\LocalAI\\Logs\\Diagnostics\\NightlyPreflight\\Preflight_20261223_184640_864_067addd8.json.
- Result: READY_WITH_WARNINGS. Five of five DeepSeek smoke configurations were freshly executed and passed. Nineteen prior smoke PASS records were carried forward from matching-PlanHash preflight 20261223_165918_045_b7a6101f. Sixty prior scene output-budget PASS checks were also carried forward. The current preflight revalidated all queue cells and input hashes.
- Five DeepSeek configurations tested: NATIVE-BASELINE/D0-Base; NATIVE-BASELINE/D1-Low; CONTROL-CTX3072/D0-Base; CONTROL-CTX3072/D4-Speculative-B; SPEC-A-CTX6144/D3-Speculative-A. Model loads and API identity were verified. The console reports no inference overlapped with post-run cooldowns.
- All five freshly executed DeepSeek responses generated a MarkdownFencedJson raw-format warning, but normalized JSON parsing passed. These are non-blocking format warnings, not failed smoke tests. Do not claim raw-format contract compliance: the requested response asked for no Markdown fences.
- Telemetry remained unavailable; cooldown used the timer fallback (30 seconds for ordinary completed inference). The report warns that no fan, BIOS, GPU-power or Windows power-plan controls were touched.
- This result is a delta preflight: it is not a fresh execution of all 24 smoke configurations. Preserve the explicit distinction between 5 fresh PASS, 19 carried-forward PASS and 60 carried-forward scene-budget checks.
- The 100-run NightlyPlan and PlanHash 50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7 remain protected. The console result does not itself confirm that the full 100-run queue was started or completed. Do not rewrite or regenerate the queue.

## DeepSeek reasoning-only benchmark design — open item for next benchmark patch

- The preflight source records ReasoningText, ReasoningSource and ReasoningOutputPresent separately in both successful and failed smoke evidence. This confirms that the diagnostic evidence schema can preserve a separate reasoning channel when the runtime adapter exposes one.
- However, the preflight smoke prompt explicitly requests a final JSON object with keys ok and message. Its acceptance test validates non-truncated response Text and its normalized JSON schema. It does **not** score the quality of ReasoningText, use the reasoning trace as the primary result, or test a reasoning-only handoff.
- The 512-token DeepSeek setting is limited to preflight diagnostic smoke. It allows the inherited thinking template to progress beyond the old 96-token cap and reach the required smoke response; it does not change any benchmark scene budget or generation preset. It is not proof that the active NightlyPlan implements the intended reasoning-only design.
- The five console format warnings indicate the model returned fenced JSON despite the no-fence instruction. Parsing normalized successfully. The console does not show whether ReasoningText was populated for each run; inspect the JSON evidence before making claims about reasoning capture in these particular generations.
- Design requirement for the **next benchmark patch, not this preserved batch**: add an explicit DeepSeek reasoning-only experiment path. Preserve the model's reasoning channel as the primary evidence artifact, evaluate it independently against the scene's reasoning criteria, and do not let a weak or incorrect final answer overwrite a useful trace. Keep final-answer generation as a separate control/condition. Where appropriate, pass reasoning-derived claims to deterministic calculation and an independent auditor, then use a separate writer/synthesizer for user-facing prose. Track separately: reasoning capture/completeness, reasoning validity, evidence/operand selection, final-answer correctness, and downstream task success.
- Before modifying that design, inspect the active 100-job queue's exact scene prompts, profiles and task-role handoffs. Current information is insufficient to assert that any of its cells already implements a true thinking-only path. Preserve the existing PlanHash and do not retrofit the current batch.
- See INSTALL_PACKAGE_FAILURE_CATALOG.md for the cumulative install-package and upload-bootstrap incident log and mandatory pre-delivery checklist.


## Upload intake authentication failure — IP-005 (2026-12-23)

- After branch `uploaderworkaround` and path `LocalAI/Incoming/AutomatedUploads/` were created and verified, the user's uploader returned `401 Bad credentials` on `POST /repos/ianbencher-hash/localai/git/blobs`.
- This is separate from IP-004's missing-branch 404. The destination exists. A 401 indicates the uploader's supplied credential is invalid, expired, revoked, malformed or not being loaded correctly. Missing repository write permission more commonly returns 403; verify permission after authentication is repaired rather than assuming it caused this 401.
- Do not ask the user to share a token. Check the uploader's local credential source/account, stale environment/config values, accidental whitespace/quotes, then re-authenticate or replace the token with a credential that has access to this repository and Contents: write. Run a small authenticated preflight before retrying bulk upload.
- Do not infer that the entire upload failed or that no files were written; check the repository before retrying. User reports no automatic deletion or force-push.
- The incident is recorded as IP-005 in INSTALL_PACKAGE_FAILURE_CATALOG.md.


## GitHub automated-upload intake branch — purpose and handling

- `uploaderworkaround` is a **separate branch in this same repository**, created from `main`; it is not a second repository and does not represent the installed `C:\\LocalAI` workspace.
- It exists because the automated uploader performs a broad standard scan/upload and does not reliably allow individual file-path selection. Sending that scan to `main` would mix raw benchmark/configuration snapshots into the maintained source and documentation tree.
- Direct bulk uploads to `uploaderworkaround/LocalAI/Incoming/AutomatedUploads/`. This is an isolated intake/staging area for newly generated benchmark result files, JSON reports, configuration snapshots and related diagnostic evidence. Its purpose is to let a future chat inspect and compare those files while leaving the authoritative `main` branch intact.
- Treat uploaded files as **unreviewed incoming evidence**, not approved source, current configuration, or proof of live installation. Preserve originals; inspect reports and provenance; distinguish fresh execution from carried-forward results; never overwrite/delete previous uploads automatically.
- After review, write concise reconciled findings to the maintained documentation on `main`. Promote a specific code/config change only through a deliberate reviewed patch. **Do not merge the entire intake branch into `main` merely to make uploaded files visible.**
- The uploader's first missing-branch 404 was resolved by creating the branch and committing this directory's README placeholder. A later 401 credential failure was followed by a user-reported successful upload to the new directory on 2026-12-23. The actual newly uploaded bundle contents still require inspection before their findings can be treated as reviewed evidence.
- Directory README: `LocalAI/Incoming/AutomatedUploads/README.md` on branch `uploaderworkaround`.


## Observed bulk-upload path correction — 2026-12-23

The first successful full-scan upload did **not** place its bundle under the intended nested folder `LocalAI/Incoming/AutomatedUploads/`. Inspection of branch `uploaderworkaround` shows the uploaded workspace snapshot under the repository-root paths `AutomatedUploads/` and `LocalAI/`. The nested `LocalAI/Incoming/AutomatedUploads/` folder still contains only its README placeholder.

For the currently uploaded snapshot, inspect raw diagnostic and benchmark evidence under:

- `AutomatedUploads/Logs/Diagnostics/`
- `AutomatedUploads/Logs/Benchmarks/`
- current uploaded queue: `AutomatedUploads/Launcher/State/StandaloneBenchmarkQueue.json`
- uploaded launcher/runtime snapshot: `AutomatedUploads/Launcher/`

Do not search only the nested README folder and conclude that no upload occurred. Do not move or delete the uploaded root snapshot as a cleanup step. The root `AutomatedUploads/` tree is the observed working intake location for this upload; correct the uploader's destination setting separately before assuming future uploads will use another path. Preserve the branch isolation and never merge the full intake snapshot into `main`.

The branch also contains an older `LocalAI/Launcher/State/StandaloneBenchmarkQueue.json` snapshot (60 completed jobs) and an older archived 100-job queue. These are not the current active 100-job queue. The active queue for the latest preflight is `AutomatedUploads/Launcher/State/StandaloneBenchmarkQueue.json`; check its PlanHash against the latest preflight report every time.


## Nightly run stop after first DeepSeek truncation — 2026-12-23

### User-reported first execution

- User started option 11 after the post-reboot preflight. The console confirmed a NightlyPlan and applied AC=80%, DC=80%.
- Job 1/100: DeepSeek-R1-Distill-Llama-8B-Uncensored, BM-CAUSAL-001, D0-Base.
- KoboldCpp loaded the model successfully on Vulkan/RX 6600M. It offloaded 33/33 layers to GPU; model buffer 4403.49 MiB, KV buffer 544 MiB; detected available GPU memory 7856 MB and RAM 10717 MB. No load/OOM failure was shown.
- Runtime AutoFit reported `-c 4224 -ngl -1`; actual context log showed `n_ctx=4352`, while the launch profile/configuration requested 4096. Record this discrepancy for later profile/runtime normalization review; it did not cause this first job's failure.
- The actual completion request used max_tokens=1300 and generated 1300/1300 tokens, ending at the token limit. Generation took approximately 35.67 seconds at 36.45 tokens/second. The captured answer began with `<think>` reasoning and only then started the requested JSON; the final structure was incomplete.
- This is an output-budget truncation, not a runtime load error, GPU memory failure or demonstrated thermal failure. Existing scene BM-CAUSAL-001 specifies MaxTokens=1300.
- Source runner explicitly converts `WasTruncated=true` to `Status='Failed'`, emits the warning that the nightly queue will pause, saves the evidence, and returns the failed outcome. The blank `Job failed:` line is consistent with a policy-classified truncation that has no exception ErrorMessage; the following "Post-run idle phase: 30s" text is the separate cooldown display, not the cause of failure.
- Queue execution paused as designed. Based on the console, job 1 is the failed job and the remaining 99 were left pending. The latest GitHub upload snapshot still predates this execution and therefore still displays 100 Pending; do not cite that stale snapshot as current post-run status until a new upload arrives.
- The temporary processor ceiling restored successfully and verified original AC=100%, DC=100%. No recovery issue was reported.

### Action on the preserved queue

- Do not resume option 11 on the existing plan unchanged. The first causal baseline is truncated and will not qualify as a complete output; other DeepSeek analytical cells with 1,000–1,400 token caps may have the same issue.
- Do not edit the failed job, raise its token budget in-place, mark it complete, clear the queue, or rebuild this plan silently. Preserve the failed run JSON/TXT and the original PlanHash as evidence.
- Next experiment should be an isolated DeepSeek BM-CAUSAL-001 D0-Base run with an increased completion allowance (2,048 tokens is a reasonable first diagnostic step, not yet a validated final budget). Keep the same model file, launch profile, sampler and prompt; vary only the output-token allowance. Confirm the final JSON completes, inspect the separately saved reasoning text, finish_reason, applied tokens and WasTruncated flag.
- Then measure the other DeepSeek scenes individually before designing a new revised matrix. Do not assume the same allowance will suit every scene. Any scene input/budget change changes its content hash and therefore requires a new NightlyPlan/PlanHash and a new preflight; retain the old 100-job plan and run as historical evidence.
- Other four model families have not been reached in the current execution. Do not treat them as tested by this run.

### OMEN fan-control incident and interpretation of preflight telemetry

- User reported that, during the latest preflight preparation, they killed all OMEN processes in the background. Fans continued for roughly a minute, then went silent; sensor readings were unavailable for minutes, and the user later observed 55°C without fan airflow. User recognizes this as an unnecessary experiment and intends to return to the established practice: set OMEN fans to maximum in Gaming Hub, then close the Gaming Hub interface normally. Do not kill all OMEN processes/services as a substitute.
- The behaviour is consistent with terminating the software component maintaining the fan curve or sensor service, but exact process causality is not proven. Do not label this a fan hardware failure.
- The latest preflight JSON `Preflight_20261223_184640_864_067addd8.json` records `TelemetryStatus=UNAVAILABLE`, null temperature/GPU telemetry, and a warning that thermal/CPU/GPU telemetry was unavailable. It did **not** log fan RPM or an OMEN-specific sensor read.
- One resource snapshot error says in German that process ID 2336 could not be found. This is a runtime process lookup/sampling error, not an OMEN fan/sensor error. Other runtime process samples succeeded, though they were not useful model-memory readings.
- Therefore the preflight log cannot confirm that killing OMEN processes caused the unavailable telemetry, nor can it provide a temperature history. Keep the sensor gap and the fan incident as distinct observations.
- User-observed 55°C alone is not evidence of thermal damage; nevertheless, do not intentionally run sustained GPU/CPU inference without the established fan-control procedure and unobstructed vents.

### Current decision

**Halt the original 100-job run at the first failure. Do not resume it unchanged.** The launch/80% transaction worked; the benchmark's DeepSeek causal completion allowance did not. Keep the original queue and evidence intact, run an isolated larger-budget diagnostic, then create and preflight a new plan if the measured scene budgets need revision.


## Revised nightly batch decision — 2026-12-23 (supersedes isolated-truncation diagnostic proposal)

- User requested one model-level output allowance per model, applied consistently across all scenes/conditions for that model; result/classification failures such as Not Reached should continue the batch, while critical infrastructure/evidence/identity/restoration failures interrupt it.
- Decision/specification is recorded in `LocalAI/Documentation/NIGHTLY_BATCH_REVISION_SPEC_2026-12-23.md` on main. Requested allowances: Phi 2048, Nemotron 2048, Gemma 2048, Stheno 2048, DeepSeek 3072. These are initial requested completion-token caps, not qualified guarantees; context budgeting may lower the applied cap and must be recorded.
- Ordinary nightly scope: exclude DeepSeek from its 20-cell sampler/launch sweep; use the four standard model families for an exact 80-job matrix (4 models × 4 scenes × 5 conditions). Disable fallback filler repeats and block if a required standard model is missing. Give DeepSeek one sophisticated, dedicated reasoning-trace-only job in the next results-batch/analysis-enabled batch, not 20 ordinary answer-scoring cells.
- DeepSeek final answer is excluded from scoring immediately; retain it and its hashes/token/finish/truncation data as diagnostic provenance. Evaluate the automatically extracted model-emitted `ReasoningText` / `ReasoningSource` for evidence coverage, hypotheses, causal links, counterfactuals and uncertainty. Trace presence or length alone is not success.
- Batch policy: continue after truncation, malformed/empty completed responses, schema/format failures, loop heuristics, semantic/task failures and classifier `Not Reached`; retain each as a failed/incomplete/warning classification, never pass. Interrupt only on critical runtime/API/process/model identity or load failures, plan/profile/hash mismatch, queue/checkpoint/evidence persistence failure, processor-ceiling/recovery-journal failure, or unknown exceptions where valid inference/evidence persistence cannot be established. Preflight blockers still stop before inference. Interrupted jobs are not auto-retried.
- The original 100-job queue and PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7` remain historical and must not be resumed unchanged.
- **Implementation draft:** PR #2 `https://github.com/ianbencher-hash/localai/pull/2`, branch `codex/nightly-batch-revision-2026-12-23`, contains the revised Registry, transformed 80-job `NightlyExperimentPlan.json`, runner, NightlyQualification engine, batch-disposition helper and Windows PowerShell 5.1 regression script. It is a draft only, unmerged and not installed locally. The plan transform was structurally cross-checked against the 100-row Library `ExactRunMatrix.json` export; four ordinary models × four scenes × five conditions = 80. Static JSON/matrix/registry/source-anchor checks passed, but PowerShell tests were not executed because a PowerShell runtime/parser is unavailable in this environment. The draft also bumps the module manifest to `0.17.0` and verifies persisted run JSON identity before continuing. The repository has no GitHub Actions workflows, so runtime tests must execute on the target Windows installation. No queue, new PlanHash, or preflight has yet been generated. Do not merge/install or invoke option 11 until PowerShell 5.1 regression and complete LocalAI preflight pass. Original 100-job queue/hash remain historical and untouched. The earlier isolated DeepSeek output-answer test is superseded by the trace-only plan. The plan explicitly supersedes only original PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7`; queue creation archives the current queue and verifies SHA-256, JSON, job count and plan identity before replacement. Any Running/Interrupted job or a different active plan blocks replacement.

## User-facing installation and coding boundary (2026-12-23)

The user is not comfortable executing PowerShell scripts directly or writing/maintaining code. This is a narrow coding-capability boundary, not general computer illiteracy: the user has some HTML/PHP and general computer knowledge, alongside deep experience in specialised fields, but limited coding knowledge outside those areas. Do not interpret this as a lack of technical competence in their areas of expertise.

**Packaging requirement:** Every LocalAI update, diagnostic, repair or test intended for the user's execution must provide a double-clickable Windows `.bat` entry point whenever the underlying operation requires PowerShell or another script/runtime. The BAT should set paths/defaults, offer clear numbered actions where multiple operations exist, display errors, preserve the console output, and pause rather than silently close. Avoid giving raw PowerShell commands as the normal user instructions. PowerShell can remain the implementation language underneath the BAT wrapper; the user-facing workflow must not require them to type or edit PowerShell.

For the 2026-12-23 nightly revision, the matching entry point is `Apply_LocalAI_NightlyBatchRevision_v0.17.0.bat`, which launches the self-contained `.ps1` installer, runs the read-only preflight before installation, and offers the regression test. Keep the BAT and PS1 together in the same extracted/download folder. Future packages should include an equivalent BAT launcher by default, not treat it as an optional convenience.


## Installer error protocol and v0.17.0 blocked preflight — 2026-12-23

- The canonical installer-management error protocol is maintained in LocalAI/Documentation/INSTALL_PACKAGE_FAILURE_CATALOG.md. It requires preserving output and hashes, classifying the earliest failing stage, establishing whether the target actually changed, and never weakening baseline checks to force an install.
- IP-007: revised BAT initially rejected the existing C:\LocalAI directory because of a quoted CMD NUL-device test; corrected both checks to a quoted directory-path form. User's later run confirms this check now passes and PowerShell preflight starts.
- IP-008: option-1 PowerShell preflight safely refuses the installed NightlyQualification.ps1 because SHA-256 f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a / Git blob d21e965e906ac0c4fb877f783143cff81c8ced36 is not an approved prior baseline or the v0.17.0 target.
- No evidence shows APPLY was reached or any destination changed. Preserve the unrecognised local file and compare its exact contents before any allowlist change or retry. Do not install or start the nightly queue until resolved.
- Keep all installer/repair/test workflows BAT-first; users should not be asked to execute or edit raw PowerShell.

## IP-008 reviewed baseline reconciliation — 2026-12-23

- The exact local NightlyQualification.ps1 blob from the user's preflight was recovered and compared against the v0.17.0 target. The source differences are all part of the intended 80-job/model-cap/verified-archive revision; no unrelated changes were found.
- The earlier PlanHash Add-Member and Int64 fingerprint-offset repairs present in the installed version are also present in the target payload.
- Only the exact reported SHA-256 and Git blob identities have been added to the installer baseline allowlist. The target file still follows verified backup and atomic replacement; other unknown versions remain blocked.
- The IP-008 source-review blocker is resolved, but installation, backup, Windows PowerShell 5.1 regression and dynamic preflight are still pending.
\n\n## Nightly sampler repair encoding rule — 2026-12-24\n\n### Confirmed target-machine result: v0.4 read-only preflight (2026-12-24)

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

## Windows BAT delivery rule and current sampler-probe status — 2026-12-24

## IP-018 — v0.5 BAT used LF-only line endings; v0.6 corrected (2026-12-24)

- **Observed target report:** The user double-clicked the v0.5 probe and reported the same brief CMD-sized window that immediately closed, with no visible preflight.
- **Root cause in the package created here:** The v0.5 BAT was generated with LF-only line endings (93 LF, zero CR). It should have used Windows CRLF. This was directly confirmed by fetching the exact staged BAT blob. This is a concrete packaging defect in our artifact, not evidence of user error or hostile interference. It is a plausible explanation for CMD's failure to process the batch file as intended; Windows execution of the corrected file remains the definitive test.
- **Correction:** v0.6 reuses the same read-only v0.17.3 preflight logic and companion engine, but the BAT is ASCII with 93 CRLF line endings and zero lone LF. The README explicitly warns not to convert line endings.
- **Current package:** `LocalAI_SamplerRepair_PreflightProbe_v0.6.zip`, staging branch `uploaderworkaround`, branch head `e7dce6edcd7ee5e4bf38fadc076ba7a7438fcc29`, ZIP blob `260d64dec5c53f817e43153622f044edc3b0d4b3`, size 31,642 bytes. BAT blob `023be9eee28435d28740cad44d592619a58a140b`. It contains the unchanged BOM-prefixed v0.17.3 engine blob `e9875e5f00393f2f21754318315b7d6e3f21c545`.
- **Package revalidation:** The staged BAT was fetched back and confirmed as CRLF (93 CR / 93 LF / 0 lone LF). The fetched ZIP was decoded and all three local and central records, offsets, sizes, CRCs, and EOCD were checked. The engine still has its BOM and UTF-8-with-BOM write policy. No target Windows execution has yet occurred.
- **Superseded artifact:** Do not use v0.5. Its BAT has LF-only line endings. Use only v0.6 for the next read-only check.
- **Safety:** v0.6 calls only `-PreflightOnly`; it does not apply changes, create backups, replace files, build/change the queue, load a model, or run inference. No LocalAI workspace files have been changed by these repeated probe launches.
- **Next step:** Run v0.6 once, then inspect its main log and child log. If the window still disappears, stop issuing new BATs and switch to a persistent, user-opened Command Prompt diagnostic so the console cannot vanish before the error can be read. Do not APPLY or run the benchmark queue.


## Persistent-console diagnostic required — 2026-12-24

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
