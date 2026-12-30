# Baseline Workstream Operating Protocol
## Option C handoffs, department routing and rolling 40-hour goal control

**Issued:** 2026-12-30  
**Authority:** PM Decision 87, Issue #35 comment 8203918296, supplemented by this standing PM operating instruction  
**Applies to:** All departments and commissioned owners working on the baseline General Assistant + Qwen RPG demonstrator  
**Status:** Standing workflow control. This document does not expand software, target-machine, benchmark, merge or release authorization.

## 1. Goal lock: the demonstrator remains the preliminary goal

The controlling near-term objective is a usable LocalAI **General Assistant** and a **persistent Qwen3.6 RPG demonstrator** for the owner's target window of **2027-01-03 to 2027-01-04**.

The result must be demonstrable, not merely represented by a design or green isolated test:
- General Assistant opens and supports a saved/reopened multi-turn conversation on the selected, verified runtime context.
- RPG mode supports campaign create/load/continue, durable event history and rebuildable canonical state.
- The player controls Dalen. The model proposes changes; deterministic rules and explicit confirmation govern accepted state.
- The demonstration can show continuity across save/reopen, a valid state change, source-linked context, and an NPC-knowledge/player-agency boundary.
- The deliverable includes reproducible evidence and a reversible installation/package path.

PM Decision 87 and the linked demonstrator order define the exact technical acceptance contract. This protocol does not replace those requirements.

### What this goal is not

The first demonstrator is not a requirement to finish First-RC, the entire multi-model RPG architecture, all specialist roles, RAG, Qwen4, broad benchmarking, sampler optimization, or a redesigned launcher. Preserve those goals as explicit backlog. Do not let them become hidden prerequisites for the first working demonstration.

When schedule pressure appears, remove decorative UI, optional helper/model-selection work and nonessential expansions before cutting persistence, deterministic state authority, player agency, context/token accounting, reversibility or acceptance evidence. Any proposal to reduce a core acceptance condition requires an explicit PM decision and, where it changes the owner's goal, the owner's approval.

## 2. Rolling 40 working-hour lookahead

Use a **rolling forecast of the next approximately 40 aggregate team working-hours** as a planning lens. This is an effort horizon, not a new calendar deadline, not a claim that 40 hours of capacity are available, and not permission to extend the Jan 3–4 target.

At every meaningful PM/Order Management checkpoint, answer:

1. If the next ~40 team-hours are spent according to the current plan, what visible demonstrator state should exist?
2. Which remaining items are on the critical path to the owner's first playable result?
3. Which dependency or uncertainty could consume the effort without producing a demonstrable result?
4. What can be deferred or cut without weakening the core acceptance contract?
5. What is the calendar-date risk against Jan 3–4, separately from the effort estimate?

Keep effort estimates distinct from elapsed calendar time. Record estimates and actuals only when supported by a work log or explicit report. Unknown is an acceptable value; invented precision is not. The initial cumulative-hours baseline is **not established by this protocol**. Do not claim hours consumed or remaining until a traceable estimate/log is supplied.

Refresh the forecast after each major handoff, material scope change, failed gate or completed vertical-slice milestone. Keep the 40-hour lookahead forward-looking: do not simply repeat the next tiny task while ignoring the next integration, QC and target-evidence steps.

### Required goal check on every order and handoff

Every order, progress receipt and handoff must include a compact goal check:

- **Goal contribution:** Which exact demonstrator acceptance item does this work advance or protect?
- **Next observable proof:** What artifact, test, run or user-visible behavior will prove completion?
- **Critical-path effect:** What does this unlock, and what remains blocked?
- **Deferred scope:** What is deliberately not being done now?
- **Effort/date outlook:** Estimated effort where known; calendar risk to Jan 3–4; unknowns called out.

A task that does not advance a demonstrator requirement must name the mandatory dependency or risk it resolves. Otherwise, it is backlog, not an unannounced diversion of critical-path effort.

## 3. Department map and boundaries

The department name, accountable owner, receiving chat and next action must be explicit in every order. A department is not implicitly the owner merely because its work is mentioned.

| Department | Primary responsibility | Boundary / required return |
|---|---|---|
| **Project Management (PM)** | Owns project priority, scope, sequencing, department commissioning, acceptance decisions and authorization gates. Integrates cross-department evidence and issues the next order. | PM is the active decision authority, not a fictitious separate worker to whom PM should assign its own preparation. When the PM role is the recipient, the human controller routes the handoff to the active PM chat. |
| **Design** | Defines product/system architecture, role contracts, requirements, trade-offs and acceptance criteria; preserves long-term intent and backlog. | Does not silently expand a PM-approved implementation scope. Returns decisions, conflicts and acceptance criteria to PM for an order or scope decision. |
| **Order Management (OM)** | Maintains the work-item ledger: order IDs, owner, recipient, branch/head, dependencies, status, deliverables, evidence, stop conditions and next routing. | Tracks and routes; does not substitute tracking status for technical acceptance or alter PM authority. Must make the next recipient unambiguous. |
| **Engineering** | Owns technical engineering analysis, source-level feasibility, integration constraints and technical integrity. It may implement source/CI work when explicitly named as the accountable owner in the order. | Must state exact source identity and tests. Engineering completion is not independent QC acceptance. If a separate Implementations owner is named, Engineering's technical role does not silently absorb or replace that execution assignment. |
| **Implementations** | A commissioned delivery department hired/assigned by PM to execute a bounded implementation order: make the authorized source/package changes, run the specified source/CI checks, preserve rollback and return the deliverable. | Executes only the exact order and pinned branch/head. It does not set its own scope, self-approve through QC, or assume target authorization. The order must state whether Implementations or Engineering is the actual code/package owner. |
| **Benchmarking** | Owns benchmark methodology, workload/scene definitions, model/runtime comparisons, measurement integrity and analysis of authorized runs. Reports evidence and limitations to PM/Design. | A benchmark PASS is performance/quality evidence for its defined experiment, not source acceptance, QC sign-off or target qualification outside that experiment. No benchmark queue, manifest, target run or hardware operation is changed without its own authorization. |
| **Quality Control (QC)** | Independently verifies the exact submitted source/package and acceptance evidence: reproducibility, PowerShell compatibility, test coverage, semantic correctness, hard boundaries and rollback. Performs target qualification only under a separate authorization. | QC must not approve its own implementation. It checks the exact final head and artifact hashes; changed source after QC invalidates the corresponding acceptance until rechecked. Defects route back through PM/OM to the named implementer. |
| **Executioner (legacy)** | Historical specialist/department name retained for provenance and old execution records. | For the current baseline workstream, Implementations is the default commissioned delivery department; Executioner is not a default assignee. This is not a claim that every historical Executioner capability or artifact has been migrated. Do not issue new Executioner work unless PM explicitly reactivates a narrowly defined responsibility and identifies its relationship to Benchmarking and Implementations. Preserve old records and queues. |

### Owner versus recipient

- **Owner** is accountable for doing the next action.
- **Recipient** is the department/chat that must receive the handoff.
- They may differ. For example, Engineering may own source/CI completion while the human controller routes its return to the PM chat; PM then issues a separate QC order.
- Do not use a department name as a vague audience. Route a handoff to one named next owner/receiving chat. Additional reviewers may be listed separately, but there must be one primary recipient.

For the active PM87 baseline workstream, use the owner named in the current order or its latest PM amendment. Do not reassign work between Engineering and Implementations by inference.

## 4. Mandatory Option C handoff contract

Option C is the standard copy-forward handoff for work leaving a department or implementation chat. It must be self-contained enough that the human controller can route it without reconstructing the project history.

Use this structure:

### Option C handoff

- **Disposition:** PASS / PARTIAL / BLOCKED / STOPPED, with what that status actually covers.
- **Next action:** One concrete, executable next action. State the exact gate and what is still incomplete.
- **Authority:** Exact PM decision/order IDs and links to controlling documents. State any superseding decision.
- **Source identity:** Repository, branch, exact submitted commit SHA and parent/base where relevant; changed-file list or diff reference. Never substitute a stale planning SHA for the current submitted head.
- **Prior evidence:** Exact CI/workflow run URL, job, assertion/test count, status and scope. Explain what the evidence does **not** prove.
- **Deliverable:** Exact artifact(s), path(s), package identity, version and hashes where relevant. State how to reproduce or verify them.
- **Preserve:** Protected sources, branches, runtime/model identities, user data and other named boundaries.
- **Control / stop conditions:** Operations not authorized, known risks, rollback path and conditions that require stopping.
- **Owner:** The department/person accountable for the next action.
- **Human controller — GIVE THIS HANDOFF TO:** The exact receiving chat/department/owner, by its recognizable name.
- **Purpose at destination:** The one decision or action expected from that recipient.
- **Goal check:** Goal contribution, next observable proof, critical-path effect, deferred scope and current effort/date outlook.

The two human-routing fields are mandatory, not decorative. Never leave the controller to guess whether a handoff should go to PM, Engineering, Implementations, Design, Benchmarking, OM or QC.

### Default routing rules

- **Engineering or Implementations finishing a source/package increment:** give the Option C handoff to the **active PM chat**. PM checks authority, exact pins and completeness, then issues a separate QC order when ready. Do not send an implementation owner's self-assessment directly as QC approval.
- **Design completing a design/requirements decision:** give it to the **active PM chat** for an order/scope decision.
- **Benchmarking completing an authorized benchmark:** give results to the **active PM chat**, with methodology and limitations; PM decides whether Design, Engineering, Implementations or QC receives follow-up work.
- **QC completing an independent review:** give the QC report to the **active PM chat**. If defects exist, PM/OM routes a correction order to the named implementation owner; after correction, QC rechecks the new exact head.
- **OM updating tracking or detecting a dependency/routing conflict:** give the exception or completed routing record to the **active PM chat**. OM does not approve the underlying technical result.
- **PM issuing work:** PM names the receiving department/chat in the order. The human controller gives the order to that exact recipient. The owner then returns Option C to the next named recipient.
- **Legacy Executioner:** no automatic route. A current PM order must first define the reactivated scope and recipient.

The supplied example of Engineering returning to PM therefore routes to the **Project Manager chat**, not back to an unspecified engineering chat. Its Owner field may still name Engineering for completion of remaining engineering work; the Human controller line tells the person exactly where to paste the handoff.

### Handoff quality rules

- Report verified facts, owner-reported observations, inferences and unknowns separately.
- A previous green CI run is not evidence for a later combined head unless the tested SHA is exactly the submitted SHA.
- A partial test suite must not be described as final acceptance.
- Package existence is not package reversibility. Verify backup/rollback behavior and exact file hashes.
- A fresh run on the final combined head must identify that head, not just the branch name.
- Any commit after QC changes the accepted subject. Re-run the affected QC checks against the new head.
- A hard boundary or authorization must be restated in the receiving order; do not assume it survives a chat transition.
- If the recipient cannot be named, stop the handoff and ask PM to route it. Do not send it to everyone.

### PM-to-controller response rule: Option C goes at the end

This rule applies to the Project Manager's own user-facing project responses, not only departmental handoffs.

Whenever PM materially advances the workstream by issuing or amending an order, making a decision, reviewing or receiving a handoff, changing project documentation, reporting a milestone, resolving a blocker, or directing the next department, the PM response to the Project Owner **must end with a complete Option C handoff**. Do not leave the routing block implied in the body or assume that a link to the order is enough.

The closing Option C is addressed to the human controller and must:
- summarize the actual disposition and the one next action;
- identify the controlling decision/order and exact source/document pin where applicable;
- distinguish verified evidence from reported evidence and unknowns;
- name the accountable next owner;
- state **Human controller — GIVE THIS HANDOFF TO:** followed by one exact receiving chat/department/owner;
- state the purpose at that destination;
- include the demonstrator goal check and rolling ~40-hour/calendar outlook where relevant;
- repeat any authorization boundary or stop condition needed at the next transition.

The closing Option C is not a substitute for PM doing work already authorized and executable in the current turn. PM must make the decision or perform the documentation/order action first, then end with the handoff for the next owner or required controller action. Do not assign PM's own preparation to a fictitious separate PM worker. When the next action genuinely belongs to PM, execute it in the same response where authority permits; route the resulting next gate to its actual recipient. When the next step requires the Project Owner, the exact recipient is the **human controller / Project Owner** and the requested decision or authorization must be stated.

A response that reports project progress or issues a project order but omits the final Option C is incomplete. Exceptions are limited to: (a) the Project Owner explicitly asks for a different response format, or (b) a purely conversational acknowledgement that does not advance, decide, route or report project work. When uncertain, include Option C.

The final Option C must be the last substantive section of the PM response. No follow-up question, summary, sign-off or unrelated text should appear after it.

## 5. Indexing: make the goal and protocol impossible to miss

This protocol is controlling operating guidance for the baseline workstream and must be indexed, not buried:

1. The PM87 implementation order links this document near its header and repeats the mandatory Option C and goal-check requirements in its department/sequence section.
2. Every new baseline work order links this protocol and includes its goal anchor, owner, recipient and Option C return route.
3. Every department's first response to a new order acknowledges the goal anchor, exact scope, accountable owner, recipient and required next handoff.
4. PM/OM includes the current demonstrator goal and this protocol in each milestone status/decision comment. A link alone is insufficient; include the short goal-check fields.
5. When a workstream splits or a new department chat is commissioned, the initial handoff must carry this document link and a department-specific responsibility statement.

## 6. Compact rolling note to copy into active orders

> **GOAL ANCHOR — BASELINE DEMONSTRATOR**  
> Deliver a usable LocalAI General Assistant plus a persistent Qwen3.6 RPG demonstrator for 2027-01-03/04. The core proof is saved/reopened General Assistant chat and an RPG campaign that can save, reopen and continue with durable event history, deterministic state authority, Dalen's agency and NPC-knowledge boundaries. Keep the broader architecture preserved as backlog; do not let it block the first playable result. Use the next ~40 aggregate team working-hours as a rolling forward-look, not as a new deadline or assumed capacity. At this checkpoint: state the remaining critical path, next visible proof, effort estimate/actuals where known, date risk and what is being deferred. Unknown hours remain unknown. Route every department handoff using Option C and name exactly which chat the human controller must give it to.

## 7. No change to technical authorization

This protocol changes workflow clarity, routing and progress control only. It does not authorize:
- target installation, runtime/model start, stop, restart, load or inference;
- WFP/firewall operation or host-wide enforcement changes;
- RAG, Open WebUI or E:\\RAG changes;
- benchmark campaigns, manifests, queues or target hardware experiments beyond a specific existing authorization;
- changes to PR #7/#8, PR #32/#33/#34 or other protected workstreams;
- merge, release or deployment;
- QC self-approval or skipping a required independent gate.

The latest PM decision/order and its exact authorized scope remain controlling. Where this protocol and a later explicit PM decision differ, the later explicit decision controls only the named subject; it does not silently erase unrelated safeguards.
