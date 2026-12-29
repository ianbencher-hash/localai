# Baseline RPG Support Roles, Token Relief and Preserved Design

**Date:** 2026-12-30  
**Workstream:** Issue #35, Baseline Usable LocalAI  
**Branch baseline reviewed:** `baseline-qwen-chat-rpg-2026-12-29@509a363c956faf5262f139dd26549aa8081e452c`  
**Purpose:** Preserve the later support-model design and distinguish semantic helper roles, deterministic tools and inference accelerators.

## 1. Why this addendum exists

The prior RPG design was not simply “one model plus a memory file”. It included a support role whose purpose was partly to **take repeated token and interpretation work away from downstream models**. The helper would examine a long source prompt, transcript or accumulated response once, extract the relevant structured knowledge, and pass a compact evidence-bearing packet to the next model stages.

This is a workload-relief design, not merely a text-shortening exercise. The helper must reduce total downstream work without losing decision-relevant information or making later models reconstruct what was removed.

This addendum preserves that capability even though it is not required as a separate generation stage in the first Qwen RPG demonstrator.

## 2. Support-role contract

A helper stage can have one or more of these bounded purposes:

- **Continuity distillation:** extract durable events, facts, decisions, constraints, unknowns and unresolved threads from a long dialogue/history.
- **NPC knowledge extraction:** preserve which character knows, witnessed, was told, reported or does not have established knowledge of each fact.
- **Chronology extraction:** retain event ordering, dates/times, time-zone/clock uncertainty and source attribution.
- **Evidence/fact extraction:** turn source text into atomic claims with exact source references and certainty labels.
- **Task-specific obligation extraction:** extract the specific required facts, constraints and deliverables relevant to one downstream task.

These are different from a writer, causal analyst, adjudicator or independent critic. The selected helper role must have a declared output schema, allowed evidence, task scope, consumer stage(s), token budget and acceptance checks.

A helper may be:
1. a different model from the main model; or
2. **the same model as the main model**, invoked in a separate, serial stage with a different role prompt and output contract.

The second option is important. A Gemma main model may also perform a Gemma continuity extraction/adjudication stage; Qwen may perform a Qwen checkpoint distillation stage. The same model invocation reused as a helper is not an independent second opinion. Its correlated biases must be recorded, and it must never be labelled an independent auditor merely because it was called twice.

Main-model selection and support-model selection remain independent UI/configuration choices. The helper can be disabled, can use the same model/profile as the main stage, or can use another role-qualified candidate. No concurrent model loading is implied.

## 3. Measure whether the helper actually relieves downstream work

A shorter prompt is not by itself a successful helper. A compact handoff that forces Gemma, Qwen or a writer to repeat the extraction is a net loss.

For each downstream consumer, record:

- direct-path input/prompt tokens without the helper;
- helper input tokens and helper completion tokens;
- compact handoff token count;
- source/obligation/fact IDs transferred;
- required facts retained, omitted, merged or marked unresolved;
- downstream repeated extraction, reconstruction, correction or contradiction;
- downstream input/output tokens;
- final task quality, completion/truncation, latency and observed resource cost.

Where one compact packet is reused by multiple downstream stages or later turns, measure the cumulative saved tokens across those consumers. Do not compare only the immediate next prompt when the actual benefit is amortized over a chain.

Conceptually:

`NetTokenRelief = DownstreamTokensAvoided - HelperInputTokens - HelperOutputTokens - RepairOrReconstructionTokens`

This is a measured workload indicator, not a quality score. A positive token saving is useful only when required information and output quality remain intact. A helper that saves tokens but loses a key constraint, player-agency rule or knowledge boundary is a failed helper.

The December 27 product goal-line explicitly identifies contribution/downstream-workload measurement as an end-state capability. A simple first release may preserve request, output and token evidence without building a full analytics dashboard.

## 4. Anti-overcompression and stopping rules

The user has explicitly required a stopping point so iterative distillation cannot reduce meaningful context to a useless residue such as “?”. The historical records support hierarchical context management, bounded task splitting and no endless recursive planning, but do **not** specify a previously accepted numeric compression percentage or fixed token floor. Do not claim one existed.

The following policy is therefore adopted for this baseline design:

### 4.1 The authoritative source never shrinks

- Keep the immutable original request, transcript, model outputs and source material.
- Keep the canonical RPG event/state ledger separately.
- A distilled packet is a derived working view with source event/turn IDs. It is not canon and never replaces the archive.
- Do not recursively summarise a prior summary. Build each new packet from the original retained records plus the current canonical state and accepted events.

### 4.2 Mandatory-content coverage is a hard stop

Before handing a packet downstream, validate that it retains every task-required item, including where applicable:

- all active obligations, constraints, prohibitions and user preferences;
- exact names, dates, times, values, units, negations and exceptions;
- speaker/actor attribution and payer/ownership;
- direct fact versus report, inference, suspicion, disputed claim and unknown;
- NPC knowledge ownership and per-character knowledge boundaries;
- source/event/turn references and any exact quote required by the consumer;
- player-agency restrictions and all uncommitted state proposals.

Required coverage is **100% for the declared task contract**. Optional background may be omitted only with an explicit reason/status and only when that omission cannot alter the task's permitted outcome.

### 4.3 Stop compressing when any of these conditions occurs

1. A further reduction would omit, conflate or weaken a required fact, constraint, attribution, uncertainty, source link or agency rule.
2. The packet fails its schema, exact-source checks or independent obligation-coverage check.
3. The next proposed reduction no longer produces positive measured net token relief after accounting for helper input/output and expected downstream reuse.
4. The packet has reached the smallest useful task-specific representation: all required fields are present, repeated background has been removed, and remaining content carries distinct decision-relevant information.

The default break-even rule is `NetTokenRelief > 0`. A stricter configurable minimum can be established by matched experiments; no arbitrary 10%, 25% or word-count threshold is assumed in this record.

If the compact packet still does not fit the downstream model's exact tokenizer/context/output budget, **do not compress it indefinitely**. Split the work into bounded child tasks with independent contexts, explicit dependencies and source refs. Enforce maximum depth, child count and total work budgets. If the task cannot safely be split, retain the fuller packet and stop before dispatch or request a user decision.

### 4.4 No silent truncation

Every model-facing prompt is assembled and token-counted after the system/template overhead and output reserve are known. The archive remains complete. A preflight failure is recorded as no-dispatch. An output truncation or malformed helper result is not passed downstream as complete. No automatic retry of an ambiguous post-dispatch generation.

## 5. First-demo application

The first playable Qwen RPG does **not** require a second model call on every player turn.

For the demonstration:
- Qwen3.6 is the sole generator.
- The campaign controller builds a compact, task-relevant context from authoritative campaign state, relevant events, NPC knowledge and unresolved threads.
- The full event and turn archive remains intact.
- Token counts, selected source/event IDs, omitted-record reasons and context profile are recorded.
- Any state changes are still proposals and pass deterministic validation before commit.
- A readable continuity packet can be displayed or inspected as part of the demonstrator, showing how history is retained without stuffing every prior turn into every prompt.

This gives the demo the benefit of bounded context construction without adding helper latency, helper failure modes or extra model switching to the critical path.

After the first playable demo, add an optional checkpoint-triggered distiller if measured context pressure or downstream repetition justifies it. Trigger it at explicit policy thresholds (for example, when projected downstream requests exceed the configured context budget or when a campaign checkpoint is reached), not on every trivial turn.

## 6. Existing deterministic arithmetic verifier: reuse, do not replace

The repository already contains a working deterministic calculation component:

- Engine source: `LocalAI/Launcher/Engine/CalculationVerifier.py`
- Engine verifier version: `1.1.0`
- Launcher module: `LocalAI/Launcher/Modules/CalculationVerifier/module.json`
- Module ID: `deterministic-calculation-verifier`
- Module version: `1.0.0`
- Documented design: `CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt` and `LOCALAI_COMPUTE_AND_CALCULATIONS_v1.0.0.txt`

The verifier uses Python `Decimal`, explicitly declared unit dimensions, supported operations and conservative worst-case interval propagation. It does not evaluate model-supplied code, interpret causality, choose hypotheses or decide which semantic relationship is correct.

The optional calculation-claim extraction path lets a model propose structured candidates from free text. It requires exact source and operation quotes, literal operands/units, a strict schema and a maximum of 32 claims plus unresolved claims. The deterministic verifier then checks the quotations, operands, units and arithmetic. Ambiguous claims remain unresolved. This extraction is a Pipeline Runner feature; the accepted direct Qwen chat route does not automatically invoke it today.

For the RPG:
- Reuse the existing arithmetic verifier wherever a proposed numerical claim fits its supported unit/operation contract.
- The deterministic campaign controller remains authoritative for credits, inventory counts, ownership and transactions. Do not force unsupported currency semantics into a generic unit family. Add a narrowly defined `credits` quantity/transaction contract only if tests require it.
- Never let an LLM's arithmetic prose override deterministic verification.
- Do not write a second general-purpose calculator.

## 7. Gemma MTP add-on: a speed aid, not a support-model role

The user-reported file `mtp-gemma-4-26B-A4B-it.gguf` (historically noted locally at approximately 252 MB) is consistent by name with a **Gemma 4 MTP assistant/drafter**. This is distinct from `mmproj-F16.gguf`, which is a vision projector, and distinct from a semantic support model.

MTP/speculative decoding proposes draft tokens to accelerate a target model. It does not distil facts, reduce downstream prompt tokens or provide an independent review. It can have its own memory/compute costs and draft acceptance rate.

Public documentation checked for this review:
- KoboldCpp 1.115 release notes report MTP and Gemma assistant/draft model support. The documented arrangement uses a Gemma target GGUF plus a matching assistant/drafter GGUF. That does not prove the user's installed KoboldCpp version or exact local files are compatible.
- RustingStrata v1.8.9 has a separate Gemma 4 forward and documents Gemma as greedy-only. Its v1.8.9 model notes do not document Gemma MTP assistant support; its generic MTP examples specifically identify Qwen3.6 MTP files. Do not assume the Gemma drafter works with the user's RustingStrata v1.8.9 route.
- A current public Unsloth file with the same basename is listed at 462 MB, unlike the user's historical 252 MB note. Treat this as a possible different quant/artifact revision, not proof the user has the same file.

**Disposition:** preserve the Gemma MTP file as a candidate inference accelerator for the later KoboldCpp/Gemma mode. Before using it, Engineering must identify the exact local main GGUF, draft GGUF, hashes, installed KoboldCpp version, backend support and launch flag contract, then conduct a separate reversible target test. Do not include it in the Qwen3.6 demo, do not change runtimes to activate it, and do not confuse it with a semantic helper role.

## 8. Gemma as main model and Gemma as support model

The prior architecture already used Gemma 4 26B A4B as an independent evidence adjudicator after a DeepSeek analysis stage. The current legacy profile also exposes the Gemma model as a generation-ready main model. The role design must preserve both positions.

The legacy RPG mode may therefore support:
- **Gemma main → Gemma continuity distiller / structured extractor**, with different prompts, token budgets and output contracts but the same loaded GGUF/runtime; or
- **Gemma main → another selected helper** such as Phi or Nemotron for a bounded extraction role; or
- **another selected main model → Gemma adjudicator** for a bounded evidence review.

When the same Gemma is both main and helper, its second call is a role-specific transformation/check, not independent corroboration. A genuinely independent audit requires a different qualified model or a deterministic check. The controller should reuse the already loaded process when the same GGUF/runtime/context is selected and execute the second stage serially.

The existing Gemma 4 26B A4B generation profile defines four conceptual presets but intentionally uses the same baseline parameters across them: temperature 1.0, top_p 0.95 and top_k 64. Differences in role should come from task instructions, evidence inputs and explicit thinking mode, not a fictional sampler distinction. Do not declare Gemma the winner for every RPG role; preserve direct-vs-assisted matched comparisons.

## 9. Department boundaries and handoff preservation

- **Design:** retains the intended RPG specialist roles, output contracts, state authority, distillation semantics, trigger/stop rules and user-facing interaction requirements.
- **PM:** selects the near-term demo scope and authorizes bounded increments.
- **Engineering:** implements only the ordered baseline slice and records effective prompts, context, helper or no-helper path, token counts, source IDs and state events.
- **QC:** independently checks source/CI and target acceptance; an Engineering PASS is not QC approval.
- **Order Management:** tracks exact owner, branch/head, dependency, deliverable, stop condition, status and next department. Do not treat a documented future role as authorized work or lose it when the demo scope is reduced.

The legacy specialist experiments, Gemma+Gemma route, MTP acceleration candidate, context-distillation stop contract and calculator integration remain preserved backlog/design material. Their exclusion from the first demo is a sequencing decision, not a deletion or rejection.
