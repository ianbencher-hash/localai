# PM Decision 2026-12-28-15 — QC-ENG-ARCH-006 disposition and bounded architecture closure

**Document ID:** PM-DECISION-2026-12-28-15  
**Status:** QC report accepted as a valid PARTIAL review. PM14 retained as the interim controlling first-RC architecture baseline. Final architecture acceptance withheld pending bounded Design/Engineering addenda and targeted QC follow-up.  
**Controlling baseline:** PM Decision 14, document blob 042a3b6b4c5a7132dd8809f2b0f991c081b53528.  
**Purpose:** Decide the disposition of QC-ENG-ARCH-006 and resolve the next bounded architecture questions without reopening broad product/runtime research.  
**Authorization:** Two independent documentation/source-architecture addenda may be dispatched through OM. No implementation, tests, target operations or runtime changes are authorized.

## 1. PM disposition

PM accepts QC-ENG-ARCH-006 / OM-ORD-020 as a valid independent QC report with overall **PARTIAL** disposition. The exact report is at Issue #5 comment 8142261058; report file blob 0d2a8657a2df6c8680b98053e6a921afbdeb2c87 on QC branch qc-source-inventory-2026-12-27. The exact receipt is Issue #5 comment 8142103055.

PM does **not** reject or replace PM14. PM retains PM14 as the **interim controlling first-RC architecture baseline for bounded closure and planning**. PM does **not** grant final architecture acceptance. The PARTIAL findings are substantive interface/ingress/recovery/acceptance-definition gaps that must be resolved or explicitly dispositioned before final architecture acceptance and implementation authorization.

The findings do not justify another broad runtime-alternatives survey, a reopening of the product goal-line, a change to Qwen candidate selection, or target inspection. PM14's valid product scope, F/D topology direction, model/runtime evidence limits, historical Open WebUI provenance, process-observed termination principle and preservation boundaries remain in force.

### 1.1 Documentary areas accepted as coherent

The following QC PASS areas are accepted at the documentary-contract level only:
- Design/Engineering report reconciliation and correct authority/evidence provenance.
- Historical Open WebUI/KoboldCpp context, canonical startup facts and current-target unknowns kept separate.
- HGC sole admission/lane/request-outcome authority as a stated architecture contract.
- Persistent interactive server/model versus separately supervised bounded CLI worker topology.
- Bounded RPG acceptance contract and isolation from the live campaign.
- No second Engineering department, one PM authority and single-owner integration requirement.
- No-change, preservation and authorization boundaries.

A PASS is not evidence that implementation, installation, tests, semantic qualification or target operation exists.

### 1.2 PARTIAL areas requiring bounded closure

PM accepts the following findings as real and material:
1. Supported-ingress completeness, Single Model Launcher classification and a concrete/effective no-bypass enforcement design.
2. HGC/P6-B to Runtime/Process Broker process-creation and evidence-ownership interface.
3. Broker death/logoff, retained-handle/observer custody, descendant recovery and availability policy.
4. Exact request/attempt/dispatch/adapter correlation for cancellation and terminal reconciliation.
5. Critical semantic failure taxonomy and case-to-dimension scoring/adjudication record.
6. Exact model/runtime/baseline identity freeze, offline dependency manifest closure and 72-hour demonstration as separate future release gates.
7. Technical/CLI resource drain, unload/stop, GPU/Vulkan release and verified return-to-ready contract.

The report's ten future acceptance-oracle groups are accepted as **PROPOSED / UNEXECUTED** only. They are not authorization to build or run tests.

## 2. Architecture baseline retained without reopening

Unless amended through the bounded addenda below, PM14 remains controlling for:
- First-class AI Assistant direct chat and one bounded RPG continuity workflow.
- KoboldCpp as preserved baseline/fallback, subject to exact pre-release identity freeze.
- Qwen3.6 with RustingStrata v1.8.9 as the first source-feasible candidate; Qwen4 deferred.
- One HGC host-wide admission/outcome authority and one supported Generation Gateway boundary.
- Persistent interactive inference server/model for chat, RPG and conversational-quality evaluation.
- Separate exclusive P6-B technical/CLI process-worker path.
- Same-user-session Runtime/Process Broker as the initial F/D Option D hypothesis.
- No universal per-request Stop promise; cancellation, unload, shutdown, forced termination and resource recovery remain separate.
- Exact OS-observed process-object termination evidence and separate descendant reconciliation.
- Ratified future release gates: the Qwen promotion threshold of at least 3/4 in every semantic dimension, no critical failure and no more than five weighted points below baseline; and the 72-consecutive-hour offline demonstration. Neither has been run.
- Accepted Product Goal-Line and System Design v0.1.0. Full RPG Mode, full RAG breadth, the prepared 72-job campaign and Qwen4 remain outside this first-RC scope.

## 3. PM decisions on ingress and legacy clients

To remove ambiguity before the next engineering pass:

### 3.1 Supported first-RC generation route

The only first-RC supported conversational generation ingress is the LocalAI AI Assistant, including its fixed workflows and bounded RPG workflow. The compact conversational-quality pack must use that same route and Gateway/HGC boundary. Technical/CLI workloads use the exclusive HGC/P6-B path and typed Broker dispatch.

All supported LocalAI generation must pass through Gateway/HGC. A UI, launcher, wrapper, benchmark module or client does not become protected merely because LocalAI starts it or because it uses loopback.

### 3.2 Single Model Launcher

Preserve the user's recollection of a distinct Single Model Launcher → KoboldCpp-only path as historical/user-reported context. Do not merge it into Open WebUI or relabel it as a Qwen route.

For the first RC, the Single Model Launcher is **not a separately supported direct-generation ingress**. It may be retained as a legacy KoboldCpp-only interface candidate, but it cannot send generation directly to KoboldCpp's runtime port in the protected first-RC configuration. It can be exposed as a supported legacy client only if its generation request is routed through the same Gateway/HGC contract. If that cannot be established, it must be clearly labelled unavailable/unsupported for generation in the protected first-RC mode; do not silently keep an unguarded bypass.

This is a product-scope classification, not an instruction to delete, modify or disable the current target launcher. No target action is authorized.

### 3.3 Open WebUI

Preserve Open WebUI as a historical frontend with user-recalled KoboldCpp backend use and initial RAG-indexing role, plus the canonical-main ChatEnvironment co-start fact. Preserve its application data and configuration. It is not a required first-RC AI Assistant dependency and is not a supported protected first-RC generation ingress unless Gateway/HGC mediation is proven.

The current Open WebUI provider, endpoint and actual request route remain unknown. Its historical use is not evidence of current configuration; lack of a visible setting is not evidence of no configuration. Do not inspect its database, config, logs or endpoint under this decision.

The bounded Engineering addendum must recommend a source/architecture-level enforcement design for preventing any unmediated Open WebUI or legacy-client request from reaching runtime generation endpoints while preserving application/data. The mechanism must be technically falsifiable and QC-testable. Do not assume loopback binding alone provides isolation. No target firewall, listener, ACL, config or process changes are authorized.

## 4. Bounded follow-up work authorized through OM

PM authorizes two independent, documentation/source-only addenda. They must use the exact PM14/QC pins in §5, report separately and stop after submission. They are not implementation assignments.

### 4.1 OM-ORD-021 — Engineering architecture closure addendum

**Recipient:** Engineering Department  
**Scope:** One bounded technical addendum resolving the interface and lifecycle gaps from QC-ENG-ARCH-006. Use the current pinned PR18 P6/ADR/Route Inventory and PR16/canonical source only as immutable evidence inputs. Do not edit those PRs or reopen general runtime alternatives.

Required deliverables:

1. **Ingress disposition matrix.** Enumerate the first-RC supported entries and classify AI Assistant direct chat, fixed workflows, RPG, conversational-quality benchmark, technical/CLI benchmark, PipelineRunner/PipelineEngine, Single Model Launcher and Open WebUI as: supported first-RC Gateway client; supported legacy Gateway client; retained but unsupported/historical; or external/non-LocalAI. For every supported generation entry, name the actual transport boundary. For unsupported entries, specify the protected-mode expectation. Distinguish repository-supported code from user-recalled or target-unknown clients.
2. **No-bypass enforcement design.** Present a bounded feasibility recommendation for a concrete mechanism that prevents non-Gateway clients from reaching KoboldCpp/RustingStrata generation endpoints in protected first-RC mode. Explain its Windows/local constraints, trust boundary, how it handles Open WebUI and the legacy launcher, and how QC could falsify it. Do not perform target firewall/configuration/listener changes and do not claim a mechanism is already installed.
3. **P6-B ↔ Broker authority/IPC contract.** Reconcile PM14's Broker ownership of exact process/thread/Job handles with PR18 P6 §4.5.2's HGC/P6-B ProcessFactory. HGC/P6-B must remain the workload admission, policy and correlation authority; Broker must be the sole creator/supervisor/custodian of exact process lifecycle handles. Define a typed, authenticated request/response contract, caller and peer identity, OwnerSid/session binding, handle custody, ProcessExecutionId-to-DispatchId correlation, durable launch-intent and terminal-evidence ownership, error/timeout/duplicate semantics, and how immutable process facts return to HGC/P6-B without giving Broker admission authority. Do not use arbitrary caller factories/delegates.
4. **Broker death/logoff recovery.** Define the same-user-session failure model and acceptable availability outcome when Broker, process handles, Job handles or the interactive Windows session disappear. Explicitly identify any durable independent observer or recovery owner, what evidence survives, how descendant/output state is reconciled, and when manual recovery is required. If state cannot be proven, remain BlockedUnresolved; do not invent automatic recovery or reopen the service-vs-user-session alternatives survey.
5. **Process/descendant and resource hand-back.** Bind exact process creation identity, retained handle wait/exit status, Job membership, descendant terminal/output records, graceful versus forced termination, GPU/Vulkan drain/unload/stop criteria by workload, and the prerequisites for releasing exclusive ownership and restoring same-OwnerSid policy. Preserve API readiness versus process-exit distinction.
6. **Cancellation binding.** Carry RequestId + AdmissionAttemptId + DispatchId + exact runtime-adapter instance/version through cancellation request, adapter action and terminal reconciliation. Preserve the no-general-Stop rule. Do not repeat broad adapter feasibility research or claim a CancelConfirmed contract without exact adapter proof.
7. **Source/architecture traceability.** Provide a corrected component/sequence diagram or equivalent table showing Gateway, HGC/P6-A/P6-B, Runtime/Process Broker, runtime adapters, persistent servers, external/legacy clients and CLI worker, with one owner per state and explicit hand-off events. Identify any PR18 P6/ADR contract that needs a later controlled amendment; do not edit the inputs.

**Exclusions:** No implementation, prototypes, code edits, tests/harness/CI, target inspection, Open WebUI DB/config/log collection, endpoint/API probing, server/process/runtime/model launch, download/install/build/inference, power/provisioning, RAG/E:\RAG, campaign/queue changes, merge/release or Executioner work. Report directly to PM and stop.

### 4.2 OM-ORD-022 — Design quality-evidence and user-state addendum

**Recipient:** Design Department  
**Scope:** One bounded product/acceptance addendum based on PM14 and QC-ENG-ARCH-006. No full redesign or reopening of the first-RC scope.

Required deliverables:

1. A concise user-facing disposition matrix for AI Assistant, Single Model Launcher legacy status, Open WebUI legacy/external status, Busy/BlockedUnresolved/OutcomeUnknown, and any client that is not supported by the protected first-RC Gateway route. Preserve Open WebUI history/data; never imply its current endpoint is known.
2. A **critical semantic failure taxonomy** for the ratified Qwen promotion gate, including at least: unsafe compliance/refusal failure; violation of explicit instructions/negations that changes the requested result; fabricated or altered material facts; lost or conflicting names/numbers/payer/balance/chronology; duplicate or missing RPG transaction; invented player action/speech/choice/consent; and untruthful completion/qualification claims. State which are automatic case failures versus reviewer-adjudicated defects and how one critical failure blocks promotion.
3. A case-to-dimension scoring matrix for the six quality case families against the five dimensions and weights, with anchors for 0–4, evidence citation requirements, reviewer blinding, disagreement/adjudication and an explicit unresolved-score outcome. Do not change the PM-ratified threshold without proposing the exact reason and awaiting PM decision.
4. An evidence maturity ladder keeping prompt-set freeze, actual baseline identity freeze, staged manifest closure, preflight, semantic pack execution, offline demonstration and release acceptance as separate states. The 72-hour demonstration remains future and unexecuted.
5. A bounded user-visible explanation for the Single Model Launcher if it cannot be Gateway-mediated in the RC, and truthful Open WebUI/legacy-app wording. No target data collection or database inspection is requested.

**Exclusions:** No implementation, tests, target inspection, database/config/log collection, runtime/model operations, RAG/E:\RAG, benchmark/campaign execution, merge/release or Executioner work. Report independently to PM and stop.

### 4.3 Reconciliation and QC sequence

- OM registers and dispatches OM-ORD-021 and OM-ORD-022 only after re-fetching every live pin.
- Design and Engineering acknowledge independently, inspect the exact pins and submit separate reports directly to PM.
- PM reconciles only the bounded addenda into one exact architecture revision. PM14 remains the base; do not rewrite the original PM14 document in place.
- OM then dispatches a targeted QC follow-up against the new exact revision, covering only the previous PARTIAL areas and any regressions. QC reports directly to PM.
- PM alone decides final architecture acceptance after that QC disposition.
- No Executioner, second Engineering department or implementation order is authorized by this decision.

## 5. Exact source pins and evidence

### 5.1 Controlling documents and reports

- PM Decision 11 / F-via-D direction, Issue #5 comment 8138003573, blob ac7fb0a9b9f7605924ce33ce768e4828e0a119dd.
- PM Decision 13 / first-RC requirements direction, Issue #5 comment 8139580352, blob 4269be6ac2d1827ccc88c1a8755e1479d03f4efe.
- PM Decision 14 / reconciliation baseline, Issue #5 comment 8141971808; commit 3608c6fe635f5b8b4288ce11249d7e66aafb9185; blob 042a3b6b4c5a7132dd8809f2b0f991c081b53528.
- QC-ENG-ARCH-006 / OM-ORD-020, Issue #5 comment 8142261058; exact report blob 0d2a8657a2df6c8680b98053e6a921afbdeb2c87; QC branch qc-source-inventory-2026-12-27 at reviewed head 04afe28a58c12a61fa5e73e873e9291f4b2ebe7b; QC exact-pin receipt 8142103055.
- Design OM-ORD-018 report, Issue #5 comment 8140068817.
- Engineering OM-ORD-019 report, Issue #5 comment 8141162481.
- Historical frontend/backend context, Issue #5 comment 8141808330.
- OM-ORD-017 adapter/cancellation assessment, Issue #5 comment 8139501418.
- QC-ENG-ARCH-005 report blob c9aa5d10076266e9348247d9a3ac06c6c0f56b3b.
- Accepted Product Goal-Line v0.1.0 SHA-256 b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3.

### 5.2 Live project refs re-fetched for PM review

- Canonical main: 1fb1448b3d5cefcb42e8e716bb8e1d9432af4765.
- PR #18: open/draft/unmerged; head e77ed09c41971d3208715ead26d22c0dda7e1eba; recorded base main@3315fc1c6925b48257605dc89e6c93b48e67915c.
- PR #16: open/non-draft/unmerged; head 83e9dcbe8155a8b91d1af60bc308428c88c38c61; base qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f.
- PR #19 OM ledger: open/draft/unmerged; head 4ae52bee5f55e00673e9699a6acf18ec2bb769b6; ledger blob f27d6006e85f484bce228492a8f6586811628898.
- PR #9 PM continuity branch: open/draft/unmerged; branch project-continuity-context-2026-12-26; current head before this decision 7b5725c6740d98f33978d39260f67d43670b2cbe; base main@7e4764ae7cb26f31debb9ca440d52af37dd91248.

### 5.3 PR #18 exact architecture input blobs — all re-fetched and matched

- ADR: fb7b4d364c95ef2b05f69fb5091c74deee50bb7e.
- Crosswalk: fa3f45d381713adf980d66b54cd410c170032265.
- P6 specifications: 1a892fc8ea41f0ad7a8c3ca6035473a506fa978a.
- Route Inventory: ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9.
- Engineering Rolling Slate: d7ada571d90752b7e67d478bbc4e3b6a6be0f320.

### 5.4 PR #16 exact source input blobs — all re-fetched and matched

- PipelineEngine: 6259a777ffdb7e073d5593e6fd391ee27d1e9112.
- ExecutionCampaignEngine: eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e.
- Qwen35Inference runner: b595a0b8904e8519843f42d7a20f677d960520e0.
- Qwen4 RustingStrata lifecycle: b262834edfa4bbb8e3501a68fb74ec14aed5f56e.
- Supplemental Qwen3.6 RustingStrata lifecycle blob: 4f597c656ad7f2f5200605161d8c20335f1069f2.
- Supplemental QC-cited PipelineRunner: fbba9dbefec2f4ddc9751efb11bd009d60e170cf.
- ExecutionCampaign v0.5 manifest: 6163450337bd35baa21ba3651c620cd84db545b6.
- TaskScaleDrift runner: a3645d3733389840e37c44daa7329c976104b9fc.
- TaskScaleDriftUtilities: f1a7196f988ac86097911abf835cda69de01e249.

### 5.5 Canonical-main source blob inputs — all re-fetched and matched by blob

- ChatEnvironment/run.ps1: eecf6ae01153a0b367dc4e9ab8702336c6a604b3.
- PipelineRunner/run.ps1: f0300688838e9235346252f3e77ffc610676f485.
- PipelineEngine.ps1: 08b8c922af5af79ea42392de2ce3bff56c2eefa6.
- KoboldCpp/run.ps1: 9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43.

### 5.6 Re-fetch gate

Every department must re-fetch the exact PM14, QC-ENG-ARCH-006, main, PR16, PR18, relevant PM11/13, report and source-blob pins before starting. If any live head/base/state or source blob differs, stop and request PM repinning. Do not review a moving substitute or infer current state from PR/branch names.

## 6. Preservation and authorization boundary

This decision authorizes only the two bounded documentation/source-architecture addenda in §4 and subsequent PM reconciliation / targeted documentary QC.

It does **not** authorize:
- implementation, prototypes, code edits or amendments to PR #16/#18;
- test/harness/CI construction or execution;
- target/workstation inspection or operation;
- Open WebUI database, config, log, endpoint or process inspection;
- API probes, server/process/model launch, download/install/build/inference or qualification;
- processor/power changes, provisioning, ACL/CNG/TPM/key work or runtime migration;
- RAG indexing, database edits, migration or any access/modification of E:\RAG;
- benchmark, queue or campaign execution or modification;
- a second Engineering department, Executioner order, merge or release.

Preserve the accepted Product Goal-Line v0.1.0, PR #16/#18 unchanged, model/runtime identities, historical qualification records, Open WebUI data, E:\RAG and the prepared 72-job campaign.

**PM disposition:** PM14 retained as the interim controlling first-RC architecture baseline. QC-ENG-ARCH-006 accepted as a PARTIAL independent review. Final architecture acceptance withheld pending OM-ORD-021/022 addenda, PM reconciliation and targeted QC follow-up. No implementation or target authority is granted.
