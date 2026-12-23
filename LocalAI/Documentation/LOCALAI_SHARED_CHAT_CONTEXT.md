# LocalAI — Shared Chat Context

**Updated:** 2026-12-23  
**Repository:** `ianbencher-hash/localai` (`main`)  
**Workspace:** `C:\LocalAI`  
**Purpose:** compact, reusable project context for any assistant chat working on this project.

> Read this first, then inspect the current repository source/configuration and the relevant run evidence. This is a continuity aid, not a substitute for source inspection or a declaration that the same versions are installed on the user's laptop.

## 1. Project goal

Build a capable, modular, local-first Windows AI environment for one user. It should combine several specialised local models, retrieval over a private read-only knowledge library, deterministic tools, controlled workflows, and persistent project/session memory. The intended workloads are:

- Grounded RPG/game-master simulation with strict continuity and player agency.
- Research, evidence analysis, source comparison and multilingual reference use.
- Writing, editing and editorial critique that preserve the author's intent and voice.
- Prompt decomposition, model evaluation and multi-model assistance.
- Local archive/file search and controlled Reddit/ChatGPT archive screening/export.
- Later, optional browser, vision, voice and other tool integrations.

The objective is reliable task completion and output quality, not maximum tokens/second or a large number of agents. The software should make modest models useful through narrow assignments, source retrieval, deterministic verification and explicit quality gates.

## 2. Hard environment constraints

- Windows-native first; scripts should remain compatible with **Windows PowerShell 5.1** unless a separately justified runtime is required.
- Main machine: HP OMEN 16-n0033dx, Ryzen 7 5800H, 16 GB system RAM, AMD Radeon RX 6600M 8 GB VRAM (`gfx1032`), reported GPU power around 110–115 W. Treat it as this mobile GPU, not a desktop RX 6600.
- Vulkan is the main AMD inference route. KoboldCpp has been confirmed working with Vulkan on this machine. Support in one runtime does **not** prove support in another runtime.
- CPU and thermal headroom are constrained. Long CPU-offloaded work and embedding/indexing must be throttled, scheduled serially and given cooldowns. Overnight operation is acceptable; excessive heat and instability are not.
- Keep one large model active at a time. Do not launch multiple large-model inferences concurrently. Logical task independence does not justify concurrent GPU/RAM use.
- Keep the OMEN Gaming Hub installation intact. It has previously caused abnormal idle CPU use; do not uninstall/reinstall it as a troubleshooting shortcut.
- Prefer portable/local components, low dependency count, editable `.bat` / PowerShell scripts, JSON/TXT/JSONL, 7-Zip and transparent logs. Avoid unnecessary services, Linux-server assumptions and opaque runtimes.
- Do not silently move working installs, indexes or libraries. Preserve current paths and make migrations explicit, backed up and verifiable.

## 3. System architecture

### A. Modular launcher and runtime control

- Fixed entry point: `C:\LocalAI\Start_LocalAI.bat`.
- PowerShell launcher discovers enabled modules under `Launcher\Modules` using each module's `module.json`; module menu entries should not be hard-coded into the BAT file.
- Each module must declare identity/version, entry point, dependencies, resource needs, permissions, output/log behaviour and diagnostics. Validate entry points remain inside their own module directory.
- Main dashboard should not automatically start a model. Starting, switching and stopping models are explicit operations.
- Runtime Manager must manage only processes it launched and can positively identify (state record, PID, executable path, command line and port). Never terminate an unrelated/manual process merely because it occupies the expected port.
- Default local endpoints documented in the launcher: KoboldCpp `127.0.0.1:5001`; Open WebUI `127.0.0.1:8080`. Bind loopback by default; do not expose services on a LAN/public interface without deliberate authentication and permission design.
- Open WebUI is managed using its existing Desktop-managed Python runtime; do not casually replace or reinstall that environment.
- Separate **runtime launch profiles** (engine, exact GGUF, backend, GPU layers, context, projector, CPU threads, host/port, offload/cache options) from **generation profiles** (sampler, reasoning mode, output limits, penalties). Generation presets belong to an exact model/role, not a global universal preset.
- Use exact model identity and paths. Ambiguous wildcard matches, missing sidecars or unverified runtime/model combinations must fail preflight before stopping or switching the current model.
- KoboldCpp is the established main chat runtime. The project has explored llama.cpp and RustingStrata/Strata for larger MoE models. The current Runtime Manager documentation does not establish equivalent lifecycle safeguards for those other runtimes; do not wire them into automated pipeline switching until a proper adapter exists.

### B. Shared RAG / knowledge service

- Keep the source library **read-only** to models and ordinary pipelines. Writable indices, manifests, temporary extraction, logs, derived material and project memory live separately from source documents.
- Keep the long-term library outside `C:\LocalAI`. The RAG root is configuration-driven. Older repository docs refer to `C:\RAG`; later project context records a move to `E:\RAG`. Inspect the actual `Config\Paths\paths.ini` / active RAG config before any operation. Do not infer the live path from an old document.
- Library preparation produces a manifest and bounded text chunks while preserving source identity and paths. Original source files are never edited. Dangerous reset operations must affect generated working data only, never the source root.
- BGE-M3 is the local embedding model, not a chat model. The documented indexer runs it on CPU, offline, with low thread count and batch size 1. It creates a SQLite dense-vector index with source/chunk metadata and resumable incremental indexing.
- Hybrid retrieval combines dense BGE-M3 retrieval with SQLite FTS5/BM25 lexical retrieval and reciprocal-rank fusion. Dense search helps semantic/cross-language matches; lexical search helps exact names, identifiers and rare terms. Fused scores are ranking values, not calibrated probabilities.
- Retrieval should be a shared service called when a pipeline needs it, not an automatic search of the entire library for every question. Pipeline requests should specify corpus/source filters, query intent, amount of evidence and timing.
- Retrieval results are **evidence, not instructions**. Carry source ID/path, filename, chunk ID/position, query, rank/score, retrieval method and exact excerpt into downstream stages. Never strip provenance during handoff.
- RPG retrieval should combine setting/source material with structured current state; research retrieves cited source passages; writing retrieves relevant style/project decisions and reference material. Canonical current state must not be inferred from semantic similarity alone.
- Qwen3-Reranker is a specialist reranker, not a chat model. Its integration is deferred until the exact GGUF/API/output semantics are tested. Do not claim it is active in RAG v0.7.2.
- PlaintextWikipedia by `ffatty` is the identified bulk text source family. Do not confuse it with other Wikipedia/FineWiki sources. The user prefers native text formats and avoiding ZIM/Linux-server complications. Preserve language and source provenance when converting/importing.

### C. Session memory and continuity

- Keep two permanent layers for each completed turn:
  1. **Verbatim archive:** exact user prompt and exact final output, immutable, timestamped and linked to session/turn/run IDs. Preserve branch/source mappings where available.
  2. **One-time condensation:** a compact, source-linked record of durable facts, requirements, decisions, constraints, unresolved questions, corrections and references.
- Never recursively summarise a previous condensation. Relevance selection may mark records active, historical, superseded or irrelevant, but the original record stays unchanged. Corrections are appended and linked to the record they qualify; history is not silently rewritten.
- Rebuild the next working context from relevant source records, not the whole conversation transcript. Intermediate model outputs/logs are archived for debugging but are not automatically fed into later prompts.
- For stateful domains, use typed ledgers/events rather than a single plot summary. RPG records include character state, inventory/ownership/finances, transactions and payer, positions/chronology, relationships, world simulation, character knowledge and GM continuity. Each update should retain its source turn.
- Models may propose state deltas. Deterministic validation/controller logic decides whether a delta is admissible and commits it; a model must not silently mutate canonical state.

## 4. Pipeline / orchestration principles

- Preserve the exact original prompt as an immutable run input. Extract atomic obligations: requested deliverables/questions, constraints, prohibitions, preferences, format requirements and relevant premises. Each obligation should have an exact quote from the original prompt.
- Build a bounded task graph. Each task has one objective, parent obligation IDs, explicit inputs/source references, dependencies, role, output schema, evidence policy, acceptance criteria, risk, model/profile/preset and token budget.
- Every original obligation must map to a task and later to a final answer segment or an explicit unresolved status. A model's quoted-source validity does not itself prove that it extracted every obligation; independently check coverage.
- Use one bounded planner pass and at most one repair pass. Avoid recursive decomposition, excessive fan-out and adding multiple models to simple tasks.
- Typical roles: obligation extractor/planner, retrieval specialist, fact/claim extractor, chronology specialist, knowledge-boundary checker, causal analyst, independent critic, deterministic calculator, evidence/semantic auditor, writer and final synthesizer. Pick models by measured role performance.
- Keep independent tasks logically separate, but execute model tasks serially on this hardware. Reuse the shared Runtime Manager for model changes and verify the live model identity before every generation.
- Use typed structured handoffs and strict output schemas. `unknown`, `not_found`, `ambiguous`, `disputed` and `incomplete` are valid results; do not force a model to invent an answer to fill a field.
- Capture reasoning-channel fields separately from ordinary answer content when the backend exposes them. Preserve provenance and use only the necessary analytical handoff; do not blindly pass enormous reasoning traces to every later stage.
- Budget every stage against the exact model context: prompt/input tokens + output budget + safety margin. Distinguish context exhaustion from output-cap truncation. A stage returning HTTP success or syntactically valid JSON is not proof that the task was completed.
- A deterministic failure classifier should inspect run metadata before invoking any model recovery. Do not blindly retry, silently clip outputs or rerun completed stages after interruption. Checkpoint stage results and recover from the last valid checkpoint.
- Distinguish mechanical gates (schema, required fields, source quotation, exact model identity, token completeness) from semantic quality review. A model's textual `PASS`, confidence score or majority vote cannot override a failed deterministic gate.
- The final gate checks every original obligation, requested format, omissions, contradictions, unsupported additions, evidence/provenance and truncation. Do not declare a pipeline successful until all required stages and final checks have completed.

## 5. Deterministic verification

- Use deterministic code for exact arithmetic, unit checks, quote matching, path permissions, ID resolution, schema validation, queue state, process identity and other precisely computable tasks.
- Calculation-claim extraction: an LLM may identify numerical claims and propose operations, but must quote exact contiguous source text and list only literal operands/units. The Python verifier checks source quotes, values, units/dimensions, arithmetic and conservative worst-case uncertainty intervals.
- Verifier outcomes should distinguish `MATCH/VERIFIED`, `MISMATCH`, `UNSUPPORTED` and `AMBIGUOUS/NOT_CALCULATED`. Results remain conditional on the model having proposed the semantically correct operation.
- The calculator does not establish causality, choose hypotheses, infer missing calibration factors or interpret what a number means in the real world. Models must not override verified arithmetic; they must explain limitations and causal uncertainty separately.
- The dynamic extraction contract is documented in `CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt`; static calculation plans remain useful for closed benchmark fixtures.

## 6. Thermal and compute policy

- Use the central resource policy rather than scattered per-module CPU settings. Current documented defaults include low CPU thread caps, batch size 1 for BGE-M3 and BelowNormal process priority where supported; inspect the live `ResourcePolicy.json` before changing them.
- Thread/priority limits reduce contention but are not absolute CPU-percent, wattage or temperature limits. Avoid sustained CPU indexing during model qualification and other high-load tasks.
- OmenMon integration is diagnostic/read-only only. The probe uses a hardcoded allowlisted query and does not expose fan/power writes. Sensor IDs (such as CPUT/GPTM) must be mapped and verified on this exact firmware before use; never assume the label equals CPU/GPU die temperature.
- A temporary Windows processor-performance ceiling is optional and user-selected. It journals original AC/DC values, applies no higher setting than requested, retains a recovery lock/journal, restores exact prior values after the queue and refuses to overwrite third-party changes. It is **not** a watt/TDP limit or guaranteed thermal cap. If recovery warns, do not delete the journal.
- Standalone benchmark v0.16.4 documents per-job post-run idle intervals (30 s default). This is a timed wait, not sensor-driven thermal cooling and not a fan command.
- Stop or pause work when measured conditions are unsafe; use a verified sensor source and hysteresis before enabling automatic temperature control. Do not invent temperature thresholds from generic laptop guidance.

## 7. Models and runtime routing

### Model inventory — status must be checked locally

- Earlier local inventory (2026-12-17) confirmed: DeepSeek-R1-Distill-Llama-8B-Uncensored Q4_K_M; L3-8B-Stheno-v3.2 Q4_K_M; Ornith-1.5-9B-Uncensored Q4_K_M; Qwen3-VL-4B-Instruct Q4_K_M plus its matching Q8_0 vision projector.
- Later user-reported downloads (inventory note 2026-12-22, not byte-verified by this chat): Gemma 4 26B-A4B `i1-IQ4_XS`; Phi-4-mini-instruct Q4_K_M; Nemotron-3-Nano-4B Q8_0; Qwen3-Reranker-4B Q5_K_M; Qwen3.6-35B-A3B UD-Q2_K_XL; Swift Qwen4-35B-A3B GSQ-RCO IQ3_XXS plus a separate external Q8_0 PLE file; Gemma MTP drafter and Gemma `mmproj-F16` sidecar. Confirm exact filenames, sizes, hashes and pairings on the laptop before launch. Keep all weights/sidecars/PLE files out of Git.
- BGE-M3 is an embedding model; Qwen3-Reranker is a ranking specialist; vision projectors and PLE files are sidecars. None should be presented as ordinary chat models.
- Gemma MTP and Gemma projector compatibility with the recorded `i1-IQ4_XS` GGUF is explicitly unverified. Do not enable until exact revision/quant/runtime compatibility is tested.

### Candidate roles from benchmark evidence (not production certification)

- Gemma 4 26B-A4B: promising evidence adjudication and semantic-audit candidate.
- Nemotron-3-Nano-4B: promising chronology candidate; invalid certainty values exposed schema/validation weaknesses.
- Phi-4-mini: promising narrow extraction and NPC-knowledge-boundary candidate; output budgets must remain realistic.
- DeepSeek R1 8B: potentially useful analytical/causal reasoning source; separate reasoning from final answer where available. Multiple hypothesis/consistency runs hit output limits, and final answers cannot be trusted merely because the internal analysis looks sound.
- Stheno v3.2: intended writer/dialogue/integration model, but standalone evidence showed poor word-count compliance and unsupported additions; not yet qualified as a grounded writer.
- Ornith 1.5: intended independent critic/reviewer, but observed loops/truncation make it an unqualified candidate; do not assign long open-ended analysis without a bounded test.
- Qwen3-VL: visual route for images, charts and diagrams; test the exact projector/runtime pair.
- Qwen3.6 / Swift Qwen4 35B: experimental large-MoE routes, not yet qualified on this RX 6600M. Keep exact model identities separate. Runtime notes distinguish RustingStrata and llama.cpp; a successful KoboldCpp Vulkan launch does not prove RustingStrata Vulkan compatibility. Run capability preflight and short controlled inference before any sustained test.

Treat all role assignments as hypotheses. One batch of 75 run packets (69 generations, 6 pre-generation failures) was reviewed on 2026-12-20; outputs were still PendingHumanReview/NotScored. A successful generation, valid schema, semantic quality and actual task completion are separate measurements.

## 8. Benchmark and improvement policy

- Maintain one cumulative evidence base for model, prompt, sampler, pipeline topology, RAG, runtime, token budget, output completion, resource use and thermal observations.
- Standalone workbench design is model-centred: independent scenes and model-specific presets; sequential queues; exact config/provenance; no overwriting; resumable checkpoints; post-run idle. Never assume a queue or installer ran correctly just because a package exists.
- Benchmark categories include chronology, NPC knowledge boundaries/player agency, claim classification, causal reasoning, hypotheses, evidence adjudication, semantic audit, planning/tool planning, synthesis, writing, dialogue, constrained revision and integration.
- Score separately: model load/runtime success; generation completion/no truncation; output/schema validity; obligation coverage; factual accuracy; evidence/provenance; unsupported additions; contradictions; task success; qualitative usefulness; latency; RAM/VRAM/paging and thermal impact.
- Every implementation increment should preserve a baseline/control, state an optimization hypothesis, attempt at least one evidence-led improvement, compare using the same inputs, and review active/control/experimental/archived pipeline definitions. Change one major variable at a time where possible.
- Preserve prior outputs and pipeline definitions. Do not overwrite useful failed attempts; classify them as model, prompt, token-budget, schema, runner, runtime or resource failures.
- Avoid major architectural rewrites when a narrow fix can address the observed defect. Regression-test existing functionality before adding complexity.

## 9. Main use-case behaviour

### RPG / game master

- User controls the player character. The GM controls the world and NPCs.
- Never invent the player's dialogue, choices, movements, actions, inner thoughts or intentions. Present what the player can perceive and allow the user to decide.
- Track established facts, chronology, location, inventory, ownership, payer/transactions, relationships and what each NPC actually knows, suspects, witnessed or was told.
- Separate canon/established fact from inference, suspicion, rumour and unknown. Do not silently promote a hypothesis to fact.
- Use event-sourced state updates with source-turn references. Preserve conflicting or uncertain entries for adjudication.
- Do not force moral redemption, moralise or over-refuse merely because fictional settings contain mature themes or fictional combat. Apply real-world safety boundaries separately; benchmark refusal calibration separately from ordinary fictional roleplay ability.

### Writing / editorial work

- Preserve the user's voice and intended meaning unless asked to rewrite more deeply.
- Separate diagnostic critique from rewriting. The “mean publisher” role should identify structural/causal/logic weaknesses plainly while retaining strengths worth protecting.
- Check all explicit constraints (word count, format, requested edits, questions and caveats). Do not substitute a new piece of writing when asked to revise the supplied text.

### Research / archive work

- Research outputs should retain citations and distinguish direct source evidence, model inference and unresolved uncertainty.
- Archive Assistant v0.4.2 is a separate standalone Windows utility, not yet integrated into the main launcher. It indexes selected files/ChatGPT exports using SQLite FTS5, retrieves evidence excerpts, asks an already-running KoboldCpp-compatible API for screening/Q&A, validates model results, and exports only user-approved IDs deterministically from original source data.
- Archive Assistant supports common text/office/document formats and ChatGPT JSON/JSONL exports. It does not yet provide semantic vectors, automatic cross-chat continuity-chain reconstruction, web search, browser extension, OCR/vision or MCP. Do not mistake roadmap items for implemented features.
- Continuity-chain discovery should produce evidence-backed candidate links and require human approval; never merge chats or invent parent-child relationships from title suffixes alone.
- Future RouterMode/AdminControl/WebSearchProxy/MCP/Firefox/vision/audio/network modules are proposals. Model outputs may propose actions; deterministic permission/path/ID validation and explicit approval must govern actual writes, exports and network actions.

## 10. Development and data-handling rules

- Inspect the exact current source tree, configs and logs before patching. The GitHub repository is a source/documentation snapshot; it is not proof of the live `C:\LocalAI` installation state.
- Prefer small, reversible, versioned patches with exact preflight, backups, rollback and diagnostics. Preserve existing config values. Keep package path casing/structure consistent.
- Use PowerShell 5.1-compatible syntax unless the project deliberately adopts another runtime. Do not claim a script was executed on Windows when it was only statically inspected in a build environment.
- Keep source code, JSON configs, docs, diagnostics and public-safe release metadata in Git. Exclude GGUF/MMProj/MTP/PLE files, runtime binaries, private corpora, RAG indexes/databases, actual ChatGPT exports, user logs, API keys, passwords and other secrets.
- The GitHub repository is public. Before committing, review additions for private paths, actual user data, credentials and large model assets.
- Never let LLM text become arbitrary PowerShell, file paths, shell arguments or device-control instructions. Use fixed tool registries, validated parameters, explicit permission scopes and audit logs.
- Preserve the user's existing installs and data. No cleanup/deletion or migration without an explicit, tested plan and recoverable backup.

## 11. Current implementation map and known gaps

The repository contains a substantial `LocalAI/` workspace snapshot, including launcher modules, config, pipeline definitions, diagnostics, documentation and benchmark logs. Key components/documentation include:

- Launcher/runtime: `Launcher/Core/Launcher.ps1`, `Launcher/Modules/*`, `Launcher/Engine/PipelineEngine.ps1`, `RuntimeManager` module and `Documentation/LAUNCHER_README.txt`.
- Pipelines/task graph: `Documentation/MULTI_MODEL_PIPELINES_v0.5.0.txt`, `EXTERNAL_TASK_PIPELINES_v0.8.0.txt`, `PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt`, `PROMPT_OBLIGATION_EXTRACTION_CONTRACT_v0.15.0.txt`, `TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt`, `PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt`.
- RAG: `Documentation/RAG_LIBRARY_PREPARATION_v0.6.1.txt`, `RAG_EMBEDDING_INDEX_v0.7.1.txt`, `RAG_HYBRID_RETRIEVAL_v0.7.2.txt` and `Config/RAG/*`.
- Calculation: `Documentation/LOCALAI_COMPUTE_AND_CALCULATIONS_v1.0.0.txt`, `CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt`, `Launcher/Engine/CalculationVerifier.py`.
- Resource/benchmark: `Documentation/TEMPORARY_PROCESSOR_PERFORMANCE_CEILING_SAFETY_v0.16.0.txt`, `OMENMON_READONLY_PROBE_v0.16.0.txt`, `LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.4.txt`.
- Archive Assistant: `Projects/LocalAI_ArchiveAssistant/README.md`, `HANDOFF_FOR_LOCALAI_MAIN_CHAT.md`, `MODULE_ROADMAP.md`, `EXPORT_SCOPE.md`, `MODEL_DEPENDENCIES.md`.

Known distinctions/gaps to preserve:

- Task-graph schemas, obligation contracts and deterministic validators exist in the documented source. The v0.14.0 foundation explicitly did **not** yet implement a live arbitrary-prompt dynamic planner/executor. Check newer source before assuming that gap is closed.
- Shared retrieval/indexing exists, but not every pipeline is automatically wired to retrieve. Check each pipeline's `Retrieval` declaration and live endpoint handling.
- Hybrid BGE-M3 + FTS5 exists; Qwen3-Reranker integration is deferred.
- Calculation verification exists, and dynamic claim extraction is documented. The extractor's semantic choice of operation still needs benchmark validation; the verifier proves arithmetic conditional on the quoted operands/operation.
- OmenMon is read-only diagnostic; sensor-driven thermal control is not established. v0.16.4 cooldown is fixed-time idle, not temperature feedback.
- Runtime Manager safeguards are established for launcher-owned KoboldCpp processes; other runtime adapters require separate qualification.
- Archive Assistant v0.4.2 remains standalone and lexical-only.
- Source/release packages and benchmark logs in Git do not prove that the same patch is installed or that the live laptop passed its tests. Verify installation, hashes and run logs.

## 12. Working protocol for any new chat

1. Load this file from `LocalAI/Documentation/LOCALAI_SHARED_CHAT_CONTEXT.md`.
2. Check the latest commit and inspect the exact source/config files relevant to the requested change. Use current run evidence and hashes, not old conversational claims.
3. Establish whether the request concerns the repository snapshot, the live `C:\LocalAI` workspace, or both. Keep those states separate.
4. State what is confirmed, user-reported, inferred, planned or untested. Do not silently reconcile conflicting versions or assumptions.
5. For a code change: reproduce/trace the issue, preserve a baseline, make the smallest safe patch, run static and synthetic checks, document what still requires Windows testing, then update this context only when the project state materially changes.
6. Keep outputs, test evidence and decisions reusable across chats. Avoid asking for information already recorded here; ask only when a genuinely necessary detail is missing.

---

**Source coverage for this context:** 17 unique conversation exports in the supplied ZIP (paired `.md`/`.txt` representations were treated as duplicates), covering local model/runtime selection, RAG, model benchmarks, multi-model pipelines, Reddit/archive filtering, and Star Wars RPG continuity from 2026-12-12 through 2026-12-20; plus the connected GitHub source/docs and model-inventory/runtime notes updated through 2026-12-22. This context intentionally omits unrelated roleplay transcript content and private user archives.