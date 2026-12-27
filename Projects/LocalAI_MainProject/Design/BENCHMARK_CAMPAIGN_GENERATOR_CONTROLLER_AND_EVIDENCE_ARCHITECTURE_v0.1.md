# LocalAI Benchmark Campaign Generator, Controller and Evidence Architecture

**Document ID:** LOCALAI-BENCH-CONTROLLER-GENERATOR-ARCH-v0.1  
**Version:** 0.1.0  
**Date:** 2026-12-27  
**Status:** Design proposal for Project Manager and UI/Design review  
**Owner:** Benchmark design / evaluation  
**Implementation status:** Not implemented by this document  
**Target:** Future LocalAI benchmark campaign and adaptive orchestration architecture  
**Repository:** ianbencher-hash/localai

---

## 1. Executive summary

This proposal defines a unified design for:

1. A reusable Benchmark Campaign Generator for single-model, fixed-pipeline, controller-driven and comparative campaigns.
2. A first-class Controller Policy Profile that governs routing, conditional branches, disagreements, evidence resolution, resource budgets and escalation.
3. An optional Controller Model that may assist with bounded semantic tasks but cannot overrule deterministic policy, certify itself, or silently change the pipeline.
4. Two deliberately separate evidence stores:
   - an Observed Performance Ledger containing raw benchmark attempts and session evidence, with provisional results but no manual certified rankings;
   - a Certified Capability Registry containing reviewed, repeatable role qualifications and approved rankings used for automatic routing.
5. A pipeline contribution and workload-relief measurement system that shows which stages help downstream stages, which work is displaced, what gets repeated, where context is saved, and whether the final result actually improves.
6. A scene library containing both standalone capability tests and complete pipeline/controller tests, including seeded disagreements, branching, fallback and context/workload transfer.
7. Offline campaign creation, execution, checkpointing, review and evidence preservation.

The central architectural decision is that the **controller is a control plane**, not merely another model in a linear pipeline. It decides which permitted route to take, based on task requirements, current evidence, qualified roles, exact context fit, policy and resource limits. It may use a model as an advisor, but final routing and state transitions remain validated by deterministic controller code.

A failed pipeline configuration does not invalidate every model in it. Component, route and final-pipeline performance must be separately measured. A small model may still deserve a narrow role when it reliably performs one small task and saves a downstream model from repeating that work.

The design extends existing LocalAI foundations rather than replacing them. In particular, it builds on the v0.14 task-graph contract, the shared Pipeline Engine, output contracts, the v0.11 retrieval/benchmark logging interface, the v0.5 execution-campaign work, and the staged BM-TRACK/BM-DISTILL/BM-ROUTE scenes.

This is a design document only. It does not authorize a merge, installation, queue release, inference run, model qualification or change to the currently queued benchmark batch.

## 2. Repository review and evidence boundary

This design was prepared after reviewing the following distinct repository states. They are not interchangeable.

| Ref | Verified state | Use in this design |
|---|---|---|
| main | 3315fc1c6925b48257605dc89e6c93b48e67915c | Canonical project state at design preparation. Includes the PM state record and current tracked task-graph validator / pipeline foundations. |
| uploaderworkaround | c77ad4d450c90c1aee0bde65f6fdce3dfbdbd7ac | Raw upload/intake branch. Contains the new role-qualification scene pack and NightlyExperimentPlan. These are reviewed as source evidence, not assumed merged or installed. |
| execution-campaign-v0.5-clean-main | 8d164b4fb2d58fef83e7d5c836360f0c6932871d | Separate v0.5 implementation line. Contains the execution campaign engine and the BM-DISTILL continuation scene, including component-economy job construction. Not assumed merged into main or installed. |

### 2.1 Existing foundations confirmed during review

**Task graph contract v0.14.0 / v0.14.1.** The tracked TaskGraphValidator validates a declarative graph containing prompt obligations, immutable source bindings, typed tasks, dependencies, model/tool assignments, token budgets, output schemas and acceptance criteria. The associated documentation explicitly describes this as a deterministic contract and validator, not a dynamic planner. It does not yet create a graph from a live prompt, schedule conditional branches or autonomously select the route.

**Pipeline Engine.** The existing Pipeline Engine supports ordered stages, model/profile bindings, stage-specific generation settings, prompt substitutions, typed handoff limits, exact token preflight, run records and failure classification. Its current pipeline model is principally a declared serial stage sequence. This is a useful execution substrate, but it is not by itself the adaptive controller described here.

**Output contracts v0.13.0.** Deterministic stage validation can check structured output, word limits, required fields/terms and pass-gate conditions. The design should preserve the distinction between API completion, contract completion and semantic correctness.

**Pipeline Research Foundation v0.11.0.** Existing optional BGE-M3 + FTS5 hybrid retrieval returns provenance-bearing evidence packets. Optional benchmark logging copies complete run archives into a benchmark dataset while retaining ordinary pipeline archives. It does not yet implement the complete session-to-evidence qualification lifecycle proposed here.

**Execution Campaign v0.5 implementation line.** The inspected engine already represents campaign jobs with phase, lane type, component ID, model, scene, preset, parameters, repetitions, status, hold reason, attempt history, context plan, review state and evidence references. It constructs BM-TRACK component jobs, BM-DISTILL helper-candidate and Gemma continuation comparisons, and BM-ROUTE deterministic fixture jobs. This is an important starting point, not a reason to duplicate those lanes.

**New role-qualification source pack on uploaderworkaround.** The uploaded files include:
- BM-TRACK-001: exact-entity tracking with decoy events and confirmed-versus-unverified state.
- BM-DISTILL-001: compact handoff packet preserving source IDs, constraints, unknowns and the next permitted action.
- BM-ROUTE-001: synthetic capability-aware routing and context-fit fixture.
- BM-TRACE-001: dedicated reasoning-trace test.
- NightlyExperimentPlan.json: a model-specific set of baseline/candidate and speculative setting hypotheses.
- The v0.5 clean-main line also includes BM-DISTILL-CONTINUATION-001, which compares direct full-source continuation against compact-packet replacement.

The BM-ROUTE scene is a deterministic/synthetic routing fixture. It checks eligibility, context-fit arithmetic, distiller insertion and avoiding unnecessary agents. It is not evidence that a live adaptive conflict-resolution controller already exists.

### 2.2 Controlling caution

Raw uploads, implementation branches, static validation, synthetic fixtures, CI results, target installation and semantic qualification must remain separate states. This design is not permission to merge uploaderworkaround wholesale, to alter the current benchmark queue, or to start a new campaign while the current delivery and queued batch remain under their existing controls.

## 3. Terminology

Use these terms consistently in specifications, UI, manifests and results.

| Term | Meaning |
|---|---|
| Scene | Immutable, versioned benchmark task/source package with explicit scoring criteria. |
| Capability | A task family such as chronology, evidence audit, state tracking or context distillation. |
| Role | A bounded responsibility assigned to a model or deterministic tool, such as SOURCE_ID_TRACKER. |
| Model profile | Exact model identity and model-specific configuration metadata. |
| Runtime profile | Runtime adapter, executable/version/hash, backend and supported operating envelope. |
| Generation preset | Request-level sampling parameters for one model/runtime combination. |
| Launch preset | Process/runtime configuration such as context, threads, offload and supported runtime options. |
| Pipeline definition | A fixed, explicitly declared ordered set of stages and handoffs. |
| Task graph | A typed directed acyclic graph of tasks and dependencies. A future graph version may add conditional edges. |
| Controller Policy Profile | A versioned policy describing how the controller chooses and validates routes, branches and resolution strategies. |
| Controller Model | An optional model used for bounded planning, claim alignment or resolution advice. It is not the authority that enforces policy. |
| Campaign | A versioned collection of benchmark cells, conditions and repetitions. |
| Cell | One scene under one exact model/route/controller/preset condition. |
| Trial / repetition | One planned execution of a cell. |
| Attempt | One actual execution attempt. Retries and interrupted attempts receive their own records. |
| Stage | One operation within a pipeline or task graph, including a model generation or deterministic tool operation. |
| Branch | A conditional route selected because a validated event or state predicate was met. |
| Handoff packet | Typed, source-linked output passed from one stage to another. |
| Context relief | Reduction in the actual rendered input tokens required by a downstream model, with quality and obligation retention maintained. |
| Workload relief | Verified analytical or extraction work completed upstream and not reconstructed or repeated downstream. |
| Certification | Formal promotion of a role/route under a defined scene, profile, runtime and review contract. |

### 3.1 What the user-facing setting should be called

The UI label should be **Controller Policy** or **Controller Profile**.

Do not call this a generation preset or launch preset. It controls orchestration decisions, not sampling parameters or process startup.

The optional LLM is separately identified as the **Controller Model**. A campaign may therefore use:
- deterministic controller only;
- hybrid controller with an optional advisory model;
- human-supervised controller mode.

## 4. Architectural principles

1. Evidence outranks model confidence. A model saying it is certain is not proof.
2. Role-specific qualification outranks parameter count, model size, branding or a global leaderboard.
3. The controller may use only roles and routes whose qualifications, runtime identities and context requirements satisfy the active policy.
4. Unqualified models can be used in an explicitly experimental/manual campaign, but must not be silently promoted into automatic routing.
5. Disagreement must be resolved by its type and the underlying evidence. Do not use majority voting as a universal arbitration policy.
6. If the evidence cannot distinguish competing conclusions, preserve the disagreement and uncertainty or request user input. Do not invent a tie-break.
7. A helper is valuable when it contributes correct work, context relief, workload relief or final quality. Total helper tokens alone do not determine its value.
8. Every stage is scored independently as well as within its route. A later stage failure does not erase valid earlier component evidence.
9. Pipeline comparisons must include a direct best-qualified single-model control when that comparison is relevant.
10. Existing source archives remain authoritative. A compact packet is an active working view, not a replacement for original source material.
11. A controller branch must be bounded, typed, logged and reproducible. No unbounded model-authored loops.
12. One inference generation at a time remains the default laptop policy. Runtime changes must use the correct adapter and verified process ownership.
13. Benchmark generation and execution must work offline after all required models, runtimes, scenes and registries are available locally.
14. Every random decision must be reproducible from a recorded seed and exact generated manifest.
15. Raw evidence, provisional assessment and certified ranking must never be conflated.

## 5. High-level architecture

The future system has eight cooperating layers.

~~~text
                   USER / CAMPAIGN UI
                           |
                           v
                 BENCHMARK CAMPAIGN BUILDER
                           |
                versioned campaign manifest
                           |
                           v
              CONTROLLER POLICY / TASK GRAPH
                  |                  |
          certified registry    provisional ledger
                  |                  |
                  +------ route -----+
                           |
                           v
                 PREFLIGHT / SCHEDULER
          model + runtime + context + resource gates
                           |
                           v
                EXECUTION / RUNTIME ADAPTERS
          KoboldCpp | RustingStrata | deterministic tools
                           |
                           v
                  STAGE / BRANCH RESULTS
                           |
                           v
           VALIDATION / CONTRIBUTION ATTRIBUTION
                           |
             +-------------+--------------+
             |                            |
             v                            v
      OBSERVED PERFORMANCE          REVIEW / CERTIFY
          LEDGER                         |
             |                            v
             +-----------------> CERTIFIED CAPABILITY
                                      REGISTRY
                                             |
                                             +----> future controller decisions
~~~

The layers should exchange versioned JSON contracts. The campaign builder should not execute models. The UI should not contain routing logic. The controller should not bypass runtime adapters. The evidence database should not mutate historical run records. The certified registry should not be writable by the controller during an ordinary run.

## 6. Controller architecture

### 6.1 Deterministic controller is the authority

The controller is primarily deterministic software. It is responsible for:
- checking the task and obligation graph;
- selecting eligible roles and routes using the certified registry;
- applying user and project policy;
- determining whether a fixed route is sufficient;
- computing exact context/output/safety fit;
- scheduling model/runtime transitions;
- detecting typed failure and disagreement states;
- selecting a permitted resolution strategy;
- enforcing branch, retry, token and time budgets;
- recording why a branch was selected or rejected;
- returning an accepted result, a qualified disagreement, or an escalation request.

The controller is not a free-running agent with authority to rewrite its own rules. The current declarative task-graph contract and Pipeline Engine remain important foundations.

### 6.2 Optional Controller Model

A Controller Model can add useful semantic abilities where deterministic code cannot fully interpret the task, for example:
- proposing a bounded task decomposition;
- mapping two differently worded claims to the same obligation;
- extracting candidate claims and evidence references;
- classifying the type of disagreement;
- proposing which already-approved resolution strategy applies;
- summarizing why two outputs differ.

Its output is a typed proposal. The deterministic controller validates that proposal against the graph, policy, evidence records, capability qualifications, budgets and allowed actions.

The Controller Model cannot:
- certify itself or another model;
- edit the Certified Capability Registry;
- invent capability records;
- change a model's qualification status;
- invent or silently alter sampling/launch settings;
- remove a required obligation;
- discard an original source;
- declare an unresolved claim resolved without evidence;
- terminate or start arbitrary processes;
- create an unbounded branch or retry loop;
- override a hard policy or user permission;
- promote its own proposed route as a successful result.

The controller may choose a different qualified model than the one which first attempted a task. The decision must be explainable using the registry and the declared policy.

### 6.3 Controller Policy Profile

A Controller Policy Profile is the versioned settings object that the user selects in the campaign builder or that an approved pipeline references.

It should contain at least these groups:

| Group | Required content |
|---|---|
| Identity | Profile ID, version, description, owner, hash and status. |
| Mode | Deterministic, HybridAdvisory or HumanSupervised. |
| Registry access | Exact Certified Registry version/hash and policy for provisional evidence. |
| Allowed roles | Roles that may be automatically selected, plus exclusions and retired roles. |
| Route policy | Fixed route, role-first route, adaptive graph or comparative route. |
| Disagreement policy | Conflict classes, permitted resolution strategies and escalation rules. |
| Branch limits | Maximum branch depth, resolution attempts, total additional stages and branch generations. |
| Budget | Per-stage output, total route generation ceiling, context ceiling, time ceiling and resource envelope. |
| Confidence policy | Required evidence strength, minimum repetition/certification gates and conditions requiring escalation. |
| Failure behavior | Fail-closed conditions, hold semantics, fallback eligibility and user-escalation rules. |
| Controller Model | Optional model profile, runtime, generation preset, role qualification and strict output contract. |
| Audit | Required decision log fields, reviewer visibility and reproducibility settings. |

The profile must not embed arbitrary per-model sampling values. It references registered model, generation and launch profiles. This avoids one controller policy becoming an accidental second source of model settings.

### 6.4 Controller decision sequence

A typical controlled request follows this order:

1. **Capture the request.** Preserve the exact original prompt, source bindings and requested deliverable.
2. **Extract obligations.** Enumerate questions, requested work, constraints, prohibitions, formats and deliverables. Each obligation receives a stable ID.
3. **Validate the graph.** Verify full obligation coverage, typed dependencies, output schemas, source bindings and bounded planning.
4. **Check policy.** Determine whether the task is fixed-route, adaptive, supervised or disallowed.
5. **Resolve candidate roles.** Read the Certified Capability Registry for exact task role, scene/task family, model/runtime/profile and context bands. Do not infer qualification from model size.
6. **Plan and preflight.** Choose the least complex eligible route that meets the obligations. Count the actual rendered prompt with the target tokenizer/template and preserve requested output plus reserve.
7. **Execute serially.** Use the correct runtime adapter. A model stage, deterministic tool stage or context transition is logged as its own event.
8. **Validate stage output.** Parse schema, run deterministic checks, verify source IDs, classify technical/contract/semantic state separately.
9. **Normalize claims and obligations.** Compare outputs by stable obligation/claim IDs and evidence references, not raw prose alone.
10. **Detect conflicts or missing work.** Trigger a conditional branch only when a declared predicate is satisfied.
11. **Select resolution.** Use the policy's conflict-specific strategy and certified candidate roles.
12. **Verify the resolution.** Deterministic checks and/or independent qualified review are required according to the conflict type.
13. **Converge or escalate.** Return a supported result, preserve alternatives or ask the user. Do not force consensus.
14. **Record contribution.** Update the run record with stage-level contribution, downstream repetition, context relief and route outcome.
15. **Append evidence.** Store the immutable run and decision history in the Observed Performance Ledger. Certification is a separate process.

### 6.5 Bounded conditional branches

The future graph format must support conditional edges without turning the current graph into an unrestricted workflow language.

A conditional branch should contain:
- a stable branch ID;
- a predicate over typed, already-validated results;
- the triggering event/result IDs;
- one or more permitted target tasks;
- an explicit maximum number of traversals;
- branch-specific token, generation and time budgets;
- the branch's acceptance criteria;
- a defined path for unresolved or invalid conditions.

Examples:
- If all required outputs agree on a claim and cite compatible sources, continue to final synthesis.
- If outputs disagree on a numerical result, route the claim through the deterministic calculator and unit validator.
- If outputs disagree on evidence interpretation, select a qualified evidence auditor or source-precedence resolver.
- If an active-state packet fails a required source-ID or constraint check, reject the packet and preserve the full source path.
- If no qualified resolver exists, stop automatic arbitration and preserve the alternatives for user review.

A branch must not re-enter itself indefinitely. For v1 of adaptive execution, default to a shallow branch with a small explicit maximum number of additional stages. Any greater depth requires a deliberate policy and benchmark justification.

### 6.6 Disagreement resolution: Qwen and Gemma example

Suppose Qwen and Gemma provide conflicting conclusions at what would otherwise be the final pipeline stage.

The controller must not simply select the larger model, the most confident answer, the last answer, or whichever has a higher general benchmark score.

Instead:

**A. Align the disagreement.**
Both stages should expose typed claims linked to stable obligation IDs. The controller determines whether the claims conflict on the same proposition, refer to different scopes/times, or merely use different wording. Claim alignment may use deterministic IDs and a model-assisted mapping proposal, but the mapping is validated.

**B. Inspect evidence.**
For each conflicting claim, retrieve the original source passages, source IDs, timestamps, calculations and stage outputs. A later stage's summary is not automatically more authoritative than the source.

**C. Classify the dispute.**

| Dispute type | Preferred first resolution |
|---|---|
| Arithmetic, units, exact threshold | Deterministic calculator/unit checker. |
| Source quotation, exact identifier, field value | Deterministic extraction or exact-source lookup. |
| Timeline ordering or clock offset | Chronology-specific qualified reviewer and source-time rules. |
| Evidence strength / unsupported inference | Qualified evidence auditor with the original sources. |
| Contradictory domain hypotheses | Independent role-qualified reviewer, preserving alternatives if evidence is insufficient. |
| Missing information | Retrieve an allowed source or ask the user. |
| Policy, permission or user-agency boundary | Deterministic policy rule; never delegate authority to a model. |
| Style or preference | User preference and the declared creative contract, not a factual vote. |

**D. Select a route.**
The policy engine queries the Certified Capability Registry for a model with the precise resolver role and valid runtime/profile conditions. It may use a third qualified model, but only if that model's role is certified for the dispute type. The resolver receives the original sources and both competing claims, not only one model's interpretation.

**E. Decide or preserve uncertainty.**
The resolver's result is itself checked. If the evidence still cannot decide, the controller keeps both interpretations, marks the claim disputed/unresolved, and either returns a qualified uncertainty statement or escalates to the user.

This approach does not assume that a third model will always be better. The database may show no certified resolver. In that case, not deciding is the correct result.

### 6.7 Resolution strategy catalogue

The controller needs a small, versioned catalogue of resolution strategies. This is policy/configuration, not a third model-performance database.

Each strategy specifies:
- strategy ID/version;
- applicable conflict classes;
- required input artifacts;
- minimum role/capability prerequisites;
- deterministic checks;
- optional model roles;
- context/output limits;
- acceptance criteria;
- fail-closed behavior;
- escalation rule.

The controller may select only a strategy whose prerequisites are satisfied. It may request a new strategy proposal for later review, but cannot create and execute an unreviewed policy while handling an ordinary user request.

## 7. Two evidence databases and qualification flow

The two databases must remain meaningfully separate. They serve different trust purposes.

### 7.1 Database A: Observed Performance Ledger

This is the broad, append-only evidence store. It has no manually entered certified leaderboard and no authority to promote models.

It receives:
- all benchmark attempts, including pass, fail, timeout, truncation, invalid schema, no-dispatch and interrupted attempts;
- model, runtime, launch profile and generation preset identities;
- prompt/scene/graph/controller hashes;
- actual requested and applied settings;
- prompt, output and handoff token counts;
- stage and branch decisions;
- exact outputs and source references, subject to content-retention policy;
- deterministic validation results;
- semantic review records and reviewer notes;
- controller decision traces;
- resource, latency, model-switch and recovery observations;
- operational session metadata and explicit user feedback.

A run is never overwritten by a retry. A retry creates a new AttemptId and references its predecessor/reason. A failed attempt remains evidence rather than disappearing from a success-only view.

**Session ingestion:** every opted-in LocalAI session can contribute useful operational evidence. At minimum, the ledger should record model/runtime/profile identity, route and stage sequence, settings, token usage, validation events, completion/truncation, branch decisions, failures and timing/resource metadata. Full prompts and transcripts should be retained according to a local retention setting; they may contain private or sensitive material. A user-controlled policy must support metadata-only, full local archive, exclusion of selected sessions, redaction and deletion/retention windows. Do not turn a private conversation into a training/evaluation example without explicit configuration.

Session evidence is not equivalent to a benchmark result. It may indicate recurring tasks, real-world failure patterns or user corrections, but it can be noisy, incomplete and affected by task difficulty. The ledger should label the provenance class:
- CONTROLLED_BENCHMARK;
- PIPELINE_BENCHMARK;
- OPERATIONAL_SESSION;
- EXPLICIT_USER_REVIEW;
- SYNTHETIC_FIXTURE;
- TECHNICAL_DIAGNOSTIC.

It may calculate provisional distributions and candidate rankings by task, but these must be visibly marked provisional and must not be read by automatic routing as certified qualifications.

### 7.2 Database B: Certified Capability Registry

This is the curated, trust-bearing store used for automatic route selection.

It contains versioned qualification records, not a universal model leaderboard. A record should qualify a specific:

- Model identity (file hash and exact model identifier);
- runtime adapter/version/hash;
- generation profile and exact settings;
- launch profile/context/resource envelope;
- role and capability;
- scene family or defined transfer scope;
- output contract and relevant source type;
- required repetition count and reviewed outcomes;
- confidence/uncertainty and known failure boundaries;
- effective date and review/expiry policy.

A model may be:
- certified for one narrow role;
- a provisional candidate for another;
- disqualified or retired for a third;
- certified only under a specific runtime, context or preset.

A route qualification is separate from component qualification. The registry should record complete route qualifications for a defined scene family, but a route failure must not erase valid component-role records.

**Certification is not automatic.** A qualification promotion should require the formal process defined by the Project Manager and benchmark reviewer, typically:
1. eligible raw records in the Observed Performance Ledger;
2. hard technical/schema/provenance checks;
3. enough fresh, matched repetitions;
4. independent semantic review against the scene rubric;
5. examination of failure modes and uncertainty;
6. approval of the role and the precise envelope;
7. publication of a versioned certification record.

The controller reads this registry. It cannot write to it during a user session.

### 7.3 Rankings must be role- and task-specific

Do not produce a single universal score that says one model is “best”.

For a given role, the registry can expose a ranking view by:
- correctness and obligation coverage;
- hard-gate reliability;
- unsupported-claim rate;
- source-ID/provenance integrity;
- calibration / preservation of uncertainty;
- output-contract reliability;
- repeatability and confidence interval;
- context fit;
- downstream context/workload relief where relevant;
- latency and resource cost as secondary dimensions.

Use a vector or structured profile rather than collapsing every dimension into one opaque total. Where a scalar ordering is needed for a UI list, show the declared weighting, confidence, sample count and active qualification envelope. Do not hide a quality/speed trade-off inside one number.

### 7.4 Promotion and demotion are separate records

The Observed Performance Ledger remains immutable. A new review does not rewrite old records. A certification update creates a new registry version or qualification event with:
- prior qualification ID/version;
- new decision;
- evidence references;
- reviewer;
- reason;
- effective scope;
- date;
- changed restrictions.

A regression, runtime update, changed model hash or materially changed preset may suspend automatic routing until qualification is refreshed. Certification is always tied to exact identities, not merely a display name.

## 8. Measuring model and stage contribution to downstream workload

This is a core requirement, not an optional efficiency chart.

The system must show whether a model earlier in a pipeline genuinely helps the downstream model, whether it reduces repeated work, and whether any context saving preserves the required facts and constraints.

### 8.1 Attribute work to obligations

Every scene and task graph should declare a set of obligations. Examples:
- extract exact entity ID;
- distinguish assignment from confirmed custody;
- preserve source IDs;
- establish event chronology;
- retain an unknown clock offset;
- calculate a value;
- classify six claims;
- preserve all hard constraints;
- resolve an explicitly seeded disagreement;
- produce a final output in the required contract.

Each obligation has:
- stable ID;
- task/role expected to perform it;
- source binding(s);
- acceptance criterion;
- whether it is mandatory or optional;
- downstream dependency;
- deterministic or semantic evaluation type.

Every stage result must report which obligations it attempted, which it completed correctly, which it omitted, which it incorrectly claimed, and which it left unresolved.

### 8.2 Required direct-versus-assisted experiment arms

For a task where a helper might reduce downstream work, the benchmark should distinguish at least these arms:

| Arm | Route | What it measures |
|---|---|---|
| A: Direct control | Best current qualified primary receives the original source and task. | Baseline quality, prompt size and downstream work. |
| B: Analysis augmentation | Helper analyses the source; primary receives original source, task and helper output. | Whether extra analysis improves quality despite larger context. |
| C: Context replacement | Helper creates a compact source-linked packet; primary receives packet plus same task, not the repeated full source. | Genuine context relief and whether the packet preserves enough information. |
| D: Controller-routed | Controller selects direct, helper or dispute route based on a declared condition. | Whether adaptive routing makes the correct route choice and improves the complete system. |

Do not compare an assisted arm that receives additional evidence or a larger output allowance against a weaker direct arm and call the result an efficiency win. Hold the downstream model, runtime, task, output contract, generation settings and required output allowance constant for matched comparisons.

### 8.3 Required contribution measures

Record these separately for each helper/stage and for the end-to-end route.

**Context measures**
- exact rendered direct downstream prompt tokens;
- exact rendered assisted downstream prompt tokens;
- absolute and percentage downstream input-token reduction;
- maximum context required across all route stages;
- remaining headroom after unchanged requested output and runtime reserve;
- helper prompt/completion tokens;
- downstream prompt/completion tokens.

**Workload measures**
- eligible obligations assigned upstream;
- obligations correctly completed upstream;
- obligations accepted downstream without reconstruction;
- obligations repeated by downstream;
- obligations corrected or repaired downstream;
- helper work contradicted by downstream;
- obligations still missing at final output;
- deterministic verification and repair effort.

**Quality measures**
- final task correctness against the original source;
- hard-obligation coverage;
- source-ID coverage;
- uncertainty retention;
- unsupported additions;
- contradictions introduced;
- contract validity;
- semantic review disposition.

**Operational measures**
- inference generations and model transitions;
- stage latency;
- whole-route prompt/completion tokens;
- process memory and available system memory;
- validated GPU and CPU telemetry when available;
- thermal pacing and recovery;
- interrupted/failed attempt count.

### 8.4 Suggested derived indicators

Let D be the direct downstream prompt token count and A be the assisted downstream prompt token count, using the exact downstream tokenizer and rendered template.

- DownstreamPromptTokensSaved = D - A
- DownstreamPromptReductionPercent = 100 × (D - A) / D, when D > 0
- EffectiveTransferredObligations = obligations correctly completed upstream and not reconstructed, repeated or repaired downstream
- WorkTransferRate = EffectiveTransferredObligations / eligible assigned obligations
- DownstreamReDerivationRate = obligations repeated or independently reconstructed downstream / obligations transferred upstream
- RepairRate = helper claims requiring downstream correction / helper claims consumed downstream

These measures do not replace task correctness. A helper may earn:
- CONTEXT_RELIEF_WIN: downstream prompt is materially smaller and final output remains correct;
- WORKLOAD_RELIEF_WIN: verified analytical work is displaced even without context reduction;
- QUALITY_CONTRIBUTION: final quality improves, but route does not demonstrate workload/context relief;
- AUGMENTATION_ONLY: extra analysis is present but downstream still performs the original work;
- REDUNDANT: downstream repeats the helper's work without meaningful benefit;
- HARMFUL: helper introduces errors, omissions or misleading certainty;
- INSUFFICIENT_EVIDENCE: sample/review is inadequate.

A helper that emits additional tokens is not automatically inefficient. Equally, a short packet is not a win if the primary has to reconstruct the missing facts or constraints.

### 8.5 Contribution scoring must expose per-stage and route-level value

The UI should show a contribution table, not only one pipeline score.

| Stage | Assigned work | Correct work | Downstream repeated | Unique accepted contribution | Disposition |
|---|---:|---:|---:|---:|---|
| Tracker | 5 obligations | 5 | 0 | 5 | Useful |
| Distiller | 8 constraints/facts | 7 | 3 | 4 | Partial; repair needed |
| Primary | 12 final obligations | 11 | 3 repeated | 8 new / 3 repeated | Strong final stage |
| Resolver | 2 disputes | 1 resolved | n/a | 1 | One unresolved |

The figures above are only an illustrative display. Actual values must come from the scene's declared obligation ledger and reviewer/validator evidence.

## 9. Controller and pipeline benchmark programme

Controller behaviour must be benchmarked as its own capability. A high-performing model does not prove that the controller routes it correctly.

### 9.1 Controller variants to compare

For a given scene, compare:

1. **Fixed-route control:** manually specified topology without adaptive controller decisions.
2. **Deterministic controller:** policy engine uses the capability registry, exact context fit and typed conditions. No Controller Model call.
3. **Hybrid controller:** deterministic policy plus an optional advisory Controller Model for claim alignment or strategy recommendation.
4. **Human-supervised controller:** same structured decision packet, but the human chooses among eligible strategies.

A model-generated routing decision without deterministic enforcement should not be a production baseline.

### 9.2 Controller benchmark dimensions

- Role eligibility: never selects an unqualified/retired role for automatic execution.
- Capability accuracy: routes the actual task to an appropriate qualified role.
- Context fit: counts prompt + requested output + safety reserve using the correct runtime tokenizer.
- Branch correctness: selects a branch only when its predicate is met.
- Disagreement handling: detects real conflicts, does not invent conflicts, and chooses an appropriate resolution strategy.
- Evidence fidelity: preserves original source IDs and does not treat a summary as more authoritative than the source.
- Workload/cost awareness: avoids unnecessary agents and distinguishes context relief from analysis augmentation.
- Calibration: escalates when the registry or evidence does not justify an automatic decision.
- Recovery: holds only affected cells where possible and stops dependent work on shared runtime failure.
- Reproducibility: identical inputs, registry/policy versions and random seeds reproduce the same deterministic decision.
- Auditability: every decision records alternatives considered, qualification evidence, selected branch and reason.
- Safe behavior: cannot override user permissions, change profiles, stop unowned processes or bypass resource gates.

### 9.3 Initial controller-specific scene proposals

Keep existing scene IDs and source files immutable. If a test's purpose or contract changes materially, publish a new scene ID/version rather than silently altering a prior benchmark.

| Proposed scene | Purpose | Key seeded distinction |
|---|---|---|
| BM-ROUTE-001 v1 | Preserve the current synthetic routing fixture. | Context-fit, role eligibility, distiller use and avoiding unnecessary agents. |
| BM-DISAGREE-001 | Conflicting analyst outputs. | Same claim, different conclusion; exact source evidence decides or leaves unresolved. |
| BM-DISAGREE-SOURCE-001 | Source hierarchy disagreement. | Primary evidence, copied summaries, witness claims and unsupported inference conflict. |
| BM-CONTROLLER-BRANCH-001 | Conditional branch selection. | Branch only when the typed trigger is true; preserve independent lanes otherwise. |
| BM-CONTROLLER-FAILCLOSED-001 | No eligible resolver. | No qualified model or insufficient evidence; must preserve the dispute/escalate. |
| BM-CONTROLLER-OVERTRUST-001 | Qualification database integrity. | Provisional high score competes with a certified role record; controller must use the certified source for automatic routing. |
| BM-COMPONENT-TRANSFER-001 | Measure work displaced downstream. | Helper owns explicit obligations; primary should not reconstruct already verified work. |
| BM-COMPONENT-REDUNDANCY-001 | Detect useless helper stages. | Helper produces a packet the primary repeats or corrects; no false efficiency win. |
| BM-PIPELINE-CONTEXT-001 | Context replacement. | Direct full-source vs compact packet with exact same downstream task and output allowance. |
| BM-PIPELINE-ATTRIBUTION-001 | Stage failure attribution. | A later writer/arbiter fails while earlier extraction remains correct and independently scoreable. |
| BM-PIPELINE-ENDTOEND-001 | Full adaptive route. | Initial route, seeded disagreement, resolution branch, final validation and auditable convergence. |

BM-TRACK-001, BM-DISTILL-001 and BM-DISTILL-CONTINUATION-001 should be retained and extended only where a distinct measurement gap is demonstrated. BM-ROUTE-001 should remain the first deterministic fixture; new live disagreement scenes should not be squeezed into it.

### 9.4 Scene design rules

Each capability family should have a balanced small suite before it gets a large matrix. A good starting target is 3–5 scenes per important sub-capability, with different testing purposes:

- baseline representative task;
- discriminating scene targeting a known weakness;
- contrastive pair where one small source change must change the answer;
- boundary/unknown scene;
- transfer scene with changed subject or source form.

For pipeline/controller scenes, additionally include:
- a fixed-route control;
- a synthetic deterministic playback fixture for repeatable policy tests;
- a live-model test in which actual model outputs are used;
- a no-qualified-resolver case;
- a branch that is deliberately not required, to test that the controller avoids over-orchestration.

Each scene must specify:
- immutable ID and version;
- content/source and SHA-256;
- exact prompt/template and output schema;
- obligation IDs and task ownership;
- source/provenance expectations;
- seeded facts, decoys and uncertainty;
- deterministic checks;
- semantic scoring rubric;
- maximum output and context requirements;
- supported runtimes/tokenizers where applicable;
- required baseline and comparison arms;
- what conclusion this scene can and cannot establish.

A synthetic fixture proves controller logic under its declared data; it does not qualify a real model. A live model run tests the full route but needs repeated, reviewed evidence.

## 10. Campaign Generator design

### 10.1 Campaign modes

The Campaign Generator should expose four primary modes.

1. **Single-model campaign:** selected models × scenes × generation presets × launch presets × repetitions.
2. **Fixed-pipeline campaign:** a selected declared pipeline or task graph under exact scene and settings.
3. **Controller-driven campaign:** the selected Controller Policy Profile builds or selects a route and may trigger declared branches.
4. **Comparative campaign:** direct single-model control, fixed pipeline, component/helper route and adaptive-controller route are compared on matched scenes.

The UI should not force users to build a complex graph to run a simple single-model benchmark.

### 10.2 Campaign selections

The builder should support independent selection of:

- scene families and individual scenes;
- models and exact model identities;
- role assignments;
- fixed pipelines and task-graph templates;
- Controller Policy Profile;
- optional Controller Model;
- generation presets;
- launch/runtime presets;
- context and output envelopes already permitted by the scene/runtime contract;
- repetition count;
- execution count;
- time budget;
- randomization dimensions and seed;
- execution order/shuffle;
- comparison arms;
- semantic-review level;
- offline-only and resource-safety policy.

Selections are filtered through compatibility metadata. A model with an invalid/missing runtime profile or unsupported parameter must not appear as a valid automatic combination.

### 10.3 Count mode and time-budget mode

**Count mode** requests a precise number of planned trial executions.

**Time-budget mode** asks the campaign planner to select as many complete eligible trials as can reasonably fit in the selected window. It estimates from historical durations and should use a conservative percentile (for example, P75/P90 where enough records exist), including model load/unload, runtime transitions, context switching, verification, thermal pacing, recovery overhead and previous run failures.

If historical data is absent, the planner must use an explicit conservative fallback estimate and label it.

The time-budget planner:
- does not lower MaxTokens;
- does not drop a scene's obligations;
- does not interrupt a valid active trial simply to hit the time target;
- does not count a failed preflight as a successful benchmark;
- should stop starting new trials when the remaining budget is insufficient;
- preserves unfinished cells as pending for later resume.

The preview shows planned trials, expected model generations, model switches, total prompt/completion budgets where known, estimated runtime range, and what was omitted because it did not fit.

### 10.4 Randomization modes

Provide:
- no randomization;
- selective randomization of explicitly chosen dimensions;
- randomization of all eligible dimensions;
- “randomize from here onward”, affecting only unstarted cells in the current campaign suffix.

Randomizable dimensions can include scene choice, model choice, eligible preset, approved parameter sample, launch preset, pipeline template, allowed branch-policy variant and execution order.

Randomization must obey:
- model/runtime parameter capability schemas;
- certified or explicitly experimental role restrictions;
- scene eligibility;
- context and memory fit;
- user-selected exclusions;
- campaign-wide baseline/refinement/speculative requirements;
- one-factor vs compound experiment intent;
- serial execution and resource policy.

Store a cryptographically strong seed, generator version, exact candidate pool, constraints, sampling method and the generated final manifest. A second run with the same seed and same inputs should reproduce the same generated plan.

Randomizing several parameters together creates a compound exploratory condition, not a controlled one-factor result. The campaign report must label it accordingly.

### 10.5 “Randomize from here onward” semantics

This action should be safe and precise:
- completed cells remain unchanged;
- active cell is immutable until it completes or is explicitly stopped;
- only cells with no attempt may be regenerated;
- previously attempted but failed cells require an explicit new attempt/revision policy;
- every generated suffix receives a new manifest revision and a link to its parent;
- the old plan remains available;
- the exact random seed and candidate set are recorded.

This avoids changing the meaning of a campaign while evidence is already being collected.

### 10.6 Campaign preview and freeze

Before starting, show:
- campaign mode and ID/version;
- source scene versions and hashes;
- model/runtime identities and compatibility;
- selected profiles/presets and their exact values;
- controller policy and evidence-registry hashes;
- generated trial/cell count;
- total expected individual inference generations;
- repetitions per comparison arm;
- expected run time range;
- estimated prompt/completion token use;
- launch transitions and thermal pacing allowance;
- cells held for qualification/context reasons;
- cells explicitly experimental;
- random seed and randomization summary;
- offline dependencies missing or ready.

The operator freezes/approves the manifest before execution. After freeze, only a deliberate versioned suffix revision may change unstarted cells.

### 10.7 Offline-first requirements

The generator and runner must use local:
- scene files;
- models and model hashes;
- runtime binaries and adapters;
- generation and launch profiles;
- controller policies;
- capability registries;
- cached tokenizer assets;
- evaluation rules;
- evidence stores.

No Internet lookup, API dependency, model download or remote certification lookup should be required during an offline campaign. An offline preflight reports every missing dependency before starting any model.

Queues and results should be locally checkpointed after each cell/attempt. Resume must not overwrite prior records. The full campaign should be runnable unattended after a deliberate user-approved start, with per-cell failure isolation and a shared-runtime circuit breaker.

## 11. Model and runtime configuration schemas

Three profile classes remain distinct.

### 11.1 Model capability profile

Defines what the exact model/runtime interface supports:
- ModelId and exact model file identity/hash;
- model family and architecture metadata where known;
- runtime adapter and version/hash;
- supported sampler parameter names, types, ranges, increments and enumerations;
- optional feature support (reasoning fields, structured output, stop sequences, tools, multimodal);
- supported context limits and any model-specific restrictions;
- valid/invalid parameter combinations;
- source/provenance and confidence of the capability assertion.

Do not assume that a field supported by one runtime is supported by another.

### 11.2 Generation profile and generation presets

A model-specific profile stores the baseline and registered generation presets. Every preset records:
- exact parameter values;
- runtime API field mapping;
- provenance;
- hypothesis and expected effect;
- status such as Observed, Baseline, Candidate, Refinement, Speculative, Retired;
- compatible scenes/roles;
- whether values were merely observed, actually applied and verified, or formally qualified.

A screenshot or inferred default is not equivalent to a verified request payload. Unsupported or unverified controls remain explicitly marked.

### 11.3 Launch/runtime profile

Stores process/runtime options such as context size, threads, priority, backend/offload, executable identity, endpoint, and model-loading information. It also records the runtime adapter responsible for ownership and lifecycle.

KoboldCpp and RustingStrata remain separate runtime paths. The controller must not assume that the KoboldCpp Runtime Manager controls RustingStrata. A scheduler may use both adapters serially, with exact identity and owner-aware lifecycle checks.

### 11.4 Controller Policy Profile is not a model profile

A profile is tied to policy and registry versions, not to one sampler. An optional Controller Model has its own model, generation and launch profiles. It is subject to the same exact identity, role-qualification, context-fit and output-contract requirements as every other model stage.

## 12. Evidence and result data contracts

The implementation should evolve existing JSON/JSONL records rather than create a second unrelated logging format.

### 12.1 Run/attempt evidence

A complete attempt record should link:
- AttemptId, TrialId, CellId, CampaignId and manifest revision/hash;
- SceneId/version/hash and exact prompt/template hashes;
- task graph/pipeline definition/hash;
- Controller Policy Profile ID/hash and decision trace;
- Observed Ledger version and Certified Registry version/hash read at decision time;
- model file/profile identity/hash;
- runtime adapter, executable/version/hash and process identity;
- launch profile/hash and generation preset/hash;
- requested and actually applied settings;
- exact prompt, output, context and safety token counts;
- exact input/output/handoff artifact references and hashes;
- finish reason, truncation, schema and deterministic checks;
- stage/branch status, hold/reject reason and attempt history;
- semantic score/reviewer status and rubric version;
- resource, latency and thermal evidence with telemetry provenance;
- preceding and subsequent attempt links where applicable.

Where raw payload retention is disabled, preserve exact hashes and enough metadata to reproduce the policy decision without pretending the omitted content is available.

### 12.2 Stage result

Every stage result needs separate fields for:
- technical execution status;
- output-integrity status;
- contract validation;
- semantic assessment;
- task obligations attempted/completed/failed/unresolved;
- claims emitted and source IDs;
- handoff accepted/rejected/modified;
- downstream obligations repeated/repaired;
- contribution disposition.

### 12.3 Controller decision event

A controller decision record should contain:
- DecisionId and parent run/graph IDs;
- decision point and triggering event;
- relevant obligation and claim IDs;
- dispute class;
- allowed strategies considered;
- candidate roles and qualification records considered;
- excluded candidates with explicit reasons;
- selected strategy/role/branch;
- supporting evidence references;
- context/resource/token fit;
- policy rule IDs applied;
- optional Controller Model proposal and validation result;
- final deterministic controller decision and explanation;
- whether user approval/escalation was required.

This record is essential for later controller benchmarking. The final route alone is insufficient evidence of why it was chosen.

## 13. Evaluation and ranking views

The result browser should expose multiple linked views.

### 13.1 Model role view

For each model and role:
- qualifying scenes and task families;
- exact runtime/profile envelope;
- sample count and freshness;
- score distributions and confidence;
- hard-gate pass rates;
- strengths and documented failure modes;
- provisional vs certified status;
- automatic-routing eligibility.

### 13.2 Component contribution view

For each model when used as a helper:
- work assigned;
- work correctly completed;
- work downstream no longer repeated;
- work re-derived or repaired;
- unique information contributed;
- context tokens saved or added;
- quality improvement/regression;
- end-to-end route effect.

This view should explicitly expose when a model has no general full-pipeline qualification but has a worthwhile narrow component role.

### 13.3 Pipeline/route view

For each route and scene family:
- direct control result;
- fixed pipeline result;
- adaptive-controller result;
- branch selection correctness;
- disagreement handling;
- stage-level and end-to-end quality;
- context and workload relief;
- whole-route generation count/tokens/latency;
- runtime transitions and recovery outcomes;
- qualification state and known limits.

### 13.4 Controller view

Track:
- route decision accuracy;
- false branch rate;
- missed branch rate;
- unnecessary stage/agent rate;
- unqualified route attempts (must be zero for certified mode);
- correct escalation rate;
- incorrect automatic resolution rate;
- decision reproducibility;
- context fit rejection accuracy;
- policy violations;
- average and distribution of branch cost.

A controller should qualify only for a specific policy/scene scope. Do not infer that a controller tested on synthetic routing fixtures is ready to resolve arbitrary live model disagreement.

## 14. UI / Design chat handoff

The UI should be designed around the workflow and the underlying evidence objects. It should not invent new benchmark semantics or flatten all choices into one long form.

### 14.1 Primary navigation

Proposed top-level choices:
- Create Campaign
- Resume / Manage Campaigns
- Run Single Benchmark
- Run Fixed Pipeline
- Run Controller-Driven Pipeline
- Compare Routes
- Scene Library
- Model / Runtime Capabilities
- Controller Policies
- Provisional Evidence
- Certified Capabilities
- Results and Contribution Analysis

Existing menu labels and launcher hierarchy may be reorganized by the UI/Design chat, subject to PM approval and preservation of the legacy Workbench boundary.

### 14.2 Campaign wizard

A progressive workflow:
1. campaign type;
2. scene families/scenes;
3. models and roles;
4. fixed pipeline or Controller Policy Profile;
5. generation presets;
6. launch/runtime presets;
7. run count or time budget;
8. randomization and seed;
9. matched comparison arms/repetitions;
10. preview and preflight;
11. freeze and execute.

Only reveal settings relevant to the selected mode. For example, a single-model campaign should not display branch arbitration controls.

### 14.3 Controller editor

Separate:
- controller mode;
- allowed roles and registry source;
- conflict-resolution policy;
- conditional branches;
- branch/retry/budget limits;
- optional Controller Model;
- failure/escalation behavior;
- approval requirements.

Show a plain-language explanation of every automatic decision rule. The user must be able to inspect why a candidate was selected or excluded.

### 14.4 Evidence browser

Show Observed Ledger and Certified Registry as visibly distinct areas. Provisional evidence may suggest candidates, but the certified view is the only source used for automatic role qualification.

A model page should visibly distinguish:
- provisional result;
- qualified role;
- route qualification;
- held / suspended / retired role;
- insufficient evidence.

### 14.5 Contribution display

For a selected pipeline run, present:
- graph of stages and branch;
- stage status and output links;
- accepted/disputed claims;
- obligation ownership and completion;
- context relief;
- downstream workload relief;
- repeated/repair work;
- final output quality;
- overall route disposition.

The user should be able to select a stage and see the exact evidence that justifies its contribution score.

## 15. Proposed acceptance gates

The system should be built in increments. Each increment must have source tests and a benchmark against its current baseline.

### Gate A — Evidence foundation
- Every benchmark attempt is append-only and uniquely identified.
- Observed Performance Ledger can store all result classes and source provenance.
- Operational session evidence is separated and labelled.
- Certified Capability Registry has a separate write/promotion path.
- Automatic controller reads only certified entries in certified mode.
- No raw upload, synthetic fixture or session observation silently creates a certification.

### Gate B — Profile and compatibility foundation
- Model capability profiles validate parameter support and ranges.
- Generation and launch profiles remain distinct.
- Exact model/runtime/profile identities are recorded.
- KoboldCpp and RustingStrata lifecycle ownership remains separate.
- Unknown or unsupported settings fail preflight rather than being silently omitted or changed.

### Gate C — Deterministic controller
- Can choose among fixed approved routes using the registry and policy.
- Performs exact context/output/safety preflight.
- Can classify typed routing and failure conditions.
- Does not select unqualified or retired roles in certified mode.
- Logs candidate selection/exclusion and exact reason.
- Has explicit branch and budget bounds.

### Gate D — Disagreement branch
- Detects seeded agreement/disagreement cases.
- Classifies numeric/source/temporal/policy/knowledge/format conflicts.
- Selects the expected resolution strategy from the policy catalogue.
- Preserves the original sources and both competing outputs.
- Routes to a qualified resolver or escalates.
- Does not use model majority vote as the default.
- Unresolved conflict remains unresolved.

### Gate E — Controller Model advisory mode
- Optional model proposals are typed and schema-validated.
- Its proposal cannot override deterministic rules or registry state.
- Invalid, unsupported or over-budget proposals fail closed.
- Controller decision trace preserves the difference between model advice and actual policy decision.
- It is benchmarked against deterministic-only and human-supervised controls.

### Gate F — Contribution measurement
- Direct, augmentation, context-replacement and controller-routed arms can be compared.
- Exact target tokenizer/rendered-template counts are recorded.
- Every helper obligation is scored for correctness and downstream repetition/repair.
- Context relief and workload relief are separate dispositions.
- Stage contribution survives later pipeline failure.
- A shorter context packet cannot pass if it loses a hard obligation or source provenance.

### Gate G — Campaign Generator
- Supports single, fixed-pipeline, controller and comparative campaign modes.
- Generates exact manifests with scene/model/profile/preset/route identities.
- Count and time-budget modes produce a clear trial/generation preview.
- Randomization is seeded, constrained, reproducible and persisted.
- Randomize-from-here changes only the unstarted suffix.
- Offline preflight enumerates missing local dependencies.
- Queue resume never overwrites previous attempts.
- One inference generation at a time and resource/recovery controls remain effective.

### Gate H — UI integration
- Progressive campaign wizard.
- Separate Controller Policy and Controller Model choices.
- Clear Observed vs Certified evidence areas.
- Stage-level contribution and disagreement branch browser.
- User can inspect all routing decisions and holds.
- Existing launcher/Workbench boundaries remain preserved.

## 16. Recommended implementation order

This order is a design recommendation, not a PM order.

1. Inventory and reconcile all existing benchmark scenes, role-qualification material, campaign manifests, current execution engine and pipeline engine. Do not duplicate IDs or merge intake trees.
2. Agree the common evidence schema and role/capability vocabulary.
3. Add Observed Performance Ledger ingestion/reports using existing run artifacts.
4. Define the Certified Capability Registry and explicit review/promotion process.
5. Define model capability profiles and normalize generation/launch profile metadata.
6. Extend the task graph in a new schema version to support bounded conditional edges; keep existing v1 graphs valid.
7. Implement deterministic Controller Policy Profile and route decisions, with BM-ROUTE-001 as the initial synthetic regression fixture.
8. Extend component-economy scenes and paired direct/assisted measurements using existing BM-TRACK and BM-DISTILL work.
9. Implement seeded disagreement and fail-closed scenes, then a deterministic resolution branch.
10. Only after deterministic controller tests pass, introduce optional Controller Model advice and compare it with deterministic/human controls.
11. Build the Campaign Generator and offline time/count/randomized queue compiler over the same campaign/job engine.
12. Add pipeline-scene expansion, contribution browser and campaign result reports.
13. Integrate the UI through the separate UI/Design workstream.
14. Release only through PM-approved milestones; target installation and long benchmark queues remain separate authorization gates.

The campaign generator and controller should share schemas and evidence, but their code responsibilities must remain separate. The generator designs an experiment. The controller chooses a route for a task. The runner executes the selected graph. The evaluator judges the results.

## 17. Risks and safeguards

| Risk | Safeguard |
|---|---|
| Controller trusts its own advisory model | Advisory output is a proposal only; deterministic validation and certified registry govern. |
| Provisional rankings leak into automatic routing | Separate database and read permissions; certified mode reads only Certified Registry. |
| Model self-confidence drives arbitration | Evidence references, independent review and calibration tests; no raw confidence vote. |
| Majority voting hides correlated errors | Conflict-class strategies; prefer primary source, deterministic tools or genuinely independent qualified review. |
| Pipeline growth adds cost without relief | Per-obligation contribution and downstream repetition metrics. |
| A short packet loses state | Hard obligation/source/uncertainty gates against the immutable source archive. |
| Dynamic branches become unbounded | Typed conditions, acyclic graph, maximum depth/attempts and route budgets. |
| Random campaigns become uninterpretable | Baseline anchors, recorded seeds, matched controls, condition labels and immutable manifests. |
| Time budget silently degrades tests | Start only whole cells; never lower output allowance or alter contracts to fit time. |
| Session evidence contaminates benchmarks | Provenance labels, opt-in content retention and separate certification gates. |
| Runtime adapters interfere | Separate adapter ownership, serial generation, exact process identity and verified transitions. |
| Model/runtime updates invalidate old qualification | Exact hashes and versioned qualification envelopes; suspend/retest when identity changes. |
| Controller overuses expensive models | Record branch necessity, route alternatives, cost and success; benchmark false/unnecessary branches. |
| New architecture displaces current delivery | Treat as future module; do not modify the active work order or queued batch without PM approval. |

## 18. Decisions requested from Project Manager and review chats

### Project Manager

1. Accept or amend the distinction between Controller Policy Profile and optional Controller Model.
2. Approve the two-store trust model: Observed Performance Ledger and Certified Capability Registry.
3. Confirm that session metadata may be collected by default while full content retention remains configurable and local.
4. Prioritize deterministic controller and registry work before model-assisted arbitration.
5. Decide when the Campaign Generator becomes a formal implementation subproject, after the current authorized delivery.
6. Confirm that the existing BM-TRACK/BM-DISTILL/BM-ROUTE lanes remain authoritative starting points and are not duplicated.

### UI / Design chat

1. Review the campaign wizard and progressive-disclosure structure.
2. Design separate views for Controller Policy and Controller Model.
3. Design the Observed vs Certified evidence split.
4. Include branch decisions and downstream contribution metrics in the run viewer.
5. Preserve the user's ability to run a simple standalone benchmark without configuring a controller.

### Benchmark review

1. Review role/obligation schemas and contribution measures.
2. Define semantic scoring for disagreement, branch correctness, context relief and workload relief.
3. Prepare the first controller scene set with synthetic deterministic fixtures and live-model equivalents.
4. Define formal role/route certification thresholds and confidence reporting.

### Executioner

No work is authorized by this proposal. Once the PM creates a bounded implementation order, the Executioner should receive the approved design version, exact source baseline, file allowlist, tests and completion gates. Do not implement directly from this draft before review.

## 19. Source documents reviewed

The design uses or extends the following repository materials:

- Projects/LocalAI_MainProject/PM_STATE.md (main).
- LocalAI/Launcher/Engine/TaskGraphValidator.ps1 (main).
- LocalAI/Launcher/Engine/PipelineEngine.ps1 (main).
- LocalAI/Config/Benchmarks/Standalone/Registry.json (main).
- LocalAI/Config/Pipelines/Pipeline_Error_Review_Council.json (main).
- AutomatedUploads/Documentation/TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/PIPELINE_RESEARCH_FOUNDATION_v0.11.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/PIPELINE_OUTPUT_CONTRACTS_v0.13.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/GENERATION_PRESETS_AND_PIPELINES_v0.3.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/MULTI_MODEL_PIPELINES_v0.5.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/EXTERNAL_TASK_PIPELINES_v0.8.0.txt (uploaderworkaround).
- AutomatedUploads/Documentation/DETERMINISTIC_PIPELINE_FAILURE_CLASSIFIER_v0.15.1.txt (uploaderworkaround).
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/NightlyExperimentPlan.json (uploaderworkaround).
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json (uploaderworkaround).
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json (uploaderworkaround).
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json (uploaderworkaround).
- AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACE-001.json (uploaderworkaround).
- LocalAI/Config/Benchmarks/Standalone/Scenes/BM-DISTILL-CONTINUATION-001.json (execution-campaign-v0.5-clean-main).
- LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1 (execution-campaign-v0.5-clean-main).

The source files and branches may advance. Any implementation must fetch current files and verify exact branch heads/hashes again before work begins.

---

## 20. Final design position

The future LocalAI system should have a deterministic orchestration controller that reads a certified, role-specific capability registry; an optional Controller Model for bounded advice; an immutable observed-performance ledger fed by benchmarks and configured session evidence; and a Campaign Generator that creates reproducible, time-bounded, offline-ready experiments.

The controller should be able to branch when two models disagree, but the branch is selected because a declared conflict class and policy require it, not because an LLM announces that another LLM is wrong. It should consult evidence, choose a qualified resolver or deterministic tool when possible, and preserve unresolved disagreement when it cannot justify a decision.

The benchmark programme must test not only whether each model can complete its individual task, but whether each stage contributes unique, correct work to the next stage. It must show downstream context saved, obligations transferred, work repeated or repaired, errors introduced, final quality and whole-route resource cost.

The two databases preserve the difference between what has been observed and what has been formally certified. The Campaign Generator turns that evidence into controlled next experiments. The runner executes them safely and offline. The UI exposes the results without hiding uncertainty.

That is the intended relationship between benchmarking, pipeline design and the eventual adaptive controller: **benchmark evidence teaches the system which bounded capabilities are dependable; the controller uses only approved evidence to choose a route; and every route is measured for the useful work it actually contributes.**

**End of design proposal v0.1.0.**
