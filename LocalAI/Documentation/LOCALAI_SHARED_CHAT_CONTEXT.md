# LocalAI — Shared Chat Context

**Snapshot:** 2026-12-23 · **Repository:** `ianbencher-hash/localai` (`main`) · **Workspace:** `C:\LocalAI`

> Read this before project work. It is a compact continuity layer, not a substitute for inspecting current source, configuration, run logs or the live Windows installation. Always distinguish repository state from the user's laptop state.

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

- **Latest installation/qualification recovery status (2026-12-23):** `LOCALAI_INSTALLATION_AND_QUALIFICATION_RECOVERY_2026-12-23.md`. Read its final chronological addendum first. It supersedes earlier status where later live tests proved fixes: RuntimeManager BOM repaired; standalone benchmark evidence path works with a retained Markdown-fenced-JSON warning; PlanHash, Int64 fingerprint and CandidateIsRepeat/transactional queue fixes are functioning; the 100-job/five-model queue is verified and must be preserved. Current blocker is the still-unrepaired PipelineRunner selected-preset metadata reconstruction: its attempted repair rolled back cleanly after the repair script's invalid three-argument Replace call. Dynamic preflight and the overnight run remain outstanding.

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