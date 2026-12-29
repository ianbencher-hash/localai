# Baseline RPG Demonstrator: Design Review and Delivery Scope

**Date:** 2026-12-30  
**Workstream:** Issue #35, Baseline Usable LocalAI  
**Source baseline reviewed:** `baseline-qwen-chat-rpg-2026-12-29@0e7a6c3e71adb3b00257f99ff5cf581f9f872cde`  
**Purpose:** Preserve the prior RPG/pipeline design, choose a viable near-term implementation, and prevent the 4–5 day demonstration target from becoming a miniature First-RC rewrite.

## 1. Decision summary

The near-term deliverable is two clearly demonstrable user modes:

1. **General Assistant:** the working Qwen3.6 interactive chat, with a small set of selectable startup context profiles, saved conversations and safe reopen/continue.
2. **RPG Mode:** a persistent campaign experience using Qwen3.6 as the sole generation model initially, backed by a deterministic campaign-state controller and an append-only event ledger.

This is not a retreat from the multi-model RPG design. The existing RPG work identified valuable specialist functions and the repository contains a reusable serial multi-model KoboldCpp pipeline engine. However, the fixed Kestrel specialist pipelines are benchmark fixtures, not a production interactive campaign engine. The archived runs show useful intermediate work but no fully compliant final Kestrel scene. Do not put the demo behind a claim that these pipelines are already production-ready.

A **legacy KoboldCpp RPG mode** with a selectable main model and one optional specialist helper is the next extension after the Qwen-first demonstrator. It remains a distinct runtime mode. It must not delay the initial Qwen RPG or be represented as an already integrated Qwen/KoboldCpp cross-runtime controller.

## 2. Evidence reviewed

The design decision draws on these maintained records and source artifacts:

- `MULTI_MODEL_PIPELINES_v0.5.0.txt`: stage-specific GGUF selection, per-model generation profiles and presets, serial Runtime Manager switching, identity checks, checkpoints and process safety.
- `PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt`: immutable prompt, atomic obligations, bounded task graph, typed handoffs, evidence policy, one planner pass plus one repair, and serialized model execution.
- `TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt`: declarative task-graph validation exists; live dynamic planning and task-graph execution are future work.
- `PROMPT_OBLIGATION_EXTRACTION_CONTRACT_v0.15.0.txt`: exact source-quote provenance and deterministic validation exist for the extraction contract; automatic extraction/dispatch was not implemented by that increment.
- `PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt`: mechanical word/term/opening checks, auditable raw handoffs and deterministic override of a false mechanical PASS.
- `CONTEXT_HANDOFF_MANAGER_v0.9.1.txt`: per-stage exact token preflight, output budgets, handoff limits and stop-before-handoff on truncation.
- `KESTREL_GEMMA_SPECIALIST_AB_EXPERIMENT_v0.14.0.txt`, `KESTREL_PHI_SPECIALIST_OPTIMIZATION_v0.15.0.txt`, `KESTREL_NEMOTRON_SPECIALIST_EXPERIMENTS_v0.15.1.txt`, the Kestrel pipeline JSON definitions and archived run records.
- `BM-DISTILL-001.json` and `BM-DISTILL-CONTINUATION-001.json`: a specific source-preserving context-distillation and downstream-continuation comparison.

These are design and evidence records, not proof that all described capabilities are installed or production-qualified.

## 3. RPG support roles that were actually intended

The prior RPG work did not merely describe a narrator plus a generic memory helper. It defined distinct, bounded tasks:

| Role | Intended responsibility | Candidate from prior work | Current disposition |
|---|---|---|---|
| Main GM / narrator | Scene, NPC dialogue and world response; obey campaign state and player agency | Qwen3.6 now; Gemma/Stheno as legacy candidates | Qwen-only for first playable version |
| Chronology specialist | Reconstruct event ordering while preserving separate clocks, uncertainty and unknown time relationships | Phi-4-mini; Nemotron 3 Nano; DeepSeek as an earlier reasoning-trace idea | Retain as a future helper task; no winner promoted |
| NPC knowledge / agency specialist | Extract what each NPC knows, reports, wants and is not established to know; prevent knowledge leakage; preserve player control | Phi-4-mini; Nemotron comparison | Retain as a future helper task; Phi is a candidate, not certified |
| Evidence / fact extractor | Turn source material and dialogue into source-linked facts, claims and unresolved items | Phi / Nemotron candidate roles | Use typed event proposals and provenance in the RPG core |
| Causal / hypothesis analyst | Explore explanations while separating fact, inference, hypothesis and unknown | DeepSeek R1 8B | Defer; the first reasoning-only Kestrel handoff exhausted its output budget |
| Adjudicator | Independently compare specialist outputs with authoritative source facts and deterministic calculations; correct errors and produce a compact writer brief | Gemma 4 26B A4B | Strong candidate for the later legacy mode, not a proven universal winner |
| Deterministic calculator / state validator | Exact arithmetic, credits, ownership, inventory changes, time ordering, schema and other mechanical checks | Local deterministic code | Part of the first RPG core; do not delegate arithmetic/state authority to an LLM |
| Scene writer | Produce dialogue and narrative from the validated brief without inventing player action or unsupported facts | Stheno v3.2 | Preserve as a candidate; historical runs expose material compliance problems |
| Continuity / source-fidelity auditor | Check NPC knowledge, event chronology, source fidelity, uncertainty, player agency and the output contract | Phi-4-mini | Useful candidate; current audit/pass-gate interaction needs correction before trusted gating |
| Final integrator | Apply the auditor's corrections and produce the user-visible scene | Stheno in the Kestrel design | Not qualified; the completed hybrid run failed the final word-count contract |
| Continuity distiller | Compress a long interaction into relevant carry-forward facts, constraints, uncertainty and next state while preserving source references | A model-agnostic specialist task; BM-DISTILL test fixtures | Keep as a defined capability; implement initially from the campaign ledger and add an LLM helper later |

The exact purpose of “distillation” in this project is **context/fact distillation**, not model-weight distillation: extracting a compact, source-linked working memory from a long prompt or response so later turns retain the right facts and constraints.

## 4. What the Kestrel evidence says

### 4.1 The topology was sensible; the runs were not a completed success

The original broad route used DeepSeek analysis, Gemma adjudication, Stheno drafting and Phi auditing/integration. The later specialist candidate split chronology and NPC knowledge/player agency into separate source-bounded tasks, then sent their reports to Gemma for adjudication, followed by Stheno writing and Phi audit.

That decomposition is still a good design principle: workers get one narrow task and a typed handoff; the adjudicator sees the source of truth; the writer receives a compact validated brief; the player remains in control. The evidence does not justify promoting the whole pipeline as a working RPG runtime.

### 4.2 Specific observed limitations

- **DeepSeek chronology / reasoning-only handoff:** run `20261219_091753_392` ended `finish_reason=length` after using its full 950-token allowance. The input/context arithmetic left headroom, so this was an output-cap exhaustion, not demonstrated context exhaustion. Its trace also contained an unsupported causal conclusion. The earlier validated broad route likewise exposed a weak DeepSeek conclusion that Gemma had to correct.
- **Nemotron timeline extraction:** the latest mixed Nemotron/Phi run returned a short timeline report that passed its mechanical word/term checks. That did not make it semantically correct: the clock-offset wording was internally confused. The test demonstrates that a compact structured extraction can complete; it does not qualify Nemotron as a chronology authority.
- **Phi NPC knowledge extraction:** it produced a concise per-character report and retained the player-agency restriction. As with the other model reports, the result still needs source review; a model's own completion or schema shape is not semantic proof.
- **Gemma adjudication:** in the hybrid run it produced a useful evidence brief and corrected the nominal pump calculation to 145.2 L while preserving uncertainty and prohibited inferences. That supports Gemma as an adjudication candidate for later testing, not a general “winner”.
- **Stheno scene drafting:** the draft passed the coarse word/name/opening validator but introduced unsupported actions/props and knowledge claims. Its structural PASS did not establish source fidelity.
- **Phi audit and the gate:** in run `20261220_075626_771`, Phi returned “REQUIRED CORRECTIONS” while also emitting a textual “VERDICT: PASS”. The recorded `PassGate` reported PASS because no upstream *mechanical* output contract had failed; it did not independently establish that the semantic audit accepted the draft. The final integrator ran anyway. This is an important design gap: future audit gating must parse a structured verdict and correction status, not treat the absence of a word-count failure as a semantic audit pass.
- **Final Stheno integration:** that run generated 759 words against a 450–700-word contract. The deterministic validator correctly rejected the final output. The pipeline run is Failed; no compliant final scene was presented.

### 4.3 Interpretation

The useful result is not “Phi/Nemotron/Stheno/Gemma are qualified RPG roles.” The evidence supports a more careful statement:

- Chronology extraction, NPC knowledge extraction, evidence adjudication, narrative writing, independent auditing and compact continuity distillation are **well-defined tasks**.
- Gemma adjudication and narrow Phi/Nemotron extraction are plausible candidates.
- There is no reviewed matched result here that establishes a universal best model or a fully compliant end-to-end legacy RPG pipeline.
- Stheno's writer/integrator path and the semantic auditor gate require further work.
- Preserve the old pipeline definitions and logs as experimental evidence. Do not silently rewrite or promote them.

## 5. Recommended first RPG architecture

### 5.1 Campaign controller owns truth

The first RPG needs a deterministic campaign controller separate from the ordinary chat transcript. Store campaign data outside the Git working tree. The minimum persisted model is:

- **Campaign metadata:** campaign ID, schema version, in-world calendar, current location, active character and selected runtime/model profile.
- **Append-only event ledger:** every accepted event, proposed change, confirmation, correction, rejected proposal and turn reference; retain the original event rather than rewriting history.
- **Canonical state:** chronology, location, inventory and ownership, credits and payer/transaction history, NPC facts, per-NPC knowledge, relationships and unresolved threads.
- **Provenance:** link state facts to event/turn IDs and indicate whether each is directly established, reported, inferred, disputed, unknown or user-confirmed.
- **Derived continuity packet:** a compact working view built from the ledger. It is a cache/navigation aid, never a replacement for the ledger.

The model proposes narrative and structured state changes. The controller validates exact transactions and state invariants. Clearly unambiguous accepted transactions may be committed deterministically; ambiguous, consequential or unsupported changes are shown for user confirmation. The model never silently changes established campaign state.

Dalen remains wholly user-controlled. The model may describe NPCs and the world reacting to Dalen's stated actions; it must not invent Dalen's speech, decisions, movements, intentions or inner thoughts.

Seed only established continuity facts. The existing recorded fact is that Dalen paid 9 credits for a meal on Ord Mantell with Mara and Sella. Do not invent a remaining balance, inventory or relationship state without source evidence.

### 5.2 Qwen-only mode first

Use the working Qwen3.6 / RustingStrata 1.8.9 route as the sole generation model for the first playable RPG. It already has a saved multi-turn chat path and a verified target-chat report from the owner. The RPG mode adds campaign-aware prompt construction and state persistence; it does not require a general agent council.

Each RPG turn should be built from:
1. The fixed GM/player-agency instructions.
2. The current canonical campaign state.
3. Relevant source-linked NPC knowledge, facts and unresolved threads.
4. A compact continuity packet derived from accepted ledger events.
5. A bounded recent-turn window.
6. The player's exact new input.

The full turn transcript and event ledger remain available for audit. Do not append the entire history indefinitely. Do not recursively summarize an earlier summary. Distilled facts must keep the source event/turn IDs from which they were derived.

For the initial demo, use one Qwen generation per normal turn. Qwen may return a structured proposal alongside the scene text. If the structure is malformed or a proposed state change fails validation, retain the generated text as a response but do not commit the invalid state change. Ask for confirmation where needed. Do not add a second model call on every turn merely to create an audit appearance.

### 5.3 Continuity distillation

Reuse the intent of `BM-DISTILL-001` and `BM-DISTILL-CONTINUATION-001`:

- Preserve exact status, source IDs, hard constraints, unknowns and the next permitted action.
- Check that the compact packet retains all decision-critical facts.
- Compare downstream continuation with the original source archive, not just whether the summary looks plausible.
- Treat a summary as a derived working view. The original turns and canonical event ledger remain authoritative.

For the demo, deterministic state selection should do most of the memory work. A Qwen distillation checkpoint may produce a readable scene/continuity summary, but it cannot delete or rewrite ledger facts. A separate helper model is deferred until it demonstrates incremental value.

## 6. Context profiles and the 64K option

The current Qwen baseline is fixed at 4096 in several source locations: server startup uses an explicit `--ctx`, lifecycle validation checks API `/props`, saved runtime state records the context, and the chat budget/metadata enforce 4096. A menu-only change would therefore be incorrect.

The owner has asked that we not be overly conservative about context. PM therefore expands the selectable startup profiles to:

| Profile | Context | Status |
|---|---:|---|
| Baseline | 4,096 | Current target-demonstrated profile and fallback |
| Extended | 8,192 | New; requires target qualification |
| RPG | 16,384 | Provisional intended RPG profile; requires target qualification |
| Deep | 32,768 | Experimental; requires target qualification |
| Very deep | 65,536 | Experimental; included for deliberate testing, not a recommended default |

There is now model/runtime evidence supporting a cautious 64K experiment. The official Qwen3.6 model card specifies 35B total parameters with 3B active and a native 262,144-token context: https://huggingface.co/Qwen/Qwen3.6-35B-A3B. The separate Qwen3.8-27B card describes a dense 27B model, so the owner's recollection that Qwen3.8 was dense is consistent with the published card: https://huggingface.co/Qwen/Qwen3.8-27B.

More importantly, the version-specific RustingStrata v1.8.9 documentation (the version installed on the OMEN) supports Qwen3.5/3.6, exposes `--ctx` as the KV-cache size, and documents host-backed KV-cache behaviour for Qwen3.6 on Vulkan. Its usage notes estimate 1.4 GB for a q4 cache at 262K tokens on its reference Qwen3.6 configuration and explicitly warn that the load does not check available host RAM; the operator must size context and slots to fit. The same documentation's high-context reference examples use other GPUs/hosts and do not qualify this OMEN: https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/docs/USAGE.md and https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/docs/MODELS.md.

Therefore 64K is a reasonable selectable experiment, not a demonstrated OMEN capability. The previous anecdote about 64K on an unidentified Qwen and likely NVIDIA hardware remains unverified and is not used as evidence. The model's native context limit is not a hardware guarantee. For this laptop, the relevant constraints include the exact Qwen3.6 GGUF, RustingStrata v1.8.9, Vulkan's host-visible/GTT cache path, available system RAM, dedicated VRAM, memory headroom for the running OS/browser and the observed latency/stability. Do not estimate target fit from model-card context or from a different machine.

The selected value must be carried in runtime state and conversation/campaign metadata, compared with the live API, and used by token preflight. Changing context requires a fresh server launch with the selected `--ctx`; it is not a live setting. Do not stop a pre-existing runtime unless its ownership is positively established for this route. For 64K, record live API `/props`, exact runtime/model identity, host RAM and GPU memory observations where available, process stability, prompt count, completion status and whether the request completed. If the process fails, OOMs or becomes unstable, mark that profile unqualified and preserve 4096 as the fallback. Do not add KV quantization, MTP or other tuning knobs as part of this profile increment.

Retain the existing 768 output, 384 template reserve and 192 safety margin for the first profile implementation unless a separately reviewed change is required. No silent truncation. Distinguish prompt/context rejection from output-cap exhaustion and ambiguous empty responses.

## 7. Legacy KoboldCpp multi-model RPG mode: follow-on design

The repository already has a useful **serial KoboldCpp** path:
- `PipelineRunner` supports stage-specific model selection and model-specific generation profile/preset resolution.
- `RuntimeManager` performs safe stop/start/switch operations for launcher-managed KoboldCpp instances.
- Each stage can have a separate model/preset, and the pipeline stores stage outputs and checkpoint records.

That machinery is reusable for a legacy model mode, but the existing Kestrel definitions are fixed benchmark scenes. They are not yet a persistent campaign engine. The Qwen/RustingStrata route is a separate runtime at port 8081; the current multi-model Pipeline Runner's established switching path is KoboldCpp at port 5001. Do not imply they can be switched as one unified runtime today.

After the Qwen RPG is playable, add a separate legacy mode with:
- One user-selected main model and that model's own generation preset.
- At most one optional helper model/preset per operation, with one explicit role.
- Serial switching only, using the existing KoboldCpp Runtime Manager. No concurrent loading.
- A fixed initial helper-role set drawn from the recorded experiments: chronology extraction, NPC knowledge/player-agency extraction, or continuity distillation.
- Source-linked typed helper output. Helpers propose facts; the campaign controller validates and commits them.
- Exact model file/profile identity and output budgets in the run record.

Gemma 4 26B A4B is a plausible main-model/adjudicator candidate. Phi-4-mini and Nemotron 3 Nano are plausible narrow extraction helpers. The user should be able to choose rather than have the launcher silently declare a benchmark winner. The first legacy pilot should compare a direct main-model turn with the same turn plus one chosen helper task. Keep Stheno as an optional writer candidate only after the old source-fidelity and final-word-count failures are addressed. Do not enable DeepSeek's reasoning-only chronology design as a required path until its handoff budget and semantic utility are established.

This legacy mode must remain optional and must not block the first Qwen RPG demonstration.

## 8. Demonstrator scope and acceptance

### In scope for the near-term demonstration

1. General Assistant opens the working saved Qwen3.6 conversation experience.
2. User can choose the four authorised context profiles at startup; 4096 remains a known fallback. Larger profiles are labelled experimental until the target checks pass.
3. RPG Mode creates and reopens a campaign independent of the general chat transcript.
4. RPG prompt assembly includes authoritative state, relevant NPC knowledge, open threads and recent turns.
5. The controller records chronology/location, inventory, credits/payer, relationships, NPC knowledge and unresolved threads.
6. A simple transaction can be tested end-to-end: proposal, validation, ledger event, updated state and save/reopen.
7. Dalen's agency is preserved. A model-generated action or dialogue for Dalen is never silently accepted.
8. The demo can show both a natural-language scene and the corresponding auditable state change.

### Explicitly deferred

- Legacy Gemma/Phi/Nemotron selectable multi-model RPG mode.
- Dynamic arbitrary task-graph planner and scheduler.
- A general multi-agent council or majority voting.
- Per-turn independent LLM auditor.
- RAG, reranking, web retrieval, browser/tool integrations, voice and Qwen4.
- Sampler optimization or claiming a model-role winner.
- Full First-RC Gateway/HGC/WFP/no-bypass design.
- 64K context or any claim that a higher context profile is qualified before target evidence exists.

### Stop / acceptance rules

- No automatic retry of an ambiguous post-dispatch request.
- No campaign state mutation on malformed/unvalidated model output.
- No silent loss of transcript, event history or provenance.
- No model-generated shell/PowerShell or arbitrary tool execution.
- No simultaneous large-model inference on the OMEN.
- A passing schema/word-count validator is not a semantic quality score.
- Any source/CI handback must include Windows PowerShell 5.1 parsing and synthetic state/persistence tests. Actual context-profile tests and installation remain separately gated on the OMEN.
- Preserve the Qwen accepted baseline and all previous benchmark definitions/logs. No PR #7/#8, PR #32/#33/#34 or PR #36 changes; no merge/release; no RAG or `E:\RAG` access.

## 9. Recommended implementation order

1. **Context-profile contract:** make context a runtime/conversation parameter, not a hard-coded constant. Add synthetic coverage for 4K/8K/16K/32K, exact budget boundaries, API drift, stale profile mismatch and no-dispatch-on-failure.
2. **Campaign store and deterministic controller:** create/load campaign, append events, rebuild canonical state and validate the initial transaction types.
3. **Qwen RPG turn loop:** build bounded context, generate a scene and structured proposals, validate proposals, persist outcome and recover safely after reopen.
4. **Demonstration regression:** use a short scripted campaign sequence that exercises time/location, a credit transaction with explicit payer, an NPC fact/knowledge boundary, a rejected or confirmation-required proposal, then save/reopen/continue.
5. **PM review and separately gated target installation/profile testing.**
6. **After a playable Qwen RPG:** return to the existing Kestrel role experiments and add the legacy one-helper KoboldCpp mode as a separate increment.

The success criterion is a convincing, playable local assistant and RPG with trustworthy persistent state. It is not the number of agents in the process diagram.


## 10. Later support-role and implementation-order records

This document should be read alongside two addenda prepared after the further historical-design review:

- `BASELINE_RPG_SUPPORT_ROLE_AND_TOKEN_RELIEF_2026-12-30.md`: preserves the support-model token-relief objective, measured downstream-workload contract, anti-overcompression stop rule, existing deterministic calculator, Gemma MTP/drafter distinction, and same-Gemma main/helper option.
- `BASELINE_DEMO_IMPLEMENTATION_ORDER_2026-12-30.md`: the bounded implementation order for the 4–5 day General Assistant + Qwen RPG demonstrator, including separate Design, Engineering, QC, Order Management and PM gates.

Important refinements:
- Helper distillation is intended to reduce **total downstream work**, not merely create shorter prose. Preserve the immutable source and canonical event ledger. Require 100% coverage of declared task obligations and stop further compression if required meaning/provenance would be lost or positive net token relief disappears. If the packet still cannot fit, split work into bounded tasks rather than compressing indefinitely. No approved numeric compression percentage was found in the prior source records.
- The existing calculation verifier is implemented and should be reused; the Qwen RPG route does not automatically call the Pipeline Runner's optional calculation-claim extraction stage today.
- Gemma MTP is an inference accelerator, not a semantic helper role. Its target/runtime support is not qualified for the current Qwen/RustingStrata path. Preserve it for a separate later KoboldCpp/Gemma test.
- Legacy role selection must allow the same model to act as both main and support model in separate serial stages (for example Gemma main plus Gemma continuity distiller). That second call is not independent corroboration.
