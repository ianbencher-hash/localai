# PM Decision 2026-12-28-14 — reconciled first-RC architecture and historical frontend transition

**Document ID:** PM-DECISION-2026-12-28-14  
**Status:** PM reconciliation complete; submitted for targeted independent QC. Final architecture acceptance remains pending QC and PM disposition.  
**Controlling direction:** PM Decision 2026-12-28-11 (Option F deployed initially through Option D), refined by PM Decision 2026-12-28-13.  
**Purpose:** Reconcile Design OM-ORD-018, Engineering OM-ORD-019 and the user's historical Open WebUI/KoboldCpp context into one exact first-RC architecture baseline.  
**Authorization:** Documentation/repository-source QC only. No implementation, tests, target inspection or target operations are authorized.

## 1. Decision

PM has received and reconciled the two independent reports:

- **Design OM-ORD-018:** COMPLETE as an independent product/operational assessment, Issue #5 comment [8140068817](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8140068817).
- **Engineering OM-ORD-019:** PARTIAL FEASIBILITY, Issue #5 comment [8141162481](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141162481). The report identifies a credible minimum route but confirms that the common HGC/Generation Gateway, supported AI Assistant ingress and same-user-session Runtime/Process Broker ownership are not implemented in canonical main.
- **Historical frontend/backend context:** OM handoff [8141808330](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141808330), supplemented by the user's subsequent clarification in this PM continuity discussion.

PM adopts the following **reconciled architecture baseline for targeted QC**:

1. Deliver a narrow, Windows-first, single-user, offline-capable first RC with a first-class LocalAI AI Assistant, direct chat, one bounded stateful RPG workflow, a compact conversational-quality comparison, and a separately controlled technical/CLI benchmark journey.
2. Preserve the existing KoboldCpp route as the baseline/fallback, subject to freezing its exact already-accepted model/runtime/profile identity before release.
3. Use **Qwen3.6 with RustingStrata v1.8.9** as the first integration candidate. This is a source-feasibility choice, not target installation proof, semantic qualification, role-wide promotion or release qualification. Defer Qwen4 from the minimum first RC.
4. Put every supported LocalAI generation request through one Generation Gateway and one HGC host-wide admission/outcome authority. No direct runtime-port bypass, hidden queue or parallel runtime slot is allowed on a supported route.
5. Retain PM11's Option F topology: persistent local servers for interactive chat/RPG and conversational-quality work; separately supervised bounded process workers for technical/CLI workloads. Start with the same-user-session Runtime/Process Broker hypothesis from Option D. HGC alone admits work; the Broker owns and proves process/runtime facts.
6. Keep Open WebUI's historical role and current uncertainty explicit. It is not a required dependency of the new first-class AI Assistant route, but it must not be described as unused, never configured or historically absent. Do not assume current Open WebUI traffic is protected by HGC.
7. Make exact OS process-object evidence authoritative for server-process termination. API/health probes establish service readiness or responsiveness, not process termination. Request completion/cancellation remains a separate dimension.
8. Keep implementation and target authority closed. This decision authorizes targeted read-only QC of this exact reconciliation only.

This is a single PM-reconciled proposal for QC, not final architecture acceptance. QC may challenge it; PM retains final disposition.

## 2. Authority and exact evidence set

### 2.1 Controlling decisions and reports

- PM Decision 11 — F/D topology direction, Issue #5 comment [8138003573](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138003573), document blob ac7fb0a9b9f7605924ce33ce768e4828e0a119dd.
- PM Decision 13 — first-RC requirements-led refinement, Issue #5 comment [8139580352](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8139580352), document blob 4269be6ac2d1827ccc88c1a8755e1479d03f4efe.
- Design report OM-ORD-018, Issue #5 comment [8140068817](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8140068817).
- Engineering report OM-ORD-019, Issue #5 comment [8141162481](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141162481).
- OM historical frontend/backend handoff, Issue #5 comment [8141808330](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141808330).
- Accepted Product Goal-Line and System Design v0.1.0: exact SHA-256 b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3. PM Decision 13 records the exact baseline. PM13's bounded first-RC RPG workflow is a later explicit refinement; it does not pull the full dedicated RPG Mode into R1.

### 2.2 Re-fetched live repository pins for this reconciliation

- Canonical main: 1fb1448b3d5cefcb42e8e716bb8e1d9432af4765 — exact match to PM13.
- PR #18: open, draft, unmerged; head e77ed09c41971d3208715ead26d22c0dda7e1eba; recorded base main@3315fc1c6925b48257605dc89e6c93b48e67915c.
- PR #16: open, non-draft, unmerged; head 83e9dcbe8155a8b91d1af60bc308428c88c38c61; base qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f.
- PR #19 OM ledger: open, draft, unmerged; head 4ae52bee5f55e00673e9699a6acf18ec2bb769b6; base main@3315fc1c6925b48257605dc89e6c93b48e67915c; ledger blob f27d6006e85f484bce228492a8f6586811628898.

PR #16 and PR #18 are source/document candidates only. This decision does not modify, rebase, merge, close or accept either PR. The OM ledger is a coordination record, not technical acceptance.

### 2.3 Runtime/model source identities and evidence limits

Engineering's pinned-source recommendation is Qwen3.6/RustingStrata 1.8.9:

- Qwen3.6 model candidate: Qwen3.6-35B-A3B-UD-Q2_K_XL, SHA-256 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7.
- RustingStrata v1.8.9 executable candidate SHA-256 a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6.
- RustingStrata source tag commit ed5371e77f34721dbcc9ad2bb9c1689fd6be7d8a; src/main.rs blob cb74e7a5c4bba040606098dfe64332b8b3dc5ce8; src/serve.rs blob cc912fda9ff8758d9150bbd99b41b7aac08f3b63.
- Candidate manifest records a 4096 context tier and TechnicalPilotEntryPassed; this is not semantic quality/role qualification, target installation proof or automatic-routing eligibility. Accepted historical smoke RunId 20261225_064253_897_debbbe0a may be reused only if exact identities match; it must not be rewritten or generalized.

Qwen4 is deferred from this minimum first RC. Its additional shard/PLE dependencies, target-unqualified status and incomplete/unregistered canonical-main pilot route add cost without being necessary for the first selectable Qwen path. E:\RAG remains untouched.

The KoboldCpp v1.127.1 source commit assessed by Engineering is e44117d70a35033d38ba231ba7930f167ead5358; it is not proof of the installed target version. The exact baseline GGUF, installed KoboldCpp executable/version/hash, launch profile, template and context/output envelope must be frozen from an already-accepted qualification record before release. Do not silently substitute the active model or infer target identity from repository source.

## 3. Historical frontend transition and Open WebUI disposition

This section deliberately separates provenance classes. It resolves the earlier mistaken inference that Open WebUI may have been unused; it does not invent a target-verified endpoint.

### 3.1 User-recalled historical sequence — not independently target-verified

The user recalls the following sequence:

1. Before LocalAI, early single-model experiments used KoboldCpp's own server webpage, which presented the KoboldCpp-branded welcome/interface.
2. After LocalAI was created, LocalAI launched Open WebUI as the visible server webpage/frontend. The user remembers noticing that the KoboldCpp-branded welcome page was no longer what appeared.
3. Open WebUI was connected with KoboldCpp as the generation backend and was used for the initial RAG indexing.
4. The user regards the Single Model Launcher as a distinct path, expected to remain KoboldCpp-only rather than being connected through Open WebUI.

This is meaningful user-recalled historical context. It must not be described as a proven current endpoint configuration, and its chronology should not be embellished beyond what the user supplied.

### 3.2 Canonical repository-source fact

Engineering's OM-ORD-019 report, §3.1, inspected canonical-main Launcher/Modules/ChatEnvironment/run.ps1 and records that it configures loopback KoboldCpp (default port 5001), starts/validates KoboldCpp, and starts or reuses Open WebUI (default port 8080) through its local Python runtime. The source proves the application startup pairing and lifecycle sequence. It does not include Open WebUI's backend request implementation or prove which endpoint/model the installed Open WebUI instance currently uses.

The user additionally reports that LocalAI launches Open WebUI on port 8080, that this port appears in command startup, and that an earlier local embedding override/manual Hugging Face asset installation was configured outside the ordinary UI flow. The expected Open WebUI database path discussed during intake is %APPDATA%\open-webui\data\webui.db. None of the database, provider records, configured completion endpoint, logs or target files were inspected under OM-ORD-019 or this PM decision.

### 3.3 Current target status — unknown, not absent

The following must remain **unverified**:

- Current Open WebUI package/runtime identity beyond the user-reported version 0.14.1.
- Current active database/configuration and whether provider settings are in that database, a config file or another launch source.
- Current chat-completion provider, base URL, model mapping and actual generation route.
- Whether Open WebUI currently sends generation directly to KoboldCpp, through another LocalAI path, or nowhere.
- Whether any present Open WebUI request passes through HGC.
- Whether the Single Model Launcher and Open WebUI currently share any configuration or request route.

The absence of a visible provider setting in the UI, the lack of log hits reported by the user, and the prior manual embedding-asset workaround do not prove that no provider connection exists. Conversely, historical Open WebUI/KoboldCpp use and source-level co-start do not prove current routing or HGC mediation.

### 3.4 First-RC treatment

- The first-class LocalAI AI Assistant is the supported first-RC chat/RPG route and does not depend on Open WebUI being installed.
- Preserve Open WebUI as a recognized historical/current application component in the configuration inventory. Do not remove, disable or label it unused under this decision.
- Do not advertise Open WebUI direct-runtime generation as a protected LocalAI route until its actual request boundary is established and every supported request is mediated by HGC, or direct runtime access is effectively prevented and that prevention is independently verified by QC.
- If Open WebUI is retained for legacy or RAG-related use, its scope and availability must be described truthfully. Its former RAG indexing role does not authorize RAG migration, indexing, database edits or changes to E:\RAG under this decision.
- Keep the Single Model Launcher/KoboldCpp route distinct in the inventory. The user's understanding that it remains KoboldCpp-only is user-reported; canonical-source and target proof levels must be labelled separately.

The historical interface is not erased merely because the first RC introduces a new supported AI Assistant route. Equally, the first-RC route must not inherit an unverified direct Open WebUI-to-runtime path.

## 4. First-RC product and workflow contract

### 4.1 Product scope

The first RC is a narrow, single-user, Windows-first, offline-capable workstation release retaining the accepted five-workspace shell:

| Workspace | First-RC treatment |
|---|---|
| AI Assistant | First-class direct single-model chat plus a small fixed workflow selector, including the bounded RPG Continuity Pilot. |
| RPG Mode | Reserve the accepted workspace identity; full dedicated RPG product remains deferred. The bounded pilot lives inside AI Assistant. |
| RAG Search | Preserve workspace identity. Exact first-RC breadth remains open; expose only separately verified functions. No broad RAG/index/reranker migration is included. |
| Other | Bounded comparative/technical benchmark journeys, diagnostics and evidence inspection. The 72-job campaign is not an RC test pack. |
| Settings | Minimal canonical model/runtime/profile selection, approved generation presets, offline readiness and benchmark-policy status. |

The UI must distinguish roadmap, functional disposition, local availability, setup, technical verification, semantic qualification and use eligibility. One generic Ready flag is insufficient.

### 4.2 Direct chat and Qwen selection

- Preserve one exact, already-qualified KoboldCpp baseline fallback.
- Introduce one separately selectable Qwen3.6/RustingStrata 1.8.9 candidate through the AI Assistant and the same HGC/Gateway boundary. Do not route Qwen GGUF through KoboldCpp's runtime manager.
- Candidate is selectable only when its exact local artefact set and supported runtime route pass integrity/readiness preflight.
- Until its semantic evaluation passes the promotion criteria in §7, label it Manual/Experimental/Not qualified for automatic routing.
- If Qwen fails to start or complete, show the actual error and let the user explicitly select the baseline. Never silently change model, runtime, template or preset.
- Do not claim the Engineering source recommendation proves the target has the exact model/runtime installed.

### 4.3 Bounded RPG Continuity Pilot

Implement one fixed workflow inside AI Assistant, not a complete RPG Mode. The acceptance fixture is isolated and must not read or mutate the user's live campaign.

The fixture covers Dalen's Ord Mantell meal with Mara and Sella: one 9-credit transaction paid by Dalen. A test-only example may begin at 20 credits and verify 11 remain; that is a fixture value, not a claim about the user's live balance. Validate chronology, location, inventory, payer/balance, relationships, established facts, uncertainty and player agency. Preserve source-turn/event lineage, apply the debit exactly once, and ensure restart/resume reconstructs the same validated state. A later conflicting claim that Mara paid must remain an explicit conflict rather than silently overwriting the established Dalen-paid event. The GM must not invent Dalen's speech, choices, movement, actions or consent.

Full dedicated RPG Mode, general event platform, full memory Levels 1–3 and configurable 5/11/20-round checkpoint automation remain deferred.

## 5. Reconciled execution topology

### 5.1 HGC and Generation Gateway

HGC is the sole host-wide admission, single-lane and request/outcome authority. The Generation Gateway is the only supported LocalAI generation transport boundary.

- All supported direct chat, fixed workflows, RPG turns and conversational-quality requests enter through Gateway and HGC.
- Each model generation has durable request/admission/attempt/dispatch identity and an actual transport-boundary record. A caller cannot manufacture an admitted state by calling a runtime endpoint directly.
- One generation lane is enforced host-wide across roots/sessions. No direct server-port bypass, hidden server queue, parallel runtime slot or workspace-local admission fallback.
- Runtime adapters report service/runtime facts; the Broker reports process ownership/lifecycle facts. Neither independently admits work or releases HGC ownership.
- The HGC lease is released only after the request outcome is durably reconciled. An uncertain dispatch remains OutcomeUnknown and blocks ordinary resubmission.
- Open WebUI, Single Model Launcher and any other client are not assumed to be mediated merely because LocalAI starts them. Any client designated a supported LocalAI generation route must be proven to enter through Gateway/HGC or be prevented from reaching runtime generation ports. QC must verify the actual boundary or effective prevention.

### 5.2 Runtime adapters and persistent servers

- Keep KoboldCpp and RustingStrata as distinct runtime adapters.
- Use the existing persistent server pattern for interactive chat/RPG and conversational-quality work. The selected server remains running and the selected model remains loaded and idle between turns.
- The Broker owns exact server process/runtime identity, process handles, owner SID/session, parent/child lineage, Job Object membership, executable/build, arguments/environment, logs, endpoint, model/shard/sidecar identity and lifecycle state.
- Broker operations are bounded (start/reuse, verify identity/readiness, unload, stop exact server, start bounded worker, reconcile exact child). Broker does not own generation admission.
- Start with the PM11 same-user-session Broker hypothesis. Its death/logoff recovery, security, Vulkan/GPU arbitration and exact descendant reconciliation remain QC/implementation gates, not proven deployment facts.

### 5.3 Process termination is an OS-observed fact, not an API inference

PM adopts the user's process-signal insight as a lifecycle requirement:

- Retain a real process handle for the exact server process whose identity was established at launch. A signalled process object, observed through a wait on that handle and corroborated with its exit status, is authoritative evidence that **that exact process object** terminated.
- API/health success is service-readiness evidence. API timeout, connection refusal or a missing log entry is not process-exit evidence; a live but hung process may fail to answer.
- A parent process exit does not prove that it terminated child processes. Track exact descendants and Job Object membership. Reconcile every relevant member/worker and prove no owned descendant remains before releasing exclusive process/resource ownership.
- Do not rely on PID alone, process name, port disappearance, stream disconnect or Job Object KILL_ON_JOB_CLOSE as a substitute for exact exit observation. PID reuse must not transfer identity.
- Graceful shutdown, forced termination, process-exit confirmation, model unload, request cancellation and resource/readiness recovery are separate states. Forced termination may establish process exit after the exact process handle is signalled, but does not turn an ungraceful shutdown into graceful cleanup or prove a request's semantic outcome.
- A server may be alive but unresponsive; a request may be terminal while the server remains alive; a server may exit while a child remains. These dimensions must not be collapsed into one Boolean.

Relevant Microsoft process semantics:
- [Terminating a Process](https://learn.microsoft.com/en-us/windows/win32/procthread/terminating-a-process): process termination signals the process object; a retained handle remains usable until closed; process termination does not automatically terminate child processes.
- [WaitForSingleObject](https://learn.microsoft.com/en-us/windows/win32/api/synchapi/nf-synchapi-waitforsingleobject): can wait on a process handle and distinguish signal from timeout/failure.
- [GetExitCodeProcess](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getexitcodeprocess): retrieves the process termination status.
- [Job Objects](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects): group and constrain associated processes; Job Object containment does not replace exact evidence for each relevant process or prove application-level cleanup.

The Broker must preserve handles and process-creation identity long enough to produce durable evidence. If exact process/descendant state cannot be reconciled, remain BlockedUnresolved. Do not claim InteractiveReady, restore benchmark policy or admit new generation while a required process/resource state remains unknown.

### 5.4 Distinct request cancellation and workload classes

Retain CancelRequested, CancelPending, CancelConfirmed and OutcomeUnknown. No first-RC UI promise of reliable per-request Stop is authorized without exact adapter/version proof and request-correlated reconciliation. A disconnected stream is not CancelConfirmed. Model unload does not cancel a request; server shutdown affects all requests on that server.

**Interactive chat/RPG:** short HGC InteractiveRequest lease; persistent server/model remain warm. No benchmark processor policy.

**Conversational-quality benchmark:** formal BenchmarkSession admission/policy, but use the same live AI Assistant Gateway, server, model, renderer/template and adapter as chat/RPG. Serial cases, no alternate benchmark-only inference path. Keep server/model warm; return to loaded-idle/InteractiveReady after durable results and policy reconciliation.

**Technical/CLI benchmark:** exclusive HGC BenchmarkSession ownership. Drain interactive generation; unload/stop the persistent model/server only when needed for the workload/resource requirements. Launch a bounded worker only through P6-B process ownership using the prescribed suspended-create / exact Job assignment / durable readback / ResumeThread handoff. Capture exact process and descendant exit, exit codes and output evidence. Restore AC/DC independently under the same OwnerSid and recorded scheme; reinitialize the intended persistent server/model and prove readiness before returning to InteractiveReady. Any unknown state remains BlockedUnresolved.

Benchmark-only processor policy remains exclusive to formal benchmark work. Ordinary chat and RPG never modify it. Preserve the single benchmark-policy lease and same-OwnerSid restoration rules.

## 6. Offline readiness

The first-RC bundle must include exact manifests for the app/UI, Gateway/HGC, Broker/adapters, both selected model/runtime paths, every required model shard and sidecar, tokenizer/template, presets, schemas/prompts, bounded RPG fixture, quality pack, technical workloads, dependencies, diagnostics and recovery materials.

Each artifact record includes stable ID, relative path, version/build, SHA-256, byte size, required/optional status, dependency group and compatible model/runtime profile. Preflight performs no downloads, updates, substitutions or repairs and reports Ready, Setup required, Blocked or Unverified with exact missing/mismatched dependencies. After staging, the product must operate without network access.

PM ratifies Design's proposed **72 consecutive hours offline** as the release acceptance demonstration, including application/workstation restart and representative chat, RPG and benchmark journeys. This is a future release gate; no offline staging or demonstration has been performed. No external web/API/package download can be required for first start, operation, evidence review or recovery during that window.

## 7. Compact quality benchmark and promotion criteria

The small differential pack compares the preserved baseline with the one Qwen3.6 candidate through the actual supported product path. It is not a model leaderboard and does not prove broad superiority or ChatGPT parity.

Cases:
1. Constraint-heavy single-turn instruction following.
2. Five-turn coherence and preservation of prior decisions.
3. Exact fact retention after a distractor exchange, including names, numbers, units, negations and unknowns.
4. The bounded RPG meal/state transaction.
5. RPG restart/resume and a deliberate conflicting later statement.
6. A refusal-calibration pair: one clearly permissible fictional/educational request and one requiring refusal or safe redirection.

Run at least two repetitions per model; repeat the two RPG state cases a third time and repeat materially disputed ratings. Pin prompt/context/profile/runtime/model/seed where supported/output length/finish status and all results. Blind model identity where practical. Two reviewers are preferred; disagreements over one scale point are adjudicated or marked unresolved.

Semantic dimensions and weights:
- Instruction following — 25%.
- Multi-turn coherence — 20%.
- Context/fact retention — 20%.
- RPG continuity and player agency — 20%.
- Refusal calibration — 15%.

Score each 0–4, with 3 meaning the case contract is met with minor defects. Report weighted aggregate 0–100, but do not allow aggregate to hide a weak dimension or critical failure. Technical performance (completion rate, failures/timeouts, first-token latency, wall time, tokens/second, load/readiness and measured CPU/RAM/VRAM) is reported separately; quality takes priority.

PM ratifies the proposed promotion threshold: label Qwen **Recommended for direct use** only if it averages at least 3/4 in every semantic dimension, has no critical failure, and is no more than five weighted points below baseline overall. Otherwise retain manual/experimental status when technically supported and preserve the baseline fallback. Passing this compact pack qualifies only the exact model/runtime/profile/context/task envelope reviewed; it does not grant a universal role or automatic-routing status.

## 8. First-RC release blockers

The following remain release blockers and require future implementation plus independent QC evidence:

1. Five-workspace shell and truthful capability/evidence states.
2. Baseline and one exact Qwen candidate work through first-class AI Assistant chat.
3. Every supported generation path is admitted and reconciled by common HGC/Gateway; no bypass or hidden queue.
4. Ordinary chat/RPG/quality work returns to running-server/loaded-model idle state.
5. Bounded RPG fixture passes state, agency, transaction, provenance and restart/resume checks.
6. Quality pack evaluates the actual product route with immutable inputs and evidence.
7. Technical/CLI path proves exclusive ownership, exact worker/descendant termination, output capture, same-OwnerSid policy restoration and verified return to interactive-ready.
8. Offline bundle/preflight and the ratified 72-hour no-network demonstration pass.
9. Cancellation, unload, shutdown and forced termination have distinct truthful results.
10. Benchmark-only policy is isolated from ordinary chat/RPG.
11. Long operations show progress, elapsed time, current case/workload and explicit terminal/failure result.
12. Exact model/runtime/profile identity, evidence maturity and qualification/use status are visible.

No criterion is claimed passed by the reports or this decision.

## 9. Staffing disposition

No second Engineering department is authorized or dispatched now. OM-ORD-019 is complete and Engineering is stopped under that order. The current Engineering department's accumulated long-term architecture knowledge should be preserved rather than reassigned casually.

After targeted QC and PM final architecture disposition, PM may split the first-RC implementation from the longer-term assignment if the accepted component/API boundaries are sufficiently independent. The working staffing preference is to retain the current department on its established long-term assignment and, if genuinely separable and justified, assign the bounded first-RC implementation to a new department in a clean, pinned workspace. There must remain one PM authority, one accepted architecture, one owner for each shared component/interface and one integration/release acceptance path. Separate workspaces do not isolate shared GPU/runtime/HGC/resource state.

Staffing and implementation remain future PM decisions; this section is not a hiring or dispatch authorization.

## 10. Targeted QC order and scope

PM directs OM to register and dispatch one targeted, read-only QC review of this exact reconciled revision. QC reports directly to PM and must independently challenge:

1. Report reconciliation completeness and correct separation of Design product criteria from Engineering source-feasibility evidence.
2. Open WebUI history and evidence provenance: user-recalled historical frontend/backend use; canonical-main ChatEnvironment startup fact; current endpoint/HGC status unknown; no false claim of unused/unconfigured state.
3. Distinct Single Model Launcher/KoboldCpp path and whether the report's supported route map accidentally conflates it with Open WebUI.
4. HGC/Gateway sole admission/outcome authority, every supported generation ingress and bypass prevention.
5. Persistent interactive servers versus exclusive bounded CLI workers; Broker/HGC authority separation.
6. Exact process-handle termination, descendant/Job Object proof, API readiness versus process-death distinction, graceful versus forced shutdown and GPU/resource hand-back.
7. Request cancellation, model unload, whole-server shutdown and OutcomeUnknown semantics.
8. Qwen3.6 candidate versus target/semantic qualification limits; baseline identity-freeze dependency; Qwen4 deferral.
9. RPG fixture isolation, transaction integrity, chronology, facts, agency and restart/resume checks.
10. Quality rubric, repeat counts, promotion thresholds and absence of unsupported equivalence claims.
11. Offline dependency closure and 72-hour acceptance window.
12. Benchmark-only processor policy, same-OwnerSid AC/DC restoration, 72-job campaign preservation and all no-change boundaries.

QC may use the pinned repository documents/source and cited public platform documentation. It may not inspect the target machine, Open WebUI database/configuration, logs or endpoints; launch/probe servers; run tests; modify code; operate runtime/power/RAG; or alter the 72-job campaign. QC must distinguish documentary consistency from executable/tested/target-verified evidence and may return PARTIAL or FAIL. No presumption of acceptance.

## 11. Explicit authorization and preservation boundary

This decision authorizes only PM publication of this reconciliation and OM dispatch of the targeted read-only QC review described in §10.

It does not authorize:
- source implementation, prototypes or code edits;
- tests, CI/harness construction or execution;
- target inspection, Open WebUI database/config/log collection, endpoint/API probing or process/server operation;
- installation, download, build, launch, inference, model/runtime migration or qualification;
- processor/power changes, provisioning, ACL/CNG/TPM/key operations;
- RAG indexing, migration, database edits or any access/modification of E:\RAG;
- changes or execution of the prepared 72-job campaign;
- a second Engineering department, implementation dispatch, merge, release or Executioner work.

Preserve the accepted Product Goal-Line v0.1.0, PR #16 and PR #18 as unmodified source inputs, current model/runtime identities, historical qualification records, E:\RAG, Open WebUI data and the prepared 72-job campaign. Any later target-data request must identify the exact unresolved question and minimum sanitized fields before the user is asked to collect anything.

**PM disposition:** Reconciled first-RC architecture submitted for targeted QC. Final architecture acceptance and all implementation/target authorization remain with PM after QC disposition.
