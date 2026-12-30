# PM Implementation Order: General Assistant + Qwen RPG Demonstrator

**Order:** PM Decision 87 / Baseline Demonstrator Implementation Order  
**Issued:** 2026-12-30  
**Target demonstration window:** 2027-01-03 to 2027-01-04 (owner-stated target: approximately 4–5 days)  
**Repository:** `ianbencher-hash/localai`  
**Branch:** `baseline-qwen-chat-rpg-2026-12-29`  
**Original order snapshot head:** `509a363c956faf5262f139dd26549aa8081e452c` (superseded; do not use as the implementation pin)  
**Accepted implementation start head per PM Decision 87 receipt:** `e8620bdbfbfa4920a6294472427f18f99350946e`  
**Accepted Qwen chat source ancestor:** `0e7a6c3e71adb3b00257f99ff5cf581f9f872cde`  
**Required operating protocol:** [Option C handoffs, department routing and rolling 40-hour goal control](BASELINE_WORKSTREAM_OPERATING_PROTOCOL_OPTION_C_AND_40H_GOAL_2026-12-30.md). Every department must use the routing and goal-check rules in that protocol.

## 1. Mission and delivery promise

Deliver a demonstrable local **General Assistant** and **persistent Qwen3.6 RPG mode** within the target window. The objective is a working experience that demonstrates the project's value: a local generator, a separate authoritative campaign controller, durable event history, relevant context assembly and verifiable state changes.

This order preserves the broader specialist and controller architecture while preventing it from blocking the first playable result.

### Deliverables

A. General Assistant: existing Qwen3.6 interactive chat with selectable startup context profiles, exact runtime/context verification and saved/reopened conversations.

B. RPG Mode: one playable Qwen3.6 GM route with a distinct campaign save/load path, deterministic campaign state and append-only event history.

C. Evidence: inspectable prompt/context metadata, state events, token budgets, model/runtime identity and test results sufficient to demonstrate that continuity is not merely a long transcript.

## 2. PM scope decisions

### 2.1 Context profiles

Implement these startup profiles in the Qwen3.6 / RustingStrata 1.8.9 route:

| ID | Context | Status |
|---|---:|---|
| 4096 | 4,096 | Known target-demonstrated fallback |
| 8192 | 8,192 | Experimental until target-tested |
| 16384 | 16,384 | Intended first RPG profile; target qualification required |
| 32768 | 32,768 | Experimental |
| 65536 | 65,536 | Very-deep experimental |

The profile value is a startup property, not a live UI toggle. It must be carried through the `--ctx` launch, saved runtime state, conversation/campaign metadata, live API `/props` verification and exact token preflight. No menu-only or metadata-only context change is acceptable. Retain the current 768 output / 384 template reserve / 192 safety margin unless an explicit PM-reviewed change is necessary. No KV quantization, MTP, thread or other optimization is part of this context-profile patch.

The selected context is not a promise of usable memory. 64K is included as an experiment and is not a demo gate. 16K is the intended first RPG profile, subject to a bounded target check. If it is not stable, use the largest previously tested profile and retain the known-good fallback. A profile mismatch or unsafe preflight must fail before completion dispatch.

### 2.2 RPG generation and state authority

- Qwen3.6 is the only generation model in the first playable RPG.
- One normal narrative generation per player turn. No second model call on every turn.
- Dalen is controlled only by the user. The model must never author Dalen's speech, action, movement, decision, intention or thoughts.
- The campaign controller owns canonical state. A model proposes state deltas; it cannot commit state.
- Deterministic validation and user confirmation govern state changes.
- Use an append-only campaign event ledger and a rebuildable current-state projection. The full event history and conversation transcript remain distinct and recoverable.
- Seed only the known campaign fact: Dalen paid 9 credits for a meal on Ord Mantell with Mara and Sella. Do not invent a current balance, additional inventory or other relationship values.

### 2.3 Support roles preserved, but not on the demo critical path

Do not implement an LLM distiller, Gemma/Phi/Nemotron helper menu, council, multi-model RPG, adaptive task planner or per-turn auditor in this first increment. They remain approved design directions and must not be erased from documentation or incompatible schemas.

The campaign store and request evidence should leave room for future helper stages by retaining source/event IDs, exact token counts, context-packet version and consumer identity.

## 3. Required RPG state and event contract

The first campaign schema must support these domains:

1. Campaign identity, schema version, campaign status and turn counter.
2. In-world chronology/time and current location.
3. Character/world position and presence where established.
4. Inventory item identity, quantity, owner/custodian and acquisition/disposition source.
5. Credits, explicit payer, payee, amount, transaction reason and resulting balance.
6. NPC facts and **per-NPC knowledge boundaries**: knows, witnessed, heard-from, reported, does-not-have-established-knowledge, uncertain/disputed.
7. Relationships, with evidence-linked changes rather than free-form model declarations.
8. Active and unresolved threads/objectives.
9. Append-only events and accepted player-visible turns, including provenance and event references.

Every fact must carry provenance and a status such as `established`, `reported`, `inferred`, `disputed`, `unknown` or `user-confirmed`. The state projection must be rebuildable from valid events. Corrections are appended as new events; historical records are not overwritten.

A state proposal must be rejected or held for confirmation if:
- its schema is invalid;
- the referenced source/turn/event is absent;
- it invents player action or dialogue;
- it violates ownership, balance, chronology or other deterministic invariants;
- it moves information between NPCs without a recorded disclosure;
- it silently replaces or contradicts an established fact;
- it cannot distinguish a fact from a hypothesis or unknown.

Persistence must be idempotent. Repeated processing of the same event ID/request cannot double-charge credits, duplicate an item or create duplicate campaign turns. Preserve partial/unknown outcomes and never invent an assistant response after an ambiguous failed generation.

## 4. Context assembly and continuity memory for the first RPG

Build each Qwen RPG prompt from:

1. Stable GM and player-agency instructions.
2. Current canonical campaign state.
3. Task-relevant facts, NPC knowledge and unresolved threads.
4. Source-linked continuity records selected for the current scene.
5. A bounded recent-turn window.
6. The exact current player input.

Do not send the complete transcript on every turn. Do not recursively summarize a summary. The source archive and event ledger remain authoritative; context packets are derived views and must cite source event/turn IDs.

For the demo, use deterministic context selection/reconstruction rather than a separate LLM support call. Record:
- actual request prompt token count and context budget;
- context profile and live API context;
- included source/event IDs and their reason for inclusion;
- deliberately excluded records and reason;
- compact packet version/hash;
- output and finish status.

This is enough to demonstrate durable continuity and preserve evidence for later support-role measurement.

## 5. Preserve the support-model token-relief design

The future support-role path must implement the contract in `BASELINE_RPG_SUPPORT_ROLE_AND_TOKEN_RELIEF_2026-12-30.md`.

A helper is worthwhile only when it reduces **total downstream work**. Compare direct and helper-assisted routes using exact per-stage prompt tokens, helper input/output tokens, downstream token savings, transferred obligations preserved/lost, reconstruction/repair work, final quality and latency/resource cost. Measure cumulative savings across all downstream consumers where a compact packet is reused.

Anti-overcompression:
- Original sources, full transcripts and canonical events are immutable/recoverable.
- Required obligation/fact/constraint coverage is 100% for the declared downstream task.
- Preserve attribution, chronology/time uncertainty, units, negations, exceptions, unknown/disputed state, source IDs, NPC knowledge scopes and player-agency rules.
- Never recursively compress a prior summary. Rebuild from original source records and canonical accepted events.
- Stop when another reduction would lose any required fact or source link, fail schema/coverage, or no longer yield positive net token relief after helper and reconstruction costs.
- If the packet still does not fit, split the task into bounded child tasks with maximum depth, fan-out and total work budgets. Do not shrink it to uselessness.

No exact numeric compression ratio was found in the prior approved documents. Do not invent one. The current break-even rule is positive measured net token relief plus 100% required-content coverage; a configurable stronger margin can be benchmarked later.

The legacy mode must allow the main and helper selections to resolve to the **same model**. Gemma main + Gemma continuity distiller/adjudicator is a valid candidate configuration, but the second call is not an independent model opinion. Reuse the loaded runtime serially when the exact model/runtime/context is identical.

## 6. Reuse existing deterministic calculation infrastructure

Do not build another general-purpose calculator.

Existing implementation:
- `Launcher/Engine/CalculationVerifier.py`, verifier version 1.1.0;
- launcher module `deterministic-calculation-verifier`, module version 1.0.0;
- documented dynamic claim extraction: `CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt`.

Use the existing verifier where explicit structured operations and supported units apply. It uses Decimal arithmetic and conservative uncertainty intervals; it does not interpret causality or decide which semantic operation is correct. The optional LLM extraction path requires exact source quotes and structured operands, and it is a Pipeline Runner feature, not automatically connected to the Qwen chat route.

For credits, inventory and ownership, implement explicit deterministic campaign operations with their own invariants. Do not force currency into an unsupported unit family. A narrow adapter or additional explicitly defined `credits` unit may be proposed if a tested use case requires it.

## 7. Distinguish Gemma acceleration from Gemma support roles

The user-reported `mtp-gemma-4-26B-A4B-it.gguf` is likely a Gemma MTP assistant/drafter, not a semantic helper. It is a speculative-decoding performance aid. It does not reduce downstream prompt tokens or verify RPG facts.

- KoboldCpp 1.115 release information documents MTP and Gemma assistant/draft model support.
- RustingStrata 1.8.9's Gemma documentation describes its separate greedy Gemma forward and does not establish Gemma MTP assistant support.
- The user's exact installed KoboldCpp version, local drafter bytes/hash and exact main/drafter pairing are not verified in this review.

Therefore MTP is **not part of the first demo**. Preserve the candidate for a later isolated KoboldCpp/Gemma qualification. Do not load or modify it as part of the Qwen path.

The legacy RPG selector should allow:
- main Gemma + same Gemma support role;
- main Gemma + selected different helper;
- another main model + Gemma adjudicator;
- one optional helper only in the initial legacy extension, selected for one explicit bounded role.

## 8. Reuse and repair boundaries

In scope:
- existing Qwen3.6/RustingStrata 1.8.9 lifecycle and accepted chat path;
- context selector and runtime/token-budget propagation;
- separate campaign store/controller and Qwen RPG entry;
- existing calculation verifier where applicable;
- Windows PowerShell 5.1 compatibility;
- backups/rollback and synthetic CI/source tests.

Do not modify:
- PR #7 or PR #8 sources;
- PR #32/#33/#34 First-RC sources;
- PR #36 documentation branch;
- RAG, `E:\RAG`, Open WebUI or KoboldCpp legacy Workbench;
- benchmark manifests/queues or historical results;
- Qwen4/PolyStrata paths;
- OMEN Gaming Hub, power/fan settings or unrelated runtime files.

Do not merge or release.

## 9. Department ownership, routing and sequence

Read this order together with [BASELINE_WORKSTREAM_OPERATING_PROTOCOL_OPTION_C_AND_40H_GOAL_2026-12-30.md](BASELINE_WORKSTREAM_OPERATING_PROTOCOL_OPTION_C_AND_40H_GOAL_2026-12-30.md). That protocol is mandatory for every department and commissioned owner on this workstream.

### Department responsibilities

- **PM:** Owns scope, order, priority, commissioning, acceptance and authorization. PM reviews incoming handoffs and issues the next order; it is not a separate external worker to whom PM assigns its own preparation.
- **Design:** Confirms requirements, architecture, role boundaries and acceptance criteria. It preserves broader specialist/support-role intent as backlog and returns scope decisions to PM.
- **Order Management (OM):** Tracks each bounded stage with exact owner, recipient, branch/head, dependency, deliverable, evidence, prohibited scope, stop condition and acceptance status. OM routes work but does not grant technical acceptance.
- **Engineering:** Owns technical analysis, source-level feasibility, integration constraints and technical integrity. It may own source/CI completion when explicitly named in the active order.
- **Implementations:** A separately commissioned delivery department hired/assigned by PM for bounded implementation work. It executes only the named source/package changes, tests and rollback duties. Each order must say whether Engineering or Implementations is the actual execution owner; do not infer a transfer between them.
- **Benchmarking:** Owns benchmark methodology, workload/scene definitions, model/runtime measurement and analysis for specifically authorized experiments. Benchmark results inform PM/Design but do not replace source acceptance, QC or target qualification outside the tested experiment.
- **QC:** Independently verifies the exact submitted head and artifact, Windows PowerShell 5.1 compatibility, tests, persistence/idempotency, context/state/agency invariants, hard boundaries and rollback. Engineering/Implementations cannot self-approve through QC.
- **Executioner:** Legacy department label. For the current baseline workstream, Implementations is the default commissioned delivery department and Executioner is not a default assignee. This does not imply that every historical Executioner responsibility or record has been migrated. Reactivation requires an explicit PM order defining the bounded function and its relationship to Benchmarking and Implementations.

The exact owner named in the latest PM order controls. This paragraph does not reassign the current PM87 source/CI work from its named owner.

### Ordered sequence

1. **Design — requirements lock:** confirm the first-demo acceptance contract and preserved specialist/support-role backlog against this order. Return conflicts to PM; do not expand first-demo scope unilaterally.
2. **Order Management — tracking:** split the work into bounded items with named owner, named receiving chat, branch/head, dependency, deliverable, evidence, stop condition and Option C return route.
3. **Engineering or Implementations — bounded execution:** the order must name exactly one accountable source/package owner. For the current PM87 workstream, follow the named owner in the latest order/PM amendment. Work only on the authorized branch and exact source boundary. Submit source, tests, package and full handoff evidence.
4. **QC — independent acceptance:** inspect the exact final submitted commit and artifact hashes. Re-run or verify the required source/CI and semantic checks independently. If defects are found, return them through PM/OM to the named implementer; check the corrected exact head afterward.
5. **Benchmarking — only when separately ordered:** execute only the specified benchmark/evaluation experiment and report its exact environment, workload, raw evidence and limits. Do not insert broad benchmarking into the source/CI critical path without PM authorization.
6. **PM — acceptance and next authorization:** review exact source/CI/QC evidence. Only after acceptance may PM issue a separate owner-facing target-install and OMEN runtime test procedure. No merge or release is implied.

### Mandatory Option C and human routing

Every department leaving a work item must produce the standard Option C handoff defined in the operating protocol. At minimum it must state: disposition; one executable next action; authority; exact source identity and changed files; prior evidence and what it does not prove; deliverable plus hashes; preserve/control/stop conditions; accountable owner; and the goal check.

It must also contain these literal routing fields:

- **Human controller — GIVE THIS HANDOFF TO:** [one exact receiving chat/department/owner].
- **Purpose at destination:** [the one decision or action expected].

For an Engineering or Implementations return on this baseline workstream, the default recipient is the **active Project Manager chat**. PM then issues the separate QC work order when the submission is ready. The owner in the handoff may still be Engineering or Implementations; owner and recipient are different fields. Do not make the human controller infer the destination or broadcast the handoff to all departments.

### Rolling goal check

Every order, department start response, milestone receipt and Option C handoff must repeat the goal anchor and state: (1) which demonstrator acceptance item it advances/protects; (2) the next observable proof; (3) the critical-path dependency it unlocks; (4) what is deliberately deferred; and (5) effort estimate/actuals where evidenced plus calendar risk to Jan 3–4.

Maintain a rolling forecast of the next approximately **40 aggregate team working-hours**. It is a forward-looking effort horizon, not a new deadline or assumed capacity. Keep it separate from the Jan 3–4 calendar target. Do not invent consumed/remaining hours; establish an evidence-backed baseline before reporting totals. Refresh the forecast after each major handoff, failed gate, scope change or vertical-slice milestone. Every checkpoint must say what visible demo state the next ~40 team-hours are expected to produce and what can be cut without weakening the core acceptance contract.

## 10. 4–5 day delivery priorities

Priority order:
1. Keep General Assistant usable and add the context profile selector correctly.
2. Ship persistent campaign create/load/continue and deterministic state.
3. Ship the Qwen-first RPG turn loop with source-linked context and user-controlled Dalen.
4. Demonstrate one accepted state change, one knowledge-boundary case, save/reopen and continuation.
5. Prepare target installation and evidence capture.

Defer rather than endanger the deadline:
- legacy Gemma/Phi/Nemotron model-selector/helper UI;
- per-turn LLM distiller, council, repeated audits or dynamic graph planner;
- MTP add-on qualification;
- model-role benchmarks, sampler tuning, RAG and Qwen4;
- 32K/64K target qualification if it competes with getting 16K RPG and persistence stable.

If implementation time tightens, cut decorative UI and optional helper features first. Do **not** cut the event ledger, save/reopen, deterministic state validation, player agency, token budgeting or evidence needed for the demonstration.

## 11. Stop conditions

Stop and report a blocker rather than broaden scope if:
- the accepted Qwen source pin or protected branch boundaries change;
- runtime identity/context cannot be verified;
- a context mismatch would dispatch a generation;
- the campaign ledger can be silently overwritten or duplicate a transaction;
- model output can commit state without validation;
- Dalen's agency or NPC knowledge boundaries are not enforceable;
- save/reopen loses accepted state or provenance;
- a failure path invents an assistant answer or automatically retries an ambiguous generation.

The first demo is successful when the user can visibly operate both modes and demonstrate persistent, auditable RPG state. It is not measured by the number of models or stages in a diagram.

The goal and routing requirements in the operating protocol remain mandatory at every subsequent department transition. A department handoff that omits the named human recipient or the rolling goal check is incomplete and must be returned for correction.
