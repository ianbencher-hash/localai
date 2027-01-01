# LocalAI — General New-Hire Onboarding and Operating Mandate

**Document ID:** LOCALAI-ONBOARDING-001  
**Version:** 1.1  
**Prepared:** 2026-12-28  
**Revision:** 1.1 (2027-01-01; additive engineering-method supplement; existing project-state snapshot remains dated 2026-12-28)  
**Audience:** Every new department, PM, Design, Engineering, QC, Order Manager, Executioner, Benchmark Reviewer, and continuity chat working on the LocalAI project.  
**Repository:** [ianbencher-hash/localai](https://github.com/ianbencher-hash/localai)  
**Companion control record:** [`Projects/LocalAI_MainProject/PM_STATE.md`](PM_STATE.md)

> **Snapshot warning:** At the time this onboarding was prepared, `PM_STATE.md` on canonical `main` still carried a December 26 snapshot and listed the legacy Workbench menu-suppression task as current. That is superseded by PM Decisions 31–34 from December 28. The companion PM-State refresh is included in the documentation PR prepared with this guide. Until it lands, use the latest live Issue #5 comments, not the stale December 26 directive.

---

## 0. Read this before doing anything

This is the project's consolidated onboarding brief. It combines the user's December 12–20, 2026 conversation archive, the December 20 KoboldCpp screenshots, later project handovers and source records, and the controlling PM decisions recorded through December 28, 2026.

It is a **context and operating guide, not an authorization**. A hire must still read the live PM State, inspect the latest comments on Issue #5, re-fetch the current `main` SHA and exact relevant branch/PR heads, and obtain a task-specific order before editing code, running anything on the workstation, changing configuration, touching protected data, running benchmarks, merging or releasing.

The historical conversation archive ended on December 20. The latest PM decisions and source state in this document extend through December 28. Where old conversation advice conflicts with a later explicit user decision, accepted PM decision, or live source pin, the later controlling item wins. Earlier assistant proposals are not authorization.

### First-session checklist

1. Read this document and the live [`PM_STATE.md`](PM_STATE.md).
2. Read the latest comments on [Issue #5](https://github.com/ianbencher-hash/localai/issues/5), including PM Decisions 31–34 and the supplemental user-context reconciliation.
3. Re-fetch the live `main` SHA, your assigned branch/PR, exact changed-file set, and relevant source blobs. Do not rely on short SHAs copied from old handoffs without checking them.
4. Identify your role, accountable owner, exact deliverable, allowed operations, prohibited operations, and stop condition.
5. If a material historical fact is missing, ask the user a focused question. Do not invent it from a nearby config file, model name, screenshot, or assistant recollection.
6. Work in a bounded phase. Report what is verified, user-reported, inferred, unknown, implemented-but-not-target-verified, accepted, deferred or blocked. Stop at the order's review gate.

---

## 1. Project mission and success criteria

LocalAI is intended to be a private, local-first, mostly offline assistant environment that coordinates specialised local models through a controller, shared workspaces, deterministic tools, retrieval and council-style multi-stage pipelines.

Its purpose is not simply to host one chat model. It is to make individually limited models useful by coordinating them: retrieval gathers the right evidence; specialist models inspect different aspects; reviewers challenge weak inferences; deterministic code checks state and calculations; a final writing model produces the user-facing result; and the pipeline records provenance and intermediate outcomes.

**Primary success criterion: output quality and reliability.** Do not optimise the architecture around minimising model launches, inference calls, compute, latency or cost unless a concrete stability or resource boundary requires it. The user accepts slow, serial work, including long waits or overnight processing, when it improves quality and reliability.

A host-wide single-generation lane is a **concurrency and machine-stability boundary**, not a cap on the number of reasoning stages. A complex task may involve many sequential model launches and separate review rounds. No hidden concurrent generation or unobservable queue is permitted in the first-RC design.

Other core goals:

- Local-first operation, privacy, offline readiness and no unnecessary external dependency.
- Preserve source material and original files; generated memory, indexes, logs and outputs belong in separate writable locations.
- Explicit provenance, timestamps, model/runtime identity, stage identity and validation results.
- Clear uncertainty: never turn correlation into proof or an unverified claim into an established fact.
- Modular workflows, so independent capabilities can be developed and qualified without destabilising the core.
- Practical Windows-native operation that the user can run and understand without needing to become a PowerShell developer.

---

## 2. Authority, evidence and historical-context discipline

### 2.1 Authority order

When sources conflict, use this order:

1. The user's latest explicit decision or approval.
2. The latest live PM decision/order in GitHub, including later issue comments that supersede older work orders.
3. Live repository state: branch refs, commits, PR descriptions, review comments, workflow runs, changed paths and exact blob hashes.
4. The latest PM State and durable project documents, subject to their stated snapshot dates.
5. Target-machine evidence supplied by the user: file paths, hashes, screenshots, logs, runtime responses and benchmark outputs.
6. Historical chat exports and handovers, with their date and scope limitations.
7. Earlier assistant advice or proposals, which are not authoritative unless explicitly adopted.

GitHub source does not prove local installation. CI does not prove target-machine behavior. A screenshot does not prove the current setting. A model's response does not independently verify its own claim.

### 2.2 Required labels

Use these terms explicitly in reports:

- **Verified:** independently checked against the named source, bytes, run or exact test.
- **User-reported:** supplied by the user but not independently rechecked.
- **Documented:** present in a named source file or accepted decision record.
- **Inferred:** supported interpretation, not direct evidence.
- **Unknown / Unverified:** not established; do not translate this into “missing”, “broken” or “failed”.
- **Proposed / Deferred:** idea only; no implementation authority.
- **Implemented, not target-verified:** source or CI exists, but the user's machine/runtime has not passed the relevant test.
- **Accepted:** PM has accepted the specifically named deliverable and scope. Acceptance is not automatically merge or release permission.
- **Blocked / Held:** a defined condition prevents the next action.

### 2.3 Recovering missing context is part of the job

The user has explicitly warned that a great deal of shared context may have been lost across earlier chats and departments. The repository is not a complete record of every decision, trial, failed approach, reason, or configuration experiment.

Therefore:

- Ask the user when a decision depends on undocumented history: why a setting was changed, which model was being tested, what a previous department discovered, why an approach was abandoned, or what behavior they expect from an old workflow.
- Ask one focused question that identifies the exact uncertainty and why it matters. Do not make the user repeat details already recorded in current memory, PM State or source files.
- Treat user recollection as valid evidence with the label **user-reported**. It is not inferior merely because it is absent from Git.
- Keep user recollection, repository documentation and current independent verification separate.
- When a blocker remains unresolved after reasonable investigation, identify it precisely and invite the user to suggest a workaround. The user may have useful system-level insight even when they do not know the technical implementation.
- Record durable answers in project documentation, not only in a chat memory.

### 2.4 Historical source archive reviewed

The uploaded archive contains 17 conversation histories, exported as paired Markdown/TXT files, covering December 12–20, 2026:

- `Assess local LLM setup` — local model goals, hardware, runtime and RAG direction.
- `Local LLM RAG Setup Guide` — model roles, Open WebUI, multilingual retrieval and library organisation.
- `Benchmark Scene Continuation` — Kestrel Shelf benchmark and early council experiments.
- `Start Star Wars RPG (5)` through `(8)` — campaign continuity, user agency, investigative world state and RPG council concepts.
- `Reddit Filtering Requirements` and `(1)` through `(9)` — Personal Information Assistant, weather/RSS/Reddit design, launcher modularity, local pipelines and recovery history.

The uploaded KoboldCpp screenshot archive contains four screenshots from December 20 and December 28. They are historical configuration evidence, not a complete target-machine inventory. The user explicitly clarified that Jinja is off on standard startup and was manually enabled for an experiment; the model used in that experiment is unknown.

---

## 3. User's machine and operational constraints

### 3.1 Hardware identity

The target is an **HP OMEN 16-n0033dx**, purchased in late 2021:

- CPU: AMD Ryzen 7 5800H.
- GPU: AMD Radeon RX 6600M mobile, 8 GB VRAM, RDNA2 / Navi 23 / `gfx1032`.
- System memory: 16 GB RAM.
- OS: Windows 11; the December 28 Stage 0 snapshot recorded build 22631.
- The HP configuration has been observed/reported to permit approximately 110–115 W GPU power. Do not substitute desktop RX 6600 data or generic RX 6600M assumptions for this specific laptop configuration.

The machine is thermally constrained under sustained combined CPU/GPU work. The user values stability and correct output over speed. Jobs may run slowly or overnight, but they must be observable and bounded safely.

### 3.2 Network, storage and downloads

- Rural download speed has typically been around 160–190 kB/s, sometimes ~250 kB/s; temporary faster periods may occur.
- AI/RAG downloads have been constrained by monthly data allowances. The exact remaining allowance changes and must be asked only when relevant.
- Storage free space has varied; check before a large download, extraction or conversion. Temporary extraction may need more disk than the compressed archive.
- Alternate Wi-Fi or phone tethering may be used by the user for large downloads.
- Prefer direct, resumable and verifiable downloads. Explain approximate sizes and extraction overhead before asking the user to obtain large files.

### 3.3 Machine protection

- **Do not remove, reinstall or casually modify OMEN Gaming Hub.** It is retained for laptop controls; past interference with it caused or risked fan/driver-management problems.
- Do not alter BIOS, drivers, fan curves, firmware or global power plans as routine troubleshooting.
- Benchmark-only temporary processor ceilings have been used, including an 80% AC/DC Windows processor maximum. This is not a wattage/TDP limit. Any such operation requires explicit authority, exact prior AC/DC capture, visible logging and restoration of the exact prior values.
- User has observed OMEN Gaming Hub causing high idle CPU/RAM use. Treat it as a known operational variable, not a reason to uninstall it.
- Do not assume a loaded or orphaned inference process is harmless. Distinguish passive VRAM residency from active orphan work or a process holding device/driver resources. System stability outranks warm model residency.

### 3.4 User-facing engineering format

- User is technically engaged and wants accurate detail. Do not “dumb down” explanations or hide important caveats.
- User does not work comfortably with raw PowerShell. Provide a `.bat` wrapper and readable configuration wherever practical.
- Scripts should show progress, elapsed time, current phase, useful logs and a pause-on-error/exit behavior. Avoid silent windows that instantly close.
- User can edit a clearly documented `.bat` and can extract ZIP files. Do not assume familiarity with PowerShell internals.
- Avoid adding Python, Docker, WSL, Linux services, databases, background daemons or other runtimes unless they provide a clear and justified benefit.
- Do not leave multiple large models loaded concurrently unless a separately approved design proves the behavior safe.

---

## 4. Workspace and protected data

### 4.1 Local workspace structure

The main workspace is `C:\LocalAI`, with working areas such as:

- `Applications` — portable runtimes and tools.
- `Models` — GGUF weights and model sidecars.
- `Launcher` — core launcher, modules, state and engine.
- `Config` — model startup profiles, generation profiles, resource policy and workflow definitions.
- `Projects` — project-specific material.
- `Data` — application and local structured data.
- `Inventory` — local inventory records.
- `Logs` — runtime, diagnostic, benchmark and pipeline evidence.

The user previously reported that an early folder-creation BAT omitted some directories and they created those manually. Do not assume an old installer successfully created every path.

### 4.2 RAG / reference-library boundary

The RAG library was initially under `C:\RAG` and was later moved/planned to `E:\RAG` on an external SSD. Current project policy explicitly protects `E:\RAG`.

The intended conceptual layout separates:

- `library - read only` — original/reference material, read-only to model workflows.
- `shared - all llm` — shared generated output or collaboration data where deliberately permitted.
- Per-model output areas — separate RPG and other output folders.

Never let a model edit original library content. Indexes, normalized derivatives, summaries, episodic memory, logs and outputs belong outside the source library with explicit write scopes.

### 4.3 Protected resources

Unless a current order explicitly authorizes otherwise, preserve:

- `E:\RAG` and all external library content.
- Open WebUI data, its user database, settings and embedding/index state.
- The prepared 72-job benchmark campaign and all queue/run/evidence state.
- Existing KoboldCpp and RustingStrata binaries, model files, model hashes, templates, profiles and qualification history.
- The legacy Standalone Model Benchmark Workbench v0.17.0 and its model-centred KoboldCpp behavior.
- Current project branches and protected PR chains.

No broad disk scans, data relocation, config regeneration, model downloads, destructive cleanup, model reload, runtime start/stop, API probe, inference, power change or target installation should be inferred from a source-only order.

---

## 5. Model and runtime landscape

The following inventory combines older user handovers, current project records and explicit later corrections. It is not a live file listing. Verify exact local paths/hashes only when specifically authorized.

### 5.1 Established local model family and intended roles

| Model / component | Intended role or use | Important qualification |
|---|---|---|
| `Gemma-4-26B-A4B-it.i1-IQ4_XS` | Broad adjudicator / orchestrator candidate; high-value council reviewer and difficult analysis support. | User's principal larger general model. Do not call it a universal winner; qualify per task. Its presence in a benchmark does not prove every runtime route is ready. |
| `DeepSeek-R1-Distill-Llama-8B-Uncensored Q4_K_M` | Strong analytical/reasoning specialist; generate structured findings and identify issues. | User repeatedly observed that its final response can fail to apply its own sound reasoning. Prefer a dedicated, auditable reasoning/report extraction followed by independent review; never treat its final answer as unquestionable authority. |
| `L3-8B-Stheno-v3.2-Q4_K_M` | Literary / RPG scene writing and final prose integration. | Use after facts, state and audit corrections are assembled. Do not ask it to invent missing state. |
| `Ornith-1.5-9B-Uncensored-Q4_K_M` | Independent analysis, critique and second opinion. | A separate reviewer, not an automatic arbiter. Preserve provenance and uncertainty. |
| `Phi-4-mini-instruct-Q4_K_M` | Narrow integrity, factual or source-fidelity audit. | Useful as a constrained checker; not presumed to solve complex general tasks. Respect token/output budgets. |
| `Nemotron-3-Nano-4B-Q8_0` | Narrow chronology, timeline and NPC-knowledge extraction candidate. | A specialist experiment, not an all-purpose assistant. Earlier benchmark tests exist; check their RunIds and accepted status. |
| `Qwen3-VL-4B-Instruct-Q4_K_M` + matching `mmproj-Qwen3VL-4B-Instruct-Q8_0` | Image, chart, graph and visual evidence extraction; multilingual visual/text support. | Vision model is not a final authority. Retain timestamps, direct observations, interpretations and uncertainty separately. |
| `Qwen3-Reranker-4B Q5_K_M` | Retrieval reranking. | A reranker is not a chat generator, embedding model or fact-checker. |
| `BAAI/bge-m3` | Multilingual embeddings for retrieval. | Not a GGUF chat model. Keep embedding and reranking functions distinct. |

An older December 17 correction explicitly stated that Gemma 4 12B IT QAT Q4_0 had **not** been downloaded at that time. Do not list it as installed or available without later evidence.

Later user-reported additions include `mtp-gemma-4-26B-A4B-it.gguf` (~252 MB) and `mmproj-F16.gguf` (~1.19 GB) as optional Gemma sidecars. Their exact local hashes/compatibility were not inspected in the handover. They are not dependencies of the standalone Archive Assistant; do not assume they pair with the user's exact Gemma GGUF without checking the source revision and runtime.

### 5.2 Qwen3.6 / RustingStrata path

- Candidate model: `Qwen3.6-35B-A3B-UD-Q2_K_XL`.
- Recorded GGUF SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`.
- RustingStrata v1.8.9 executable SHA-256: `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`.
- The user's current path report is `C:\LocalAI\Models\GGUF\Qwen3.6-35B-A3B-UD-Q2_K_XL\Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`.
- The Stage 0 collector checked the non-nested path and reported it absent there. The user then supplied the nested path above. Therefore classify the model as **user-reported present at the nested path; exact bytes/hash not yet rechecked in this review**, not missing overall.
- RustingStrata v1.8.9 was independently hash-verified in the Stage 0 inventory. The user confirms it had previously been working before project work stalled.
- Historical smoke RunId: `20261225_064253_897_debbbe0a` (three Qwen3.6 runtime smoke repetitions; completion/transport evidence only, not semantic qualification).
- Only the 4096-token context tier is in the recorded Qwen3.6 qualification lane.
- Qwen4 remains a separate later route and is not to be folded into the legacy KoboldCpp Workbench.

### 5.3 KoboldCpp: startup profiles are not generation presets

This distinction is mandatory:

1. **Model startup/load profile**: model file, backend, context size, GPU layers, port, host, threads, projector and other runtime launch options. The LocalAI KoboldCpp launcher uses `Config\ModelProfiles\KoboldCpp` for these per-model load profiles.
2. **Generation profile/preset**: sampler/request settings such as temperature, top-p, top-k, min-p, repetition penalty and presence penalty. Historical per-model request presets live under `Config\GenerationProfiles\KoboldCpp` and are applied by the pipeline runner, not automatically just because a model was loaded.

The v0.3.1 profile documentation defines four conceptual modes: `Balanced`, `Analytical-Conservative`, `Creative-Exploratory` and `Roleplay-Expressive`. They are task modes, not four universal sampler recipes. Some models deliberately share sampler values across all modes; task instructions may create the distinction. Profiles carry status/provenance/notes and `NotConfigured` profiles fail closed.

Relevant historical source:

- [Generation profile documentation v0.3.1](https://github.com/ianbencher-hash/localai/blob/main/LocalAI/Documentation/GENERATION_PROFILES_v0.3.1.txt)
- [Generation preset/pipeline documentation v0.3.0](https://github.com/ianbencher-hash/localai/blob/main/LocalAI/Documentation/GENERATION_PRESETS_AND_PIPELINES_v0.3.0.txt)
- [Model-specific preset installer](https://github.com/ianbencher-hash/localai/blob/main/LocalAI/Apply_ModelSpecificPresets_v0.3.1.ps1)

The separate LocalAI launcher writes runtime state to `Launcher\State\koboldcpp-port-{port}.json`, including PID, executable and model path. That state file records the launched process/model identity; it is not the same as the per-model startup profile file.

### 5.4 KoboldCpp screenshots and the retired standalone benchmark settings

The four screenshots are historical evidence from December 20 and December 28, not a release configuration to reproduce.

The December 20 screenshots show standalone KoboldCpp v1.126.2 sampler values, Context 16,384, generation amount 2,048, Jinja enabled, Jinja Thinking/Think Effort set to `default`, and Lazy Tensors `auto`. The December 28 Quick Launch screenshot shows Vulkan on the RX 6600M, GPU layers `-1`, Context 16,384, ContextShift/FlashAttention enabled and Jinja disabled; its model field is blank.

The user clarifies that Jinja is off on standard startup and was manually enabled for an experiment. They now believe the screenshots relate to prior single-model benchmark runs performed outside LocalAI. Treat that as user-reported context, not recovered per-run provenance. PM Decision 36 retires these standalone screenshot settings and one-off comparisons as First-RC qualification inputs. **Do not spend additional work identifying the screenshot model, recreating those exact settings, normalizing the old sampler values or matching historical RunIds.** Retain old logs/screenshots as historical audit material; do not delete or rewrite them.

The December 20 conversation records the historical intent: one settings envelope applied to the benchmarks for an unidentified model, and the first Nemotron run was intended to use untouched startup defaults as a control before applying Phi-aligned tuning. That historical experimental design need not be reproduced for First-RC.

**New generated benchmark evidence supersedes the old standalone comparisons.** Each new matrix cell must identify its actual model/GGUF hash, runtime executable/version/hash, LocalAI startup-profile path/hash and effective launch settings, generation-profile/preset hash and actual request sampler values, benchmark/scene and prompt identity, context/output budgets, token counts, finish/truncation reason, and run/queue/plan identity. Preserve raw request/response evidence and integrity hashes. Qualification must come from the new runs, not a guessed mapping of old screenshots.

The user-supplied KoboldCpp profile ZIP contains 17 JSON files: seven per-model root startup profiles, each explicitly marked starter/not benchmarked, and ten variants for five models. The seven root profiles use the same initial envelope: Vulkan, GPU layers `-1`, Context 4,096, Port 5001, Host 127.0.0.1, browser launch enabled and no explicit thread count. The variants are `CONTROL-CTX3072` and `SPEC-A-CTX6144`, with context size as the intended changed field. The ZIP is a source of candidate profile/matrix inputs, not proof of exact current workstation bytes or qualification. Archive SHA-256: `a87aafb6b13665bdc8fc0a0f7ac4e504cce0e00097c6c77c081d0e7af587399f`.

Keep the two configuration layers distinct for new runs:
1. **Model-load/startup profile:** GGUF path/hash, backend, GPU layers, context, threads, port, host, projector and runtime settings.
2. **Generation/request preset:** temperature, top-p, top-k, penalties and other request-time sampler values.

No screenshot-specific legacy condition is a First-RC blocker. The exact identity and settings of each new matrix run remain mandatory provenance.
### 5.5 Runtime separation

- KoboldCpp is the established GGUF runtime for the original model inventory and the legacy Workbench.
- Qwen3.6 uses its separate RustingStrata route.
- Keep runtime ownership, process identity, model identity and qualification evidence separate.
- Do not migrate inference engines as a first response to architecture problems. Close the common admission, lifecycle, cancellation and no-bypass gaps using the exact supported existing routes first.

---

## 6. RAG and local knowledge architecture

### 6.1 What the user actually wants

The intended RAG experience is not merely a chatbot that searches a few vaguely related chunks. The user wants to select relevant bodies of literature, language/grammar references, technical material or encyclopedic sources; have the system gather and compare the pertinent material; then analyse or edit a chosen chapter/document against that source base. Accuracy, completeness, source attribution and careful uncertainty matter more than speed.

For practical questions, the system should be able to retrieve relevant factual sources, compare them and produce a grounded procedure. It must distinguish retrieved facts, inference and missing information.

### 6.2 Retrieval stages and responsibilities

- **Embedding/retriever:** locate semantically related material. BGE-M3 is the intended multilingual embedding model.
- **Keyword search:** preserve exact retrieval for names, titles, episode IDs, model filenames and technical identifiers.
- **Reranker:** Qwen3-Reranker-4B reorders a candidate set by relevance. It does not prove a claim and does not replace a generator.
- **Evidence analysis:** a model reviews source passages, compares conflicting statements, identifies gaps and labels claims.
- **Synthesis/writing:** a separate stage uses only approved evidence and task instructions.
- **Audit:** a later stage checks source fidelity, coverage, contradictions, citations and unsupported additions.

Use hybrid lexical + semantic retrieval where suitable. Try representative subsets before indexing large corpora. Chunking is token-based where possible; character counts are not token counts. Prior notes suggested a starting point around 1,000 tokens/chunk, 150 token overlap, top-k ~5–6 and batch size 1 on this 16 GB RAM machine. Those are historical starting values, not immutable production settings. Reranker integration requires measured retrieval comparisons.

### 6.3 Library safety and provenance

- Original source library is read-only to the LLM and pipeline.
- Outputs, generated memories, source-normalised text, indexes, vector stores and logs are stored separately.
- Keep source path/name/URL, retrieval date, version, licence/attribution and page/line locators wherever possible.
- Separate verbatim fact, source's interpretation, model interpretation and hypothesis.
- Keep canonical continuity memory separate from reference lore and from raw chat logs.
- Reranking is not verification. A model must not claim a retrieved document proves more than the passage actually supports.

### 6.4 Wikipedia / Kiwix / multilingual material history

Important source correction from the archived chats:

- The user's Wikipedia source was **PlaintextWikipedia maintained by `ffatty`**, not FineWiki. Do not substitute the similarly named dataset.
- `.txt.gz` originals were retained. JDownloader had expanded some archives into large `.txt` duplicates; the user deleted those expanded copies after verifying the `.gz` originals remained intact.
- The final universal converter was reported by the user to work successfully. It discovers PlaintextWikipedia `.txt.gz` files recursively, prefers compressed source, handles later language/project prefixes without a hard-coded language list, keeps source originals untouched, emits separate output and reports, supports resuming/skipping completed work and preserves a disk safety reserve.
- Finnish data was separately supplied as JSON files `data1.json`–`data59.json` and required its own converter route.
- Known language folders in the December 17 handover included English, Finnish, Korean and Punjabi. Do not assume this is the complete present-day language inventory.
- The user has a downloaded Wookieepedia plain-text collection. Do not recommend downloading it again.
- The user wants to avoid a Linux server solely to make Kiwix `.zim` usable. A local article-search/retrieval service remains a desired future capability, but it has not been accepted as an implementation design.
- The user is considering multiple language corpora to fill coverage gaps: German, French, Spanish, Hebrew, Finnish, Chinese/Mandarin, Korean and Punjabi. Do not recommend many multi-GB downloads without prioritising impact, storage and bandwidth.

### 6.5 Open WebUI and AnythingLLM

- Open WebUI is the main preserved local chat/RAG interface. Its user data and settings are protected.
- AnythingLLM was downloaded/considered, but Open WebUI became the main RAG route in the evolving project.
- User expects the frontend to let them select relevant collections/folders or retrieval scopes without copying/editing source material.
- Do not assume that folder sync means a model can process an entire 10–20 GB archive in one prompt. Retrieval must discover relevant entries on demand and preserve coverage limitations.
- The Archive Assistant project described below is a separate lexical archive tool, not a replacement for Open WebUI RAG.

---

## 7. Council, multi-stage pipelines and quality controls

### 7.1 Operating principle

A council should not be a pile of models each answering the same prompt. Give each stage a distinct role and a bounded evidence handoff. Example pattern:

1. Retrieve authoritative source material and current task state.
2. Ask an analytical specialist to identify claims, calculations, alternatives and uncertainties.
3. Extract the required structured output. For DeepSeek, retain its reasoning/report fields in the run evidence where the runtime exposes them, but do not assume its final answer applies its own reasoning correctly.
4. Pass the relevant findings to an independent auditor, who rechecks the source and challenges weak reasoning.
5. Send the approved compact facts and required corrections to the literary/synthesis model.
6. Run a final source-fidelity/state/format audit.
7. Reject or hold non-compliant output rather than handing it downstream as if valid.

Full diagnostic traces/logs can be recorded automatically without asking the model to remember to write a log. Downstream models should receive the relevant conclusions, facts and unresolved items, not unnecessary duplicate reasoning text. Keep the full audit trail outside the model context.

### 7.2 Adaptive resource and token budgets

- A research/world-building task can receive more stages and tokens than a routine factual answer.
- Assign budgets per stage using measured prompt size, output needs, model context, expected role and safety margin.
- Never silently truncate input, reduce `MaxTokens`, weaken safety margins or pass incomplete output onward.
- Distinguish output-budget exhaustion from true context-window exhaustion using prompt tokens, applied output tokens, finish reason and headroom.
- When a stage errors, preserve the last good checkpoint and classify the failure. Do not automatically rerun a possibly duplicated or ambiguous generation.
- A fallback review/recovery council may be used when explicitly defined and permitted. It should diagnose a failure, not quietly change configuration or repeat a generation.

### 7.3 Deterministic controls

Use deterministic code for checks that should not depend on a model's memory: arithmetic, schema validation, word counts, required sections, chronology bounds, state diffs, identifier matching, source hashes and safe path checks. A model can propose or interpret; the deterministic gate validates the contract.

### 7.4 No parallel inference

The project can reason through many sequential stages. It must not run simultaneous model generations on the target host in the first-RC architecture. Avoid hidden runtime parallel slots, silent background queues or separate routes that bypass admission. One generation lane is a host constraint, not an excuse to reduce the number of quality passes.

---

## 8. RPG and long-form interactive-fiction requirements

The Star Wars RPG conversations are the richest historical demonstration of why continuity and user agency matter. The user controls **Dalen**. The model controls the world and NPCs.

### 8.1 Player agency

- Never invent Dalen's dialogue, decisions, movements, thoughts, emotional reactions or next action.
- You may describe the world and what Dalen can perceive; leave the player's response open.
- Do not decide success/failure or consequences before a requested action is made and adjudicated.
- NPCs know only information they have plausibly acquired. Do not make them omniscient or let them recite private facts they do not know.

### 8.2 State that must be tracked

- In-world date/time and chronology.
- Current location, travel, distance and physical continuity.
- Inventory, equipment, items, their status and custody.
- Money, currency type, balances, purchases, who paid and what changed.
- Relationships, trust, promises, affiliations and character development.
- NPC knowledge, rumours, beliefs, suspicions and confirmed facts.
- Objectives, unresolved threads, hidden schemes and causally relevant world events.
- Which information belongs to canon, Legends, a specific adaptation, crossover or custom setting.

Do not hard-code a `credit` tracker for all worlds. Currency and inventory schema must support the setting. One historical example is Dalen paying 9 credits for a meal on Ord Mantell with Mara and Sella; preserve it where that campaign's state requires it, not in unrelated campaigns.

### 8.3 New campaign versus continuation

A new RPG and a saved-session continuation are distinct entry paths:

- **New campaign:** retrieve the relevant setting/franchise material; assemble an initial world-building council with background history, hidden schemes and constraints; challenge and check it; create a baseline state record before the first playable scene.
- **Continuation:** retrieve the saved campaign's exact latest state, chronology, characters, inventory, unresolved threads and relevant source notes. Do not rebuild or overwrite established canon from scratch.

### 8.4 Routine turn and periodic review

A routine turn can use a compact serial council: current state check → scene/world reasoning → prose generation → state extraction/diff → deterministic validation → final response. Roles may include continuity, inventory/finance, NPC/location tracking, lore, scene writing and integrity review.

A larger audit should occur periodically, historically suggested every 20–30 turns, to review compressed history, state, chronology, unresolved threads and contradictions. This is a design requirement to qualify, not a currently accepted implementation.

### 8.5 Benchmark linkage

Use the same logical RPG contract in controlled benchmark mode and persistent interactive mode. The saved session must preserve the exact decisions and events established by the benchmark or prior scenes. Do not build a benchmark-only interpretation of player agency that differs from the live RPG contract.

---

## 9. Personal Information Assistant — future modular product idea

This is a long-term design stream from December 17–20. It is not part of the currently authorized First-RC implementation work and must not be started without a separate PM activation/order.

The user wants a manually started dashboard, typically 2–3 times daily, that gathers and pre-sorts useful information in one session. It should not run continuously or require always-on scraping. Weather, RSS and Reddit are separate modules that can be developed independently but eventually share a modular launcher/dashboard.

### 9.1 Weather module

User's historical requirements:

- Reference location: Napadogan, New Brunswick.
- Sources of interest: ECMWF, GFS, ICON and a Canadian high-resolution model where useful/available.
- Variables: precipitation, pressure (hPa), temperature, cloud coverage and wind, preferably by hour.
- Preferred range: up to 14 days or each model's maximum useful horizon; user understands ICON's range may be shorter.
- Presentation: detailed, clear, ideally at two resolutions, plus analysis of weather systems moving toward the area.
- Refresh: manually launched morning and evening, approximately twice daily.
- Event sensitivity: meaningful storm development/track/intensity changes matter much more than small cloud-percentage changes.
- Preserve each model's native timestep. Interpolating a three-hourly model output into hourly rows does not create hourly forecast information; label interpolated values clearly.

### 9.2 RSS/news module

Historical initial sources: ORF, Spiegel, The Guardian, The New York Times, The Wall Street Journal and CBC. Areas of interest include world politics, German and Canadian politics, economy, technology, fringe/strange topics and entertainment without celebrity gossip. User is open to source suggestions and wants the eventual frontend to allow adding/removing feeds without rewriting the application.

### 9.3 Reddit/community module

Initially named subreddits: `hockey`, `highstrangeness`, `de`, `tja`, `newbrunswickcanada`, `lowendlocalai` and `piracy`, with other suggestions welcome. Value is community material and speed, often including useful comments before traditional RSS/news outlets report an event.

Requirements and examples:

- Per-subreddit interest profiles and specific include/exclude rules.
- For `hockey`, preserve high-value items such as JFresh data sheets/analysis, weekly standings graphics and similarly useful data posts.
- For `highstrangeness`, reject low-value recurring categories such as Bigfoot, giants, generic “I've found the truth” claims and routine videos of stars/objects moving along the horizon. UFO content should be retained only when it is genuinely unusual, with the definition to be developed from examples.
- Initial freshness/engagement rule: post at least 30 minutes old and have at least 2 comments; later filtering should account for duplicates/redundancy and community-specific quality signals.
- Dashboard presentation should resemble a Reddit feed: show selected posts and allow opening the original post/comments on Reddit.
- A manual “filter this kind of content” control is desired, plus per-subreddit configurable rules.
- Reddit API access/terms and alternative communities/platforms were unresolved. Do not assume scraping or API access is permitted or stable. Explore permitted options before implementation.

### 9.4 Modular launcher concept

The launcher should discover available modules from a folder/module structure rather than hard-code every future feature. The launcher itself should present choices; each module/script should decide whether and how it starts KoboldCpp, Open WebUI or another runtime. Do not start KoboldCpp automatically just because the dashboard opens. Future Qwen3.6/RustingStrata and larger MoE experiments make explicit runtime activation important.

---

## 10. Media, archive and fine-tuning ideas (parked unless activated)

### 10.1 Media knowledge library

Historical high-detail targets included Star Wars, Middle-earth, Firefly, MCU, The Simpsons, Futurama, Black Mirror, The Good Place, Fargo, Married… with Children and The X-Files. Canon and adaptations must remain distinct. Wookieepedia plain text is already downloaded; do not recommend acquiring it again. Tolkien written continuity should not be collapsed with film adaptations. Pokémon interest was limited to Generation I / original 151. No broad anime/manga collection was desired.

TVmaze API was considered for structured show/season/episode/cast metadata. The user supplied an early request to build a Windows BAT for downloading selected JSON metadata and subtitles, but that media-acquisition stream is separate from the First-RC task. Retain attribution/licence metadata and use bounded, resumable downloads.

For video understanding, the Qwen3-VL GGUF route should be treated as image/frame analysis, not direct full-video comprehension. A practical historical concept was FFmpeg frame extraction with timestamps and batched visual questions. Keep direct observations separate from interpretation; sparse sampling can miss transient events or continuity changes.

### 10.2 Archive Assistant is a separate project

`Projects/LocalAI_ArchiveAssistant/` is a separate Windows utility, with a v0.4.2 snapshot documented on December 22, 2026. It is not yet integrated into the main LocalAI launcher. Its data flow is local file/archive extraction → bounded text chunks → SQLite FTS5 lexical index → evidence excerpts/provenance → call to an already-running OpenAI-compatible local model → Markdown answer and JSONL provenance.

Important limits:

- It does not provide BGE-M3 embeddings, dense vectors, hybrid RRF or Qwen reranking; it uses lexical FTS5.
- It assumes the desired model is manually running in KoboldCpp, default endpoint `http://127.0.0.1:5001/v1`; it must not silently start, stop, unload or switch models.
- It does not replace Open WebUI or the main RAG system.
- Its archive parsing and deterministic exact-ID export should remain separate until interfaces and permissions are reviewed.
- Do not copy or integrate the code into `C:\LocalAI` without a separate PM order and interface review.

Useful current repo documents: [`HANDOFF_FOR_LOCALAI_MAIN_CHAT.md`](../LocalAI_ArchiveAssistant/HANDOFF_FOR_LOCALAI_MAIN_CHAT.md), [`MODULE_ROADMAP.md`](../LocalAI_ArchiveAssistant/MODULE_ROADMAP.md), [`MODEL_DEPENDENCIES.md`](../LocalAI_ArchiveAssistant/MODEL_DEPENDENCIES.md).

### 10.3 Fine-tuning / LoRA

The user has considered preparing approximately 400–450 carefully curated examples, potentially for SFT plus preference-style positive/rejected pairs. A separate model/adapter approach may be preferable to repeatedly training the base model. This remains research/backlog, not an authorized target training task.

Do not assume RX 6600M `gfx1032` training support because a package lists “RDNA2” or a nearby GPU. Official support, package availability, inference, forward/backward, and successful LoRA/QLoRA training are different evidence levels. The old conversation highlighted 8 GB VRAM/16 GB RAM as severe constraints and treated TheRock/ROCm/BitsAndBytes changes as promising but not a guarantee. Recheck current primary sources and exact build when the user activates this topic. Vulkan inference support is not equivalent to PyTorch training support.

---

## 11. Benchmarking and qualification

### 11.1 Benchmark philosophy

Benchmark the actual target machine, exact model files, exact runtime versions, prompt templates, sampler settings, context/output budgets and workflow. Do not substitute desktop GPU benchmarks, a different quantisation, a different KoboldCpp build or a neighbouring model family.

Semantic quality matters. “It loads”, “the API responds”, “the model stops cleanly” and “the answer is good” are separate gates. Keep technical runtime smoke, deterministic correctness, semantic evaluation and user acceptance distinct.

### 11.2 Kestrel Shelf benchmark

The Kestrel Shelf scenario is a closed investigative RPG benchmark with strict chronology, arithmetic, evidence-quality, NPC-knowledge and player-agency requirements. It tests whether the system can produce a believable 450–700 word scene and a 300–500 word audit without solving the mystery, inventing evidence, assigning the player's actions or turning correlation into proof.

It includes uncertainty in water readings, nominal pump flow, access sensors, witness timing, uncalibrated conductivity and illness reports. The goal is disciplined reasoning and believable prose, not a dramatic solution.

Historical successful/partial councils included DeepSeek reasoning extraction → Ornith review → Stheno literary edit → Phi contradiction/source-fidelity audit, and later Gemma adjudication or Nemotron/Phi narrow specialist variants. Some failures were due to output truncation, schema/contract validation or other deterministic pipeline failures. Preserve those failure records; do not reduce them to “model is bad”.

### 11.3 Campaign and benchmark preservation

- A prepared **72-job campaign** is protected. Do not alter, clear, rerun, queue, or release it without a dedicated PM order.
- Run a small pilot before any newly proposed long benchmark batch.
- Keep exact job IDs, RunIds, prompt hashes, model/runtime identities and sampler settings together.
- User has preferred one-click queue construction over manually selecting hundreds of model/preset combinations, but any new queue behavior requires its own scoped authorization.
- Keep diagnostic logs and review packets outside the read-only RAG source library. The user previously preferred benchmark results as structured documentation for controller retrieval rather than ingesting bulky raw outputs into the reference library.

---

## 12. First-RC architecture and governance snapshot (2026-12-28)

This is the latest controlling First-RC direction in the PM decisions recorded through December 28. It supersedes earlier architecture proposals where inconsistent.

### 12.1 Core architecture principles

- **Generation Gateway / HGC:** one authoritative admission boundary for supported generation routes, request identity, eligibility, dispatch, outcome and retry reconciliation.
- **Broker / P6-B:** one owner for process/job control and exact process identity/lifecycle where process ownership is used.
- **HGC / P6-A:** generation admission and outcome owner; not a second process owner.
- **One host-wide generation lane:** Busy is fail-fast; no hidden queue, no direct route that bypasses admission, and no parallel model generations.
- **Serial council stages are allowed:** high-quality work may hand off many times, with every stage recorded and correlated. An ambiguous handoff must not be blindly resent.
- **Distinct cancellation states:** `CancelRequested`, `CancelPending`, `CancelConfirmed` and `OutcomeUnknown` are not interchangeable. Request cancel, model unload and server/runtime stop are separate operations.
- **Fail closed:** if exact ownership, terminal outcome, cancellation, no-bypass or resource state cannot be proven, keep the host blocked rather than assuming it is safe.
- **Stability over warm residency:** passive VRAM/RAM residency can remain until reboot if demonstrably stable. An orphaned active process or one holding GPU/driver/CPU resources must be treated as a stability risk.

### 12.2 Product generation routes

First-RC intended supported routes include AI Assistant chat, fixed workflows, bounded RPG and a conversational quality pack through the same Gateway/HGC. Technical CLI benchmark work uses HGC/P6-B/Broker. Direct LocalAI inference is not supported in protected mode unless proven HGC-mediated.

Open WebUI is preserved as a user interface and its data protected. The presence of Open WebUI does not authorize a direct port bypass of the Gateway. The legacy Single Model Launcher remains KoboldCpp-only and must either use Gateway/HGC or be unavailable in protected mode. Qwen3.6/Qwen4 are kept on their separately qualified RustingStrata routes; they are not added to the legacy Workbench.

### 12.3 No-bypass direction

A candidate enforcement design combines WFP ALE app/user filtering, loopback binding and an authenticated Gateway runtime. This must be proven on the exact target Windows build before protected-mode readiness is claimed. A signed policy metadata file alone is not enough; underlying positive/negative evidence must be resolved and its actual bytes re-hashed against immutable evidence locators. Missing, stale, substituted, truncated or unverifiable evidence must fail closed. No new trust principal/service, ACL/key provisioning or target enforcement operation is implicitly authorized.

### 12.4 Broker/HGC recovery boundary

The accepted first-RC recovery boundary is same-live-HGC exact observer-handle transfer. No cold HGC restart followed by PID-only reopen, no scanning for replacement processes and no guessed ownership. If the exact live observer handle/evidence cannot be transferred or state is ambiguous, stop and remain blocked. No Guardian, Session0 service or persistent signing service was selected in this first-RC baseline.

### 12.5 Architecture and implementation records

- PM Decision 31 accepted the reconciled first-RC architecture as the **implementation baseline**, not as a release or target qualification: [Issue #5 comment 8158558491](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8158558491).
- FRC-IMPL-001 authorized a single First-RC Implementation workstream for source implementation, disposable CI and offline artifact preparation, with one accountable integration owner: [comment 8158574916](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8158574916).
- PM Decision 32 froze broad PR #26 expansion and split package correction, Gateway evidence integrity, PipelineRunner integration and workstation qualification into separate work items: [comment 8160472701](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8160472701).
- FRC-IMPL-002 authorized only a one-file workflow correction for the six-file offline package: [comment 8160477946](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8160477946).
- The department's delivery report is [comment 8161087661](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161087661).
- PM Decision 33 accepted the narrow packaging correction and PR-event artifact, while PR #27 remained draft/unmerged: [comment 8161186536](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161186536).
- PM Decision 34 accepted the Stage 0 inventory as an observation set only, kept readiness `SETUP REQUIRED / NOT QUALIFIED`, and prohibited further workstation operations: [comment 8161365181](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161365181).
- PM Decision 35 reconciled all ten required Stage 0 hash observations against exact source/runtime identities. Nine source/config files match the intended PR16/PR26 bytes after Windows CRLF conversion; the KoboldCpp executable hash and 91,750,726-byte size match the official upstream v1.126.2 `koboldcpp-nocuda.exe` asset. PM35 keeps the complete Kobold model/profile/template/preset qualification envelope unresolved: [comment 8162909007](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8162909007).
- PM Decision 36 retires the old December 20/28 standalone screenshot settings and one-off comparison as First-RC qualification inputs. Their unknown model/RunId need not be recovered; the generated benchmark matrix is the new qualification source: [comment 8163619738](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8163619738).
- FRC-IMPL-003 separately authorizes source/CI work to replace metadata-only Gateway no-bypass validation with signed evidence locators and actual evidence-byte SHA-256/length recomputation, signer-chain/revocation/expiry checks and fail-closed tests: [comment 8162909659](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8162909659). The resulting PR #29 is open/draft and not yet accepted.
- PM supplemental reconciliation of the user's Qwen path, RustingStrata history and Kobold settings: [comment 8161548166](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8161548166).

### 12.6 Exact protected PR chain and current implementation status

Current canonical `main` was rechecked as `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765` on December 28.

| PR | Exact relevant identity | Status / meaning |
|---|---|---|
| #16 | `83e9dcbe8155a8b91d1af60bc308428c88c38c61` | Historical implementation/source snapshot, open/unmerged. Not proof of target installation. |
| #18 | `e77ed09c…` | Protected architecture predecessor. |
| #20 | `7a9894bb…` | Protected architecture predecessor. |
| #22 | `eebf64f5…` | Protected architecture predecessor. |
| #23 | `28bd1d91a58225051c0d7de80ea59d93f81a8351` | Reconciled first-RC architecture proposal, open/draft/unmerged. |
| #25 | `5d0d73bfb3bfe2e21730003a188cbc61a4b57848` | One-file ADR retry-gate correction, open/draft/unmerged; documentary retry residual closed by QC-012/PM30. |
| #26 | `2274c5906a6f2b9a7bb4f83d54fb7296d2803375` | Frozen, open/draft/unmerged Stage 0 plus HGC/Gateway source proposal. PM32 did not accept the broad implementation batch. |
| #27 | `ddfcfa8aa095caec1c5ea356f260381a2c73de36` | Six-file package correction only, open/draft/unmerged; narrow FRC-IMPL-002 deliverable accepted by PM33. |
| #28 | `e01b951f5f66970e8c752307226b07488e507be9` | General onboarding and PM State refresh, documentation-only; user authorized the resulting review/merge. |
| #29 | `28dead214693e4c0adade6662e49fef3f0b7d0c0` | FRC-IMPL-003 Gateway evidence-integrity source/CI proposal, open/draft; exact-head Windows CI #52381019776 PASS (40 evidence assertions); implementation handoff and PM review pending. |

PR #27 is stacked on PR #26, not on `main`. Do not merge, rebase, force-push or repin protected predecessors under a generic onboarding instruction. Verify the current relationship before a new order.

### 12.7 Stage 0 findings

- Exact report: `FirstRC_Preflight_20261228_200935_908`, accepted under PM Decision 34 as a read-only observation set.
- Report counts: 1 verified, 3 missing, 11 unverified, 1 not-applicable overall. Of these, 1 required entry was missing at the checked path, 10 required entries unverified, 2 optional entries missing and 1 optional sidecar not applicable.
- The required Qwen3.6 GGUF was not found at the allowlisted direct child path; the later user-provided nested path is recorded above.
- RustingStrata v1.8.9 executable hash matched its pin; the user confirms it had previously worked, but that history is not broader First-RC qualification.
- PM35 reconciled all ten required unverified entries: nine files match the pinned PR16/PR26 source bytes exactly after the documented LF-to-CRLF conversion; the installed 91,750,726-byte KoboldCpp executable matches the official upstream v1.126.2 asset SHA-256. These are not unresolved hash mismatches.
- The KoboldCpp expected-state/profile identity remains absent from the Stage 0 report. PM Decision 36 removes the requirement to reconstruct the historical standalone screenshot envelope. New generated benchmark cells must instead bind exact GGUF/runtime/startup-profile/generation-preset/scenario and context/output identities.
- The collector reported no workspace changes, runtime launches, API probes, inference, process control, firewall/ACL/CNG/TPM/power changes, Open WebUI data access, external RAG access or campaign/config changes.

### 12.8 Current PM next action and stop conditions

PM35 completed source-side reconciliation of all ten required Stage 0 hash observations. PM36 supersedes PM35's historical Kobold screenshot recovery gate. The unidentified model/RunId behind old standalone screenshots does not need to be recovered; those settings and one-off comparisons are retired from First-RC qualification.

The latest FRC-IMPL-003 candidate is [PR #29](https://github.com/ianbencher-hash/localai/pull/29), head `28dead214693e4c0adade6662e49fef3f0b7d0c0`, based on frozen PR26 head `2274c5906a6f2b9a7bb4f83d54fb7296d2803375`. Exact-head Windows PowerShell 5.1 run [#52381019776](https://github.com/ianbencher-hash/localai/actions/runs/52381019776) passed: 48 Stage 0, 46 HGC/Gateway, 7 route-policy and 40 Gateway evidence-integrity assertions. The evidence test uses a deterministic signer/chain test seam; production code retains the real Authenticode/X.509 offline-revocation check. Implementation handoff and PM review are still pending; this is not target WFP evidence or release qualification.

The PR #29 workflow's inherited packaging step reports a four-file kit. Do not treat that as the accepted offline package. The canonical six-file package artifact remains PR #27's accepted pull_request artifact #18079755668 from run #52363784488.

After the Gateway evidence contract is accepted, dispatch the separate PipelineRunner/HGC/P6-B/Broker integration. Its scope should include generated benchmark-matrix construction, exact per-run provenance, serial execution, durable checkpoints, controlled recovery and semantic analysis.

The user's intended large overnight matrix is compatible with the architecture: hundreds of jobs are acceptable where quality requires them, but execution remains serial through the protected HGC/Broker route. The canonical main-branch legacy standalone queue currently contains 60 completed jobs (37 Completed, 23 CompletedWithWarnings). The December 23 80-job nightly revision remains a draft/specification, not an installed or preflighted queue. Preserve the separately prepared 72-job campaign without modification. Do not equate the legacy standalone benchmark runner with an already qualified protected first-RC route.

The user-supplied 17-profile ZIP is candidate seed material only: seven unbenchmarked startup profiles and ten context variants. Each new matrix run still requires exact model/GGUF, runtime, startup profile, sampler/preset, scenario and context/output provenance.

No new target operation is authorized by PM36. No WFP enforcement test, runtime launch, model/profile/config modification, workstation scan, campaign reset, protected PR merge/release or 72-hour acceptance demo is authorized by this policy update. The 72-hour clock has not started.
---

## 13. Related workstreams and what not to confuse

The repository contains several related but separate lines of work:

- **Main LocalAI runtime and first-RC architecture:** current PM-controlled project described in §§11–12.
- **Legacy Standalone Model Benchmark Workbench:** model-centred KoboldCpp tool; preserve it and its prior model/preset evidence. It is not Qwen3.6/Qwen4's home.
- **Benchmark Campaigns / Execution Campaign:** formal queue/campaign and evidence pipeline; preserve exact campaign state.
- **Qwen3.6 / RustingStrata:** separate runtime route with its own pinned binary/model, lifecycle and semantic gates.
- **Qwen4 / RustingStrata:** a separate later route, not automatically integrated with first-RC or the legacy Workbench.
- **Archive Assistant v0.4.2:** standalone lexical file/archive assistant; no main-launcher integration yet.
- **Personal Information Assistant:** weather/RSS/Reddit concept; backlog/future design, not commissioned.
- **Media collection and subtitles:** separate data-acquisition workstream.
- **Fine-tuning / LoRA:** research/backlog only.

Do not bundle these into one large change or assume a milestone in one workstream authorizes another.

---

## 14. Department model, parallelism and ownership

The project uses compartmentalised roles because different work types need different evidence standards. The user retains final authority.

- **Project Manager (PM):** owns scope, priority, exact orders, authorization, acceptance, stop/go decisions and conflict resolution.
- **Design:** requirements, user workflow, architecture alternatives and trade-offs. Does not silently turn a concept into implementation permission.
- **Engineering:** source changes, adapters, CI and test evidence within exact authorized scope.
- **QC:** independent exact-pin inspection and test assessment. Does not implement the same changes it is meant to review.
- **Order Manager (OM):** coordinates orders, receipts and handoffs; does not expand technical authority.
- **Executioner / Implementation Department:** performs only the named implementation work package and stops at its review gate.
- **Benchmark Reviewer:** assesses exact run evidence, semantic quality and qualification; does not modify the target queue or promote presets without an order.
- **Continuity / PM support:** preserves project state and reconciles history; it is not an alternate authority.

### Parallel work policy

- Shared contracts and integration branches have **one accountable integration owner**.
- Do not hire multiple departments to edit the same HGC/Gateway/Broker contract concurrently.
- Independent work packages may run in parallel only when PM explicitly authorizes them, their source/deliverables do not overlap, and each has a clear evidence handoff.
- If tasks are sequentially dependent, do them sequentially. Do not start Gateway and PipelineRunner in parallel when PipelineRunner depends on an accepted Gateway contract.
- A department's receipt confirms understanding of the order; it does not grant new authority.
- A successful CI run or an implementation department's “complete” statement is not PM acceptance.

### Bounded-stage handoff

Every department should receive its own task-specific Option C block and source pins. It is usable for new hires and should be placed at the very end of handoffs.

---

## 15. Required reporting and Option C template

Reports should be concise but contain enough evidence for an independent PM/QC review. Prefer 10–15 lines for routine handoffs, with longer evidence attachments when necessary.

Use these exact fields:

```text
Option C handoff
- Next action:
- Authority:
- Handoff evidence:
- Exact source:
- Artifact pins:
- Prior review:
- Deliverable:
- Preserve:
- Control:
- Owner:
```

Rules:

- Name exact issue/PR/comment/commit/run/report IDs, not only branch nicknames or short descriptions.
- Use full SHAs for hard gates. If a shortened SHA is shown for readability, include the full SHA somewhere in the handoff.
- State what the next owner may do and when to stop.
- List prohibited actions explicitly. “Do the next step” is not permission to change target settings, run a model or merge a PR.
- Identify whether an artifact is accepted, merely delivered, unverified or still awaiting PM review.

---

## 16. Standard engineering safety and quality rules

- Make changes in a narrow branch and keep one clear PR per bounded deliverable.
- Preserve protected predecessor branches and exact source hashes. No force-push/rebase/merge without exact authorization.
- Prefer disposable CI workspaces for installers and source tests. Never use the target machine as the first place to discover a parser or installer error.
- Test under Windows PowerShell 5.1 when that is the target runtime, even if the test runner itself is newer.
- Installers should be preflighted, idempotent, backed up, atomic where possible, and roll back failed modifications. Report every changed destination and before/after identity.
- Use path containment, allowlists and strict manifest validation. Avoid broad wildcard cleanup or process-name-wide termination.
- Use exact executable/model/profile identity and immutable file hashes. No “nearest matching model” substitutions.
- Preserve logs and intermediate checkpoints. Do not erase failed runs because they are inconvenient.
- A pipeline must not hand truncated, malformed, empty or contract-failing output to the next stage.
- Do not silently reduce token budgets, remove checks or change sampler/model parameters to force a pass.
- Do not treat a signed metadata file as proof of the underlying evidence. Resolve immutable evidence files and re-hash their bytes.
- No WFP/firewall/ACL/CNG/TPM/service/signing-principal provisioning or other target security change without a separate exact order.
- No automatic background work or promise of future completion; complete the authorized work in the present scope and report honestly.


### 16.1 System-first defect analysis, correction and test coverage

**Required method: understand the whole affected path before editing the local symptom.** Do not begin by changing the first failing line and repeatedly rerunning a narrow test until it passes. A locally green test can still leave the same contract broken through another entry point, recovery route or downstream consumer.

Before making a correction:

1. **State the invariant or contract.** Describe the behavior that must always hold, the authoritative source of truth, the identity fields and ordering rules involved, and the observable consequence when the contract is violated.
2. **Map the complete lifecycle.** Identify every producer, writer, reader, validator, caller, entry point and downstream consumer of the affected data or state. Trace normal, explicit, automatic, historical, retry, recovery, cancellation, failure and cleanup routes where applicable. Include the transitions and side effects that can follow validation, such as persistence, metadata advancement, finalization, resource release or ownership transfer.
3. **Find the shared boundary.** Determine where the invariant can be enforced once for all relevant paths. Search call sites and alternate routes; do not assume the most obvious function is the only consumer. When several routes independently validate the same contract, assess whether they should call one shared validator. Keep genuine route-specific differences explicit and documented.
4. **Separate root cause from symptom.** Determine whether the failure is in production logic, a caller/fixture contract, test harness, persistence evidence or workflow. Preserve the first useful exception, log and state snapshot. Do not hide a diagnostic and then make speculative edits around the line where the failure surfaced.
5. **Bound the correction after the analysis.** A system-wide trace does not authorize a system-wide rewrite. Change the smallest coherent set of shared production boundaries and tests that closes the identified invariant across all affected paths. Do not touch unrelated modules.

**Test coverage must follow the path map, not the number of assertions.**

- Build a route matrix from the lifecycle map. Exercise every affected entry point and distinct execution mode, including active versus historical state where relevant.
- Include positive controls that prove valid exact-match behavior and negative cases for each materially different invalid condition, including missing, mismatched, duplicate, contradictory, stale or out-of-order evidence as applicable.
- Invoke the real public/call-site path in regression tests, not only the shared helper in isolation. A helper test does not prove every caller uses it correctly.
- Assert both the immediate result and the protected state invariants: what must remain unresolved, unchanged, unreleased or unmodified after rejection. Include preservation of newer/current state when processing older or historical work.
- Retain regression tests for previously closed bypasses and neighboring paths. Do not replace them with a happy-path test or count repeated variations of one route as coverage of another.
- Use the smallest test set that distinguishes the real failure modes. More repetitions of the same narrow fixture do not substitute for cross-path coverage; assertion count is not a proxy for system coverage.

Every implementation handoff should state the invariant, authoritative evidence, routes/call sites traced, shared enforcement boundary, route-specific exceptions, test-to-route mapping, state-preservation assertions and any explicitly untested path. Engineering and PM reviews should challenge the completeness of that map before approving a line-level fix or accepting its tests.

This rule is a diagnostic and review discipline, not permission to expand scope, alter protected state or skip the project's separate source, CI, package, QC and Owner-authorization gates.

---

## 17. Open context questions to preserve (do not guess)

These are known unknowns from the December 28 handoff and should be asked only when the next task actually depends on them:

1. **Kobold startup profile baseline:** the standalone application and LocalAI-managed startup have behaved differently. The LocalAI `Config\ModelProfiles\KoboldCpp` JSONs may exist locally, but the Stage 0 report did not establish the accepted exact baseline. Existing local files or a user-provided screenshot can help reconstruct it. Do not regenerate or scan for them without authorization.
2. **Jinja experiment:** standard startup has Jinja off. It was manually enabled for a test on December 20; exact test model and purpose are unknown. Do not assume the model from sampler settings.
3. **Qwen3.6 local bytes:** user provided the nested file path; Stage 0 did not hash that nested path. Do not call it independently verified until a separately authorized exact check occurs.
4. **Ten unverified Stage 0 hashes:** source-side reconciliation is the current PM task. Do not relabel them missing or corrupt.
5. **Gateway evidence artefacts:** current PR #26 source checks policy metadata and hash syntax but the separate evidence-integrity work needs immutable locators and actual evidence-byte hash recomputation. It is not yet accepted/qualified.
6. **PipelineRunner integration:** there is no committed integration in PR #26. A previous local attempt was reported by the department but not delivered as a reviewable commit. If needed, ask the implementer for exact preserved `git status`/`git diff` evidence; do not silently recommit an unknown worktree.
7. **Standalone Archive Assistant:** it is a separate project. Integration is unapproved.
8. **Personal Information Assistant, fine-tuning and media acquisition:** design/backlog only unless a new order says otherwise.

---

## 18. Source map

### Live control sources
### Current Option C control threads — 2027-01-01

- [Issue #45 — Qwen3.6 abandoned interactive lease recovery](https://github.com/ianbencher-hash/localai/issues/45): current candidate `5b6ce0e86ed4d48c29e554a76628de29e0568cff`; Engineering PASS #8281347354; PM formal preflight PASS #8281456816. This is static review only; PowerShell parsing/tests are unexecuted and no CI/tag/package authority exists.
- [Issue #40 — shared RPG core and baseline workflow](https://github.com/ianbencher-hash/localai/issues/40): current candidate `7f83d74660c5cf3e009fdbc4884d84e649da83b1`; workflow-only child with Engineering PASS #8281439417; PM formal preflight is the next gate.
- These issues are independent. Always read the current PM handover in `PM_STATE.md` and re-fetch the controlling issue comments and exact refs before acting.


- [Canonical repository](https://github.com/ianbencher-hash/localai)
- [`PM_STATE.md`](PM_STATE.md)
- [Issue #5 — PM orders and decisions](https://github.com/ianbencher-hash/localai/issues/5)
- [PR #23 — First-RC architecture proposal](https://github.com/ianbencher-hash/localai/pull/23)
- [PR #25 — ADR retry-gate correction](https://github.com/ianbencher-hash/localai/pull/25)
- [PR #26 — Stage 0 / HGC-Gateway source proposal, frozen](https://github.com/ianbencher-hash/localai/pull/26)
- [PR #27 — six-file packaging correction, accepted narrowly but unmerged](https://github.com/ianbencher-hash/localai/pull/27)
- [PR #16 — pinned historical source snapshot](https://github.com/ianbencher-hash/localai/pull/16)

### Historical setup / workflow sources

- [`GENERATION_PROFILES_v0.3.1.txt`](https://github.com/ianbencher-hash/localai/blob/main/LocalAI/Documentation/GENERATION_PROFILES_v0.3.1.txt)
- [`GENERATION_PRESETS_AND_PIPELINES_v0.3.0.txt`](https://github.com/ianbencher-hash/localai/blob/main/LocalAI/Documentation/GENERATION_PRESETS_AND_PIPELINES_v0.3.0.txt)
- [`LocalAI_ArchiveAssistant` handoff](../LocalAI_ArchiveAssistant/HANDOFF_FOR_LOCALAI_MAIN_CHAT.md)
- [`LocalAI_ArchiveAssistant` roadmap](../LocalAI_ArchiveAssistant/MODULE_ROADMAP.md)

### Historical archive date range

The 17 exported conversations cover December 12–20, 2026. The raw uploaded archives were reviewed to extract durable requirements and decisions; the private raw transcripts and user-specific screenshots are not copied into the repository by this onboarding document. Consult the source archive if exact historical dialogue or an omitted detail becomes necessary.

---

## 19. Starter instruction for a new hire

Copy this into the new department's task prompt and append its specific Option C assignment:

> You are joining the LocalAI project. Read `GENERAL_NEW_HIRE_ONBOARDING.md`, the live `PM_STATE.md`, and the latest controlling comments on Issue #5 plus the active Option C issue threads (currently Issues #40 and #45) before acting. Re-fetch the live `main` SHA and every exact branch/PR/source pin in your assignment. Treat this onboarding as context, not authorization. Work only within the exact named scope, with one accountable owner and a bounded deliverable. Do not infer permission for target-machine operations, runtime/model changes, RAG access, campaign/queue changes, merge or release. Clearly distinguish verified, user-reported, documented, inferred, unknown, implemented-not-target-verified, accepted and deferred states. If important historical context is absent, ask the user a focused question instead of guessing. Preserve protected resources, produce exact evidence and Option C handoff, then stop at the stated review gate.

---


## 20. PM continuity addendum — 2027-01-01

This guide is the durable project/onboarding context. For the live PM execution queue, exact pins, authorizations and handoff decisions, `Projects/LocalAI_MainProject/PM_STATE.md` is the canonical PM-to-PM handover and must be read first.

Current issue-track snapshot:
- **Issue #40:** current source head and required child parent `7f83d74660c5cf3e009fdbc4884d84e649da83b1`; CI tag -05 / run #53142943055 failed in the cross-mode suite after parser, metadata, pipeline JSON and chat/persistence PASS. Diagnosis #8281931795 classifies the direct fixture as a mismatch against ordered-dictionary replay records, and identifies a connected duplicate-ThreadId update edge. PM accepted and authorized the bounded two-file correction in #8282153844. Active paths: `RpgCampaignCore.ps1` and `Test-LocalAIRpgCrossMode.ps1`. No CI rerun/tag/package/artifact/QC authority.
- **Issue #45:** exact source `5b6ce0e86ed4d48c29e554a76628de29e0568cff`; tag -22 / run #53142839517 failed in chat/persistence due Busy/Free identity fields being consumed as mandatory. Diagnosis #8282039088 confirms the caller/display contract defect and recommends a three-file correction boundary. PM accepted and queued it second in #8282158082. No edits or implementation authority until Issue #40 clears Engineering review and PM exact-head preflight.
- **Implementation capacity:** one Implementation owner only. Issue #40 is the sole active Implementation assignment; Issue #45 is queued and must not be run in parallel. The next PM should preserve this sequencing and not create a second Implementation instance.
- Both failed tags/runs are immutable evidence. Neither produced a package, receipt, artifact or QC candidate. Keep #40 and #45 as separate governance tracks.

For the full reconstruction, use the linked history map in `PM_STATE.md`. Particularly important: Issue #45 #8274687615 (original recovery invariant/scope), #8280689045 (failed run #53136094093 audit), #8280930554 (prior test-only correction order), #8281347354 (Engineering PASS), #8281456816 (preflight), #8281777096 (failed run #53142839517 audit), #8282039088 (full caller/result diagnosis), and #8282158082 (PM acceptance and queueing); Issue #40 #8280790206 (source/test correction order), #8281089681 (workflow guard count correction), #8281367241 (workflow child), #8281439417 (Engineering PASS), #8281784273 (failed run #53142943055 audit), #8281931795 (test-fixture/projection/duplicate-ID diagnosis), and #8282153844 (active bounded correction order).

Option C remains mandatory: bounded Implementation → independent exact-SHA Engineering review → fresh PM preflight → separate CI/package authorization → PM artifact audit → independent QC → separately authorized target work. Static inspection, Windows PowerShell 5.1 parsing/tests, CI/package qualification and target validation must never be conflated. Preserve failed run/tag evidence and do not initiate target/runtime, campaign, RAG or benchmark actions without the applicable explicit order.

**End of document.**

---

## 20. PM continuity addendum — 2027-01-01 (Issues #40 and #45)

This addendum records the current narrow RPG correction queue. It does not replace the project-wide mission, architecture, hardware, model, RAG, benchmark, RPG or safety requirements above. It is a handover aid, not an authorization. The live `PM_STATE.md` and latest controlling GitHub comments remain authoritative.

### Queue ownership and Option C

There is one Implementation owner, not parallel issue-specific owners. Issue #40 remains active first; Engineering PASS is recorded, but PM preflight is CHANGES REQUIRED due the stale 10-commit workflow guard. A workflow-only child is authorized to require 13 commits. Issue #45 is queued second. Do not interleave the assignments.

### Issue #40 current exact state

- Branch: `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`.
- Source/test candidate: `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`.
- Required source/test order parent: `7f83d74660c5cf3e009fdbc4884d84e649da83b1`.
- Functional commit: `f3a022414a587ade2bb22d9e03bf6384bd1b8d0e`; cleanup child/final candidate: `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`.
- PM accepted the two-commit history deviation for review only in #8282544052.
- Engineering PASS, exact SHA, static source/test review only: [#8282679957](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282679957). No PowerShell host or tests were available; execution remains unverified.
- Fresh PM preflight: [#8282756195](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8282756195), **CHANGES REQUIRED**.
- Verified direct comparison from order parent: 2 ahead / 0 behind across exactly `RpgCampaignCore.ps1` and `Test-LocalAIRpgCrossMode.ps1`. Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16`: 12 ahead / 0 behind, exact original nine-path set.
- Accepted baseline branch remains `baseline-qwen-chat-rpg-2026-12-29` at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`. All seven protected Qwen payload blobs match the cumulative ancestor.
- Workflow currently still requires 10 commits. Its prior guard-parent `7f83d74660c5cf3e009fdbc4884d84e649da83b1` was 10 ahead; the current candidate is 12 ahead. One new workflow child will become commit 13.
- **Current correction order:** same branch, exact parent `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`, only `.github/workflows/test-baseline-qwen-chat-rpg.yml`; update shared-core tag guard 10 → 13 and diagnostic ten-commit → thirteen-commit. Preserve expected ancestor, zero-behind requirement, exact nine-path allowlist, accepted baseline pin, protected-payload checks, PM101 package-only path, triggers and all parser/test/package steps.
- After delivery: new Engineering review of the workflow child, then fresh PM preflight. No CI, tag, package, artifact, QC, merge, release or target action is authorized. Remote tag `-06` absent; local state unknown. Tag `-05` and run #53142943055 remain immutable.

### Issue #45 queued state

- Exact reviewed source from the failed prior attempt: `5b6ce0e86ed4d48c29e554a76628de29e0568cff`.
- Failed immutable tag: `v0.1.6-pm-ci-20270101-22`; failed run #53142839517.
- Accepted diagnosis: [Issue #45 comment #8282039088](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282039088).
- PM acceptance and sequencing: [Issue #45 comment #8282158082](https://github.com/ianbencher-hash/localai/issues/45#issuecomment-8282158082).

The confirmed defect is in consumers of sparse Busy/Free recovery result shapes. Busy must not read active lease identity without the mutex or invent identity. Free has no prior lease identity and must retain the existing mutex-reacquiring stale-request classifier. Display and acknowledgement UI must branch safely before dereferencing optional identity fields. Preserve the eight-field lease identity fence and Phase A/Phase B/no-retry/archive/campaign-finalization invariants.

Reserved future correction paths, not yet authorized:
1. `LocalAI/Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1`
2. `Tests/Baseline/Test-Qwen36ChatPersistence.ps1`
3. `Tests/Baseline/Test-Qwen36RpgCampaign.ps1`

Do not start #45 until #40 has passed Engineering review and fresh PM exact-head preflight. A diagnosis or reserved scope is not implementation authority.

### History map for continuity chats

For #40, reconstruct in this order: #8280790206 (initial correction order); #8281089681 (workflow count guard correction); #8281367241 (workflow implementation); #8281439417 (Engineering PASS); #8281582627 (PM preflight); #8281784273 (failed CI audit); #8281931795 (diagnosis); #8282153844 (source correction order); #8282408586 (implementation handoff); #8282544052 (PM disposition and Engineering handoff).

For #45, read #8281777096 (failed CI audit and diagnosis commission), #8282039088 (complete result/caller diagnosis), and #8282158082 (PM acceptance and sequential queue decision).

For the full historical operating mandate, the non-main branch `pm/new-hire-onboarding-2026-12-28` is the original onboarding source. The older `LOCALAI_SHARED_CHAT_CONTEXT.md` provides machine/model/RAG/thermal and prior-work background but is not a live source of authorization. Always reconcile it with current PM State and user decisions.


## 21. Issue #40 workflow correction handoff — 2027-01-01

This is the latest continuity addendum. Read the live `Projects/LocalAI_MainProject/PM_STATE.md` and current Issue #40 comments before acting; this addendum is context, not authorization.

### Queue and exact state

- Issue #40 remains the sole active workstream; its bounded Implementation, independent Engineering review and fresh PM exact-head preflight gates are complete. Issue #45 remains queued second and inactive. Keep one Implementation owner and do not start #45 while #40 is at its separate CI/package, artifact-audit and QC gates.
- Branch: `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`.
- The source/test correction at `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba` received Engineering static PASS in #8282679957. The earlier PM preflight #8282756195 found the shared-core workflow guard stale (expected 10, candidate 12) and authorized one workflow-only child requiring 13.
- The workflow correction is delivered at exact head `d38aefbe25716c4acb172a887685671038ae4e20`, with sole parent `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`.
- Direct compare: 1 ahead / 0 behind / 1 commit, exactly `.github/workflows/test-baseline-qwen-chat-rpg.yml` (+2 / -2). The complete diff contains only the shared-core `ahead_by` expectation 10 → 13 and its diagnostic ten-commit → thirteen-commit substitution.
- Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16`: 13 ahead / 0 behind, exactly the unchanged nine-path allowlist. All seven protected Qwen payload blobs match the cumulative ancestor; accepted baseline branch `baseline-qwen-chat-rpg-2026-12-29` remains at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- Exact-SHA Actions query returned zero runs; combined commit status has no checks. Remote tag `rpg-shared-core-pm-ci-20270101-06` is absent; local tag state remains unknown. Failed tag `-05` / run #53142943055 is immutable.

### Current gate and authority

Independent Engineering review returned PASS for exact SHA `d38aefbe25716c4acb172a887685671038ae4e20` in Issue #40 comment [#8283324448](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283324448). Fresh PM formal exact-head preflight returned PASS in [#8283473646](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283473646).

PM independently reconfirmed the live branch head and raw sole parent `df2b1ebe10d62e8674ebc9ff50e58b25bca94fba`; direct compare 1 ahead / 0 behind / 1 workflow-only commit; cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16` 13 ahead / 0 behind with exactly the unchanged nine-path allowlist. Reversing only the two authorized substitutions in workflow blob `dd28997565b2f0dcd9a143645007c9cd50f4f2ae` reproduces parent blob `5fe36e61752ecd24e989c757d90461a71262c13a` byte-for-byte. All seven protected Qwen payload blobs match the fixed ancestor; accepted baseline SHA remains `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.

For the exact candidate, the all-event Actions query returned 0 runs and combined status has no checks. Remote tag `rpg-shared-core-pm-ci-20270101-06` is absent; local tag state is unknown / unchecked. No YAML parsing, PowerShell parsing, tests or CI ran. Static review is not execution evidence.

The next possible gate is a **separate PM CI/tag authorization** for this exact SHA. The formal preflight does not authorize a tag push, workflow run, rerun, dispatch or package build. Before any proposed tag push, the project owner must verify that the proposed tag is absent in the local repository as well as remotely. No artifact, QC, merge, release, target/runtime, campaign, RAG or benchmark action is authorized.

Option C remains mandatory: bounded Implementation → independent exact-SHA Engineering review → fresh PM preflight → separate CI/package authorization → PM artifact audit → independent QC → separately authorized target work. Keep static review, executed Windows PowerShell 5.1 validation, CI qualification and target verification distinct.

Option C remains mandatory: bounded Implementation → independent exact-SHA Engineering review → fresh PM preflight → separate CI/package authorization → PM artifact audit → independent QC → separately authorized target work. Keep static review, executed Windows PowerShell 5.1 validation, CI qualification and target verification distinct.

## 22. Issue #40 controlled CI/tag authorization — 2027-01-01

This is the latest authorization update. The live PM State and Issue #40 comments are controlling; this addendum is a continuity record, not broader authority.

### Preconditions and exact identity

- Issue #40 exact candidate: `d38aefbe25716c4acb172a887685671038ae4e20`.
- Implementation → independent Engineering PASS → fresh PM exact-head preflight PASS completed. Controlling PM preflight: #8283473646. Independent workflow Engineering PASS: #8283324448.
- Owner reports local tags suffixes -01 through -05 exist only; proposed -06 is absent locally. PM independently rechecked that remote tag `rpg-shared-core-pm-ci-20270101-06` is absent, branch head still equals the exact candidate, the candidate has zero Actions runs, and baseline branch remains at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.
- Separate PM CI/tag authorization is #8283715664.

### Exact authorized operation

One annotated tag only:
`rpg-shared-core-pm-ci-20270101-06`

Required tag target:
`d38aefbe25716c4acb172a887685671038ae4e20`

The project owner may create this annotated tag and push only this tag to origin. Its single push-triggered run of `.github/workflows/test-baseline-qwen-chat-rpg.yml` is authorized to execute the workflow's existing Windows PowerShell 5.1 parser/source/module/pipeline checks, synthetic conversation/persistence/RPG tests, installer tests, baseline demo package build and ZIP/SHA-256 receipt artifact upload.

No branch push, alternate tag, workflow_dispatch, rerun, retry, source/test/workflow modification, QC, merge, release, target/runtime, campaign, RAG or benchmark work is authorized. If the one run fails, preserve tag/run/logs as immutable evidence and stop for a new diagnosis/correction order. If it succeeds, stop after artifact availability for PM artifact/receipt audit; independent QC is another gate.

Do not widen this permission. Issue #45 remains queued second and inactive.
## 23. Issue #40 controlled workflow run progress — 2027-01-01

The single authorized tag and push-triggered workflow have started. This supersedes the pre-run state recorded in section 22; authorization boundaries in #8283715664 remain unchanged.

- Annotated tag: `rpg-shared-core-pm-ci-20270101-06`.
- Tag object: `91ec25b755442984a2e10efd4d63b707e6a5af8c`.
- Exact dereferenced target: `d38aefbe25716c4acb172a887685671038ae4e20`.
- One push-triggered Actions run: [#53155286294](https://github.com/ianbencher-hash/localai/actions/runs/53155286294), attempt 1, exact head SHA; current observed status is `in_progress`.
- Job `windows-powershell-51`: job setup and exact checkout passed; Windows PowerShell 5.1 parser/source/module/pipeline validation passed.
- Synthetic conversation/request-parity/context/lease/crash-recovery tests are currently running.
- Installer tests, package build, artifact upload and final source-boundary steps have not yet started/completed.

No second tag, branch push, workflow_dispatch, rerun, retry, source edit, QC, merge, release or target operation is authorized. When the one run completes, preserve the run/logs/artifact evidence and stop for PM artifact/receipt audit. Independent QC remains a separate later gate.
## 24. Issue #40 failed controlled CI run and diagnosis-only gate — 2027-01-01

This addendum supersedes the in-progress note in section 23. No implementation correction is authorized yet.

### Exact run and immutable evidence

- Annotated tag `rpg-shared-core-pm-ci-20270101-06`, tag object `91ec25b755442984a2e10efd4d63b707e6a5af8c`, dereferences to `d38aefbe25716c4acb172a887685671038ae4e20`.
- The one authorized push-triggered workflow run [#53155286294](https://github.com/ianbencher-hash/localai/actions/runs/53155286294), attempt 1, concluded **failure**. Job `windows-powershell-51`, ID `164603420843`.
- Windows PowerShell 5.1 parser/source/module/pipeline validation: PASS.
- `Test-Qwen36ChatPersistence.ps1`: PASS, 225 reported assertions.
- `Test-Qwen36RpgCampaign.ps1` failed when shared `Test-LocalAIRpgCrossMode.ps1` reported the first failing assertion at line 695: `Projection source reader preserves a one-item record SourceEventIds list.`
- Test invocation site: `Test-Qwen36RpgCampaign.ps1:566`.
- Installer tests, package build, artifact upload, PM101 boundary and PR8-parent boundary were skipped. The run has zero artifacts; no package or SHA-256 receipt exists.

### Initial diagnosis trace (not final disposition)

`Get-LocalAIRpgReferencedSourceEventIds` collects unique IDs in an ArrayList and emits the collection through the PowerShell pipeline. A one-item output assigned without an array wrapper can become a scalar string; indexing `[0]` then selects a character. Existing production callsites found so far normalize the result with `@( ... )` in Qwen context-packet construction and Campaign Desk. The test's direct assignments to `$oneFactReferences` (lines 694–695) and `$oneBalanceReferences` (lines 700–701) omit this normalization. The second one-item assertion was not reached. This is a strong hypothesis that the first failure is test-side PowerShell shape handling, not yet an approved root-cause finding.

### Active gate

PM CI audit and diagnosis-only order: [#8283797374](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8283797374).

Implementation must map the complete producer → writer → event replay → projection → source-reader → consumer/caller route; all supported record collections; zero/one/multiple cardinality behavior; deduplication/order; malformed/missing/null/scalar shapes; Qwen and Legacy paths; Campaign Desk, Qwen context packet, TurnRequest/source catalogue and all test callers. Include all assertions after line 695 that were skipped, and distinguish test-consumer misuse from any public return-contract or production defect.

**Diagnosis only. No source/test/workflow edits, commits, new tags, workflow dispatch, rerun, retry, package/artifact, QC, merge, release or target operation is authorized.** Preserve tag/run/logs as immutable failed evidence. Issue #45 stays queued second and inactive.


## 25. Issue #40 accepted diagnosis and bounded correction order — 2027-01-01

This supersedes the diagnosis-only stop in section 24. Read live `PM_STATE.md` and Issue #40 comment #8284337662 before acting.

### Diagnosis and policy

The failed run #53155286294 (attempt 1, exact SHA `d38aefbe25716c4acb172a887685671038ae4e20`) passed Windows PowerShell 5.1 parser/source/module validation and the Qwen chat/persistence suite (225 assertions), then failed at `Test-LocalAIRpgCrossMode.ps1:695`. No installer, package or artifact step ran; zero artifacts exist.

Accepted diagnosis #8284147659: a function emits individual PowerShell pipeline objects. With one result, direct assignment yields a scalar string, so `[0]` returns its first character. The two single-item test captures at lines 694 and 700 need `@(...)`; production Campaign Desk and Qwen context packet callers already normalize the shared enumerable output. Do not change the production reader.

PM decisions: (a) defer semantic source-reference validation for historical committed-event replay until a separate hardening work item defines old-ledger compatibility; (b) future newly submitted proposals must reject duplicate SourceEventIds, consistent with TurnRequest's duplicate-free contract, but implementation/tests are deferred; (c) global deduplication across different projection records remains valid. None of these policy topics is in this current correction.

### Current authorized correction

Formal PM correction order: [#8284337662](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284337662).

- Branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`; required sole parent/current head `d38aefbe25716c4acb172a887685671038ae4e20`.
- One normal child commit only; exactly two paths:
  1. `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`: wrap only `$oneFactReferences` and `$oneBalanceReferences` direct helper assignments in `@(...)`; retain assertions unchanged.
  2. `.github/workflows/test-baseline-qwen-chat-rpg.yml`: update shared-tag guard 13 → 14 and diagnostic thirteen-commit → fourteen-commit; retain behind-by zero and every other workflow boundary.
- The workflow adjustment is mandatory because the new child increases the count from fixed ancestor `b98f9da4ac6b881af39be66bc762961814f37e16` to 14. The cumulative changed path set must remain exactly the original nine (the test path is already in that set).
- Expected direct compare: 1 ahead / 0 behind / 1 commit / exactly two paths. Expected cumulative compare: 14 ahead / 0 behind / exactly the original nine paths.
- After delivery: fresh independent Engineering review then fresh PM exact-head preflight.
- No tests, CI, tag, dispatch, rerun, retry, package, artifact or QC authorized now. Failed tag `rpg-shared-core-pm-ci-20270101-06` and run #53155286294 are immutable. Any later CI needs a separate PM order and owner local+remote absence check for a new tag. Issue #45 remains queued second and inactive.


## 26. Issue #40 PM exact-head preflight PASS — 2027-01-01

This is the current gate state and supersedes the pending-correction wording in section 25. Continue to re-fetch live refs and controlling comments before any action.

### Exact source identity and review gates

- Branch: `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`.
- Exact live head: `7bdb384ea371ece83f4688229064384b3ed9afa2`; exact sole parent: `d38aefbe25716c4acb172a887685671038ae4e20`.
- Controlling correction order: #8284337662. Implementation handoff: #8284560012.
- Independent Engineering review: static PASS, [#8284735821](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284735821).
- Fresh PM exact-head preflight: PASS, [#8284872432](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8284872432).

### Scope and preservation proof

- Direct compare from the required parent: 1 ahead / 0 behind / 1 commit and exactly the two authorized files (cross-mode test and shared Qwen/RPG workflow).
- Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16`: 14 ahead / 0 behind / exactly the original nine unique paths.
- Test file is byte-for-byte reconstructed from its parent by reverting only the two one-item `@(...)` wrappers; the exact-identity assertions are unchanged.
- Workflow file is byte-for-byte reconstructed from its parent by reverting only the guard count 13 → 14 and diagnostic wording thirteen-commit → fourteen-commit. The behind-zero condition, fixed ancestor, exact path set, protected payload fence, accepted baseline pin and other workflow boundaries remain intact.
- All seven protected Qwen payload blobs match the approved ancestor. The accepted baseline branch remains pinned to `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.

### Stop conditions

The candidate has zero Actions runs and no status checks. Engineering and PM reviews were static only; no PowerShell 5.1 parsing, tests or CI ran. Failed tag `rpg-shared-core-pm-ci-20270101-06` and run #53155286294 remain immutable. This PM PASS is not CI authorization. Any future CI attempt needs a separate PM authorization and a newly checked tag name with owner-confirmed local and verified remote absence. No new tag, dispatch, rerun, retry, package, artifact, QC, merge, release or target/runtime action is authorized here. Issue #45 remains queued second and inactive; keep one Implementation owner.

## 21. Current Option C execution gate — Issue #40 (2027-01-01)

The canonical live queue and authorization are in `Projects/LocalAI_MainProject/PM_STATE.md`, section 27, and Issue #40 comment [#8285487873](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285487873). These supersede older Issue #40/45 snapshots elsewhere in this onboarding file.

Issue #40 exact candidate `7bdb384ea371ece83f4688229064384b3ed9afa2` has completed Implementation delivery #8284560012, independent Engineering static PASS #8284735821 and fresh PM exact-head preflight #8284872432. No duplicate Engineering review is needed. PM has conditionally authorized exactly one annotated tag, `rpg-shared-core-pm-ci-20270101-07`, targeting that SHA, and its single push-triggered existing baseline workflow run. The owner must verify local tag absence immediately before creation; PM verified remote absence. If local absence is unknown or the tag exists, stop and do not substitute a name.

A failed run is immutable evidence and requires new diagnosis/correction authorization; no rerun/retry. A successful run stops at artifact availability for PM artifact/receipt audit, then independent QC. No merge/release/target/runtime/RAG/campaign/benchmark authority transfers. Issue #45 remains queued and inactive; one Implementation owner only.

No fixed calendar deadline is recorded for this CI gate. Future implementation orders must include the rolling ~40 aggregate team-working-hour outlook; this is a planning horizon, not a fixed due date.

## 22. Current Option C gate — Issue #40 Session Journal diagnosis (2027-01-01)

The current PM execution boundary is in `Projects/LocalAI_MainProject/PM_STATE.md`, section 28, and Issue #40 comment [#8285637765](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285637765). This supersedes the section 21 one-run CI authorization: that exact one run was consumed and failed.

Tag `rpg-shared-core-pm-ci-20270101-07` (object `ec98e892a3835d40783b86daec401143e1707489`) targets `7bdb384ea371ece83f4688229064384b3ed9afa2`. Its single push-triggered run #53165949643 (attempt 1) failed at the shared cross-mode Session Journal assertion on line 999 after PowerShell 5.1 parser/source/module/pipeline checks and the 225-assertion Qwen chat/persistence suite passed. Installer/package/artifact steps were skipped and zero artifacts exist.

PM's initial source hypothesis is a stale test cardinality expectation: the Qwen campaign appears to accumulate one original confirmed proposal plus three unresolved-thread lifecycle commits before the journal assertion, but the actual run did not print the event list/count. Implementation must verify the complete event stream and producer-to-reader contract before proposing a correction. This is diagnosis only. No edits, tests, CI, retry/rerun, tag/branch change, package, artifact, QC, merge, release, target/runtime, campaign, RAG or benchmark action is authorized.

Any corrective child requires a new bounded batch order, independent Engineering review of its exact SHA and a fresh PM preflight before any separately authorized CI attempt. Issue #45 remains queued and inactive. Retain one Implementation owner. No fixed calendar deadline is recorded; future implementation orders retain the rolling ~40 aggregate team-working-hour outlook.

## 23. Current Option C gate — Issue #40 Session Journal correction order (2027-01-01)

Canonical live state is in `Projects/LocalAI_MainProject/PM_STATE.md`, section 29, and Issue #40 PM order [#8285931922](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8285931922). This supersedes section 22's diagnosis-only stop for the bounded implementation task only.

PM accepted diagnosis #8285870002: the line-999 Session Journal test expects one committed proposal, while the fixture statically derives four committed proposals and 13 complete campaign events. Those are source-derived expectations, not observed runtime counts. The reader contract remains the complete event ledger in sequence order; no reader defect is established.

Implementation is authorized for exactly one normal child of `7bdb384ea371ece83f4688229064384b3ed9afa2`, touching exactly:
- `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`: complete ordered ledger comparison; exact per-ID four-commit checks for Qwen and independent Legacy IDs; zero/one/multiple cardinality; byte-identical before/after snapshots proving read-only behavior; preserve later tests.
- `.github/workflows/test-baseline-qwen-chat-rpg.yml`: shared tag guard 14 → 15 and diagnostic fourteen-commit → fifteen-commit only.

Cumulative compare must remain exactly the original nine paths, 15 commits ahead/0 behind. Seven protected payloads and accepted baseline pin stay unchanged. No production code or UI change. Implementation delivery is static evidence only, no tests or CI. New exact SHA then requires independent Engineering and fresh PM preflight. No tag/CI authority exists.

Tag -07 and failed run #53165949643 remain immutable; -06/run #53155286294 also remain immutable. Issue #45 stays queued/inactive, one Implementation owner only. No fixed calendar deadline; retain the rolling ~40 aggregate team-working-hour outlook in future implementation orders.

## 24. Current Option C gate — Issue #40 PM exact-head preflight PASS (2027-01-01)

Canonical PM disposition: [Issue #40 comment #8286182931](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286182931), recorded in `Projects/LocalAI_MainProject/PM_STATE.md` section 30. This supersedes section 23's pending Engineering/PM review wording.

The sole active Issue #40 branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01` is at exact head `c030cbc60c2db2841c6e54a58b6ba2161218524b`, with required sole parent `7bdb384ea371ece83f4688229064384b3ed9afa2`. Implementation delivery #8286029412 and independent Engineering static PASS #8286104120 are complete. Fresh PM exact-head preflight is PASS.

Direct compare is 1 ahead / 0 behind / 1 commit with exactly the two authorized paths: `.github/workflows/test-baseline-qwen-chat-rpg.yml` and `Tests/Baseline/Test-LocalAIRpgCrossMode.ps1`. Cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16` is 15 ahead / 0 behind and retains exactly the original nine-path set.

The test now checks the complete ordered campaign ledger against the Session Journal, all required row fields, exact independently generated Qwen/Legacy ProposalId sets, zero/one/four-commit fixtures, and byte-identical Metadata/Events/Projection/Execution snapshots around reads. Later recovery/retry tests remain. The workflow guard is 15/0; reversing only the 14→15 and diagnostic substitutions restores its parent byte-for-byte. No production reader/writer/replay/adapter/UI changes. All seven protected Qwen payloads match the approved ancestor and the accepted baseline remains pinned at `4fec072e6a7696074ccc14cc88c2d9d76919d95d`.

Failed tags -06/-07 and runs #53155286294/#53165949643 remain immutable failed evidence; both runs have zero artifacts. The exact candidate has zero push/PR workflow runs and no commit status checks.

**Stop condition:** this is a static PM PASS only. No PowerShell parsing, tests, CI, new tag, dispatch, retry/rerun, package/artifact, QC, merge, release or target/runtime action is authorized. A future CI attempt needs its own PM authorization and fresh owner-local plus remote tag-absence checks. Issue #45 remains queued second and inactive; keep one Implementation owner. The wider rolling outlook remains approximately 40 aggregate team-working hours, not a calendar deadline.


## 25. Current Option C gate — Issue #40 single-run CI/package authorization (2027-01-01)

Canonical authorization: [Issue #40 comment #8286250668](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286250668), recorded in `Projects/LocalAI_MainProject/PM_STATE.md` section 31. This supersedes section 24's no-execution stop for the exact conditional operation below.

Exact approved candidate is `c030cbc60c2db2841c6e54a58b6ba2161218524b` on branch `rpg-demo-shared-core-ps51-batch-fix-2027-01-01`, sole parent `7bdb384ea371ece83f4688229064384b3ed9afa2`. Implementation delivery #8286029412, independent Engineering static PASS #8286104120 and fresh PM exact-head preflight PASS #8286182931 are complete. Current direct compare is 1/0/1 with exactly the workflow and cross-mode test files; cumulative compare from `b98f9da4ac6b881af39be66bc762961814f37e16` is 15/0 with the original nine paths. Baseline pin remains `4fec072e6a7696074ccc14cc88c2d9d76919d95d`; candidate has no Actions runs or status checks.

PM remotely checked that tag `rpg-shared-core-pm-ci-20270101-08` is absent. **Conditional authorization:** owner must first confirm that exact tag is absent from the local repository immediately before creating it. Then create and push exactly one annotated tag targeting `c030cbc60c2db2841c6e54a58b6ba2161218524b`. If local absence is unknown, tag exists locally, or the remote ref appears before push, stop. Do not choose an alternate name.

The one push-triggered workflow run is authorized for its current workflow steps only: exact checkout; Windows PowerShell 5.1 parser/source/module/pipeline checks; Qwen chat/persistence and RPG campaign/cross-mode tests including all new Session Journal and later regression assertions; disposable installer install/rollback tests; baseline demo kit package build; ZIP and external SHA-256 receipt artifact upload; existing source-boundary checks. The workflow is triggered by the matching rpg-shared-core-pm-ci-* tag push. workflow_dispatch is not authorized.

On failure, preserve the tag/run/logs/partial artifacts and stop for PM audit/new diagnosis order; no rerun, retry, alternate tag or second run. On success, stop at artifact availability for PM ZIP/receipt audit; independent QC is separate. No merge, release, target installation/runtime, campaign, RAG or benchmark authority transfers. Failed tags -06/-07 and runs #53155286294/#53165949643 remain immutable. Issue #45 remains queued second and inactive; keep one Implementation owner.


## 26. Current Option C gate — Issue #40 CI/package passed; PM artifact audit PASS (2027-01-01)

Canonical PM audit and QC handoff: [Issue #40 comment #8286654228](https://github.com/ianbencher-hash/localai/issues/40#issuecomment-8286654228), recorded in `Projects/LocalAI_MainProject/PM_STATE.md` section 32. This supersedes section 25's pending-run wording.

The exact authorized tag `rpg-shared-core-pm-ci-20270101-08` (annotated object `460db352b905beeaa5e2b933711e789e388efe55`) targets approved source `c030cbc60c2db2841c6e54a58b6ba2161218524b`. Its one push-triggered workflow run #53170592830, attempt 1, completed success. Every job step passed: Windows PowerShell 5.1 parser/source/module/pipeline checks; Qwen chat/persistence 225 assertions; RPG campaign 135 assertions; cross-mode 476 assertions including Session Journal/later regressions; installer/rollback 813 assertions; package build/upload; PM101 nine-path source boundary; and PR8-parent source boundary.

GitHub artifact `Baseline_Qwen_RPG_Demo_Kit_v0.1.3`, ID `18413542624`, is attached to that run. PM downloaded it and verified:
- Outer artifact archive: 140,101 bytes, SHA-256 `3946967e35740c3096b3ad1d822de9df76cba8f2775bc02fc4862b60b93e5010`, matching GitHub's artifact digest.
- Package ID/version: `LOCALAI_BASELINE_QWEN_RPG_DEMO` / `0.1.3`.
- Manifest and external receipt source commit both equal `c030cbc60c2db2841c6e54a58b6ba2161218524b`.
- Inner package ZIP: 137,629 bytes, SHA-256 `961723fb09a63b0239e4709786c15661f56a4953eb44bd5cdc3a84e6d1c9f33a`, matching both receipt fields.
- All 12 payload files and one support file match the receipt's byte counts and SHA-256 values; manifest inventories match the receipt and root installer/rollback/docs/manifest files are present.

**PM artifact/receipt audit: PASS. Next gate is independent QC** against exact source SHA, tag, run, artifact ID and package SHA-256 above. QC should inspect source/workflow evidence and the package/receipt independently, report PASS/BLOCKED with exact evidence, and must not rerun CI or alter the candidate.

No target installation, live runtime/inference, campaign, RAG, benchmark, merge or release is authorized. Issue #45 remains queued second and inactive. Retain one Implementation owner.
