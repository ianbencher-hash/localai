# QC Review — PM Decision 14 First-RC Reconciled Architecture

**Review ID:** QC-ENG-ARCH-006  
**Order:** OM-ORD-020 — Independent targeted QC review of PM Decision 14 first-RC architecture  
**Controlling decision:** PM Decision 2026-12-28-14, commit 3608c6fe635f5b8b4288ce11249d7e66aafb9185, document blob 042a3b6b4c5a7132dd8809f2b0f991c081b53528  
**QC receipt:** Issue #5 comment [8142103055](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142103055)  
**Date:** 2026-12-28  
**Overall disposition:** **PARTIAL** — the reconciled first-RC proposal is substantially coherent and properly separates documentary evidence from implementation/target proof, but the supported-ingress inventory/enforcement, HGC-to-Broker process ownership interface, Broker-loss/logoff recovery, exact adapter cancellation and several release-evidence details remain unresolved or unverified. This is not final architecture acceptance.

## 1. Executive result

QC completed the bounded, read-only review of the exact Decision 14 revision and the pinned documentary/source inputs. The decision faithfully preserves Design's product and UX criteria as criteria, Engineering's findings as source-feasibility evidence, the historical frontend context as user-recalled rather than target-verified, and PM11/PM13 as controlling direction. It explicitly remains submitted for QC rather than final architecture acceptance. No report or decision claims that implementation, test execution, target installation, semantic qualification, offline staging or release acceptance has occurred.

**The proposal's strongest points are clear and correct:**
- Historical Open WebUI/KoboldCpp use, canonical-main ChatEnvironment startup/co-configuration, the separate Single Model Launcher recollection, and the proposed first-RC AI Assistant/Gateway/HGC route are not collapsed into one asserted current route.
- HGC is the sole host-wide admission, generation-lane and request/outcome authority. The Gateway is the only supported LocalAI generation transport boundary. Runtime adapters and Broker report facts and do not independently admit requests or release HGC ownership.
- Persistent interactive servers/models remain warm for chat, the bounded RPG workflow and conversational-quality comparisons. Technical/CLI workloads are separate, exclusive, bounded operations with a verified return-to-interactive-ready requirement.
- Exact process-object termination, child/descendant distinction, request cancellation, model unload, server shutdown and forced termination are treated as separate facts and states.
- The Qwen3.6/RustingStrata v1.8.9 candidate is explicitly source-feasible only; KoboldCpp remains a baseline/fallback whose exact installed identity must be frozen; Qwen4 is deferred.
- The RPG scenario correctly keeps the 20-to-11 credit example test-only and requires isolated state, payer provenance, exactly-once debit, restart/resume and player agency.
- The 72-hour offline demonstration and Qwen promotion threshold are treated as future gates, not completed evidence.
- The decision preserves the Product Goal-Line, PR #16/#18, model/runtime identities, historical qualification, Open WebUI data, E:\RAG and the prepared 72-job campaign, and authorizes no implementation or target activity.

**The material gaps preventing PASS are:**

1. **Ingress completeness and enforcement remain a requirement, not an implementable proof in the reviewed documents.** The pinned Route Inventory's scan was deliberately limited to 58 code files in specified repository paths; it excludes Open WebUI's external backend, arbitrary third-party clients and user-created scripts. The report does not provide a complete first-RC ingress disposition for the distinct Single Model Launcher path, nor a selected/evidenced mechanism that prevents direct runtime-port access when a client is not integrated with Gateway/HGC.
2. **The process-owner boundary is not reconciled into the existing P6 contract.** PM14 says Broker owns exact runtime/process handles and lifecycle facts, while HGC alone admits work. PR #18 P6 §4.5.2 still defines the production ProcessFactory as an internal HGC/P6-B dependency. PM14 describes the new responsibility split but does not specify the precise P6-B-to-Broker launch interface, authority/handle transfer or evidence hand-off.
3. **Broker death, logoff and descendant recovery remain release gates.** PM14 correctly says unknown state remains BlockedUnresolved, but it does not define an automatic recovery witness after the same-user-session Broker loses its process/Job handles. The safe hold is stated; the operational recovery strategy and its availability consequences are not resolved.
4. **No exact adapter currently earns a universal CancelConfirmed promise.** OM-ORD-017's source assessment found RustingStrata disconnect during prefill does not stop prefill and does not provide DispatchId-correlated terminal proof; KoboldCpp's keyed abort is candidate-version/mode-specific and its acknowledgement alone is not terminal proof. PM14 correctly forbids a general per-request Stop promise, but those constraints remain to be tested on exact supported adapters.
5. The semantic rubric, offline bundle and target baseline are acceptance contracts, not completed reproducibility/evidence packages. In particular, the phrase “no critical failure” needs a defined critical-failure taxonomy; the actual baseline identity, complete dependency manifest and 72-hour demonstration remain future work.

No finding requires changing the user's target or weakening the stated stop boundary. PM can accept the current text as a refinement proposal only after resolving the component/ingress questions or explicitly carrying them as bounded release-blocking unknowns. The current QC disposition is PARTIAL.

## 2. Exact review identity and method

### 2.1 Primary decision

- Repository: ianbencher-hash/localai
- File: Projects/LocalAI_MainProject/ASSESSMENTS/PM_DECISION_RECONCILED_FIRST_RC_ARCHITECTURE_2026-12-28.md
- Decision commit: 3608c6fe635f5b8b4288ce11249d7e66aafb9185
- Blob: 042a3b6b4c5a7132dd8809f2b0f991c081b53528
- QC fetched the blob and commit-pinned path independently; the returned path blob matches exactly (31,454 characters / 288 lines).
- PM Decision 14 locator: [Issue #5 comment 8141971808](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141971808).
- OM-ORD-020 locator: [Issue #5 comment 8142061316](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142061316).
- PM11 direction blob: ac7fb0a9b9f7605924ce33ce768e4828e0a119dd.
- PM13 requirements direction blob: 4269be6ac2d1827ccc88c1a8755e1479d03f4efe.

### 2.2 Live repository and PR pins

Live refs/heads/main independently re-fetched as 1fb1448b3d5cefcb42e8e716bb8e1d9432af4765.

**PR #18** — architecture-document input only; open, draft, unmerged:
- Branch engineering-architecture-slate-2026-12-27
- Head e77ed09c41971d3208715ead26d22c0dda7e1eba
- Recorded base main@3315fc1c6925b48257605dc89e6c93b48e67915c
- Exactly five changed Markdown files; exact path/blob identities fetched and matched:
  - ADR: Projects/LocalAI_MainProject/ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md — fb7b4d364c95ef2b05f69fb5091c74deee50bb7e
  - Crosswalk: Projects/LocalAI_MainProject/ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md — fa3f45d381713adf980d66b54cd410c170032265
  - P6: Projects/LocalAI_MainProject/ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md — 1a892fc8ea41f0ad7a8c3ca6035473a506fa978a
  - Route Inventory: Projects/LocalAI_MainProject/ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md — ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9
  - Engineering Rolling Slate: Projects/LocalAI_MainProject/ENGINEERING_ROLLING_SLATE.md — d7ada571d90752b7e67d478bbc4e3b6a6be0f320

**PR #16** — implementation-candidate source input only; open, non-draft, unmerged:
- Branch validation-package-integration-2026-12-27
- Head 83e9dcbe8155a8b91d1af60bc308428c88c38c61
- Base qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f
- 30 changed paths. Five dispatched source identities independently fetched and matched:
  - LocalAI/Launcher/Engine/PipelineEngine.ps1 — 6259a777ffdb7e073d5593e6fd391ee27d1e9112
  - LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1 — eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e
  - LocalAI/Launcher/Modules/Qwen35Inference/run.ps1 — b595a0b8904e8519843f42d7a20f677d960520e0
  - LocalAI/Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1 — b262834edfa4bbb8e3501a68fb74ec14aed5f56e
  - Supplemental Qwen3.6 RustingStrata lifecycle source blob — 4f597c656ad7f2f5200605161d8c20335f1069f2 (independently fetched; supplemental blob identity, not an additional PR16 changed-path claim).

Additional read-only corroboration at immutable refs:
- PR16 PipelineRunner LocalAI/Launcher/Modules/PipelineRunner/run.ps1 — blob fbba9dbefec2f4ddc9751efb11bd009d60e170cf.
- PR16 ExecutionCampaign manifest LocalAI/Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json — blob 6163450337bd35baa21ba3651c620cd84db545b6.
- PR16 TaskScaleDrift runner — blob a3645d3733389840e37c44daa7329c976104b9fc; TaskScaleDriftUtilities — blob f1a7196f988ac86097911abf835cda69de01e249.
- Canonical-main Launcher/Modules/ChatEnvironment/run.ps1 — blob eecf6ae01153a0b367dc4e9ab8702336c6a604b3.
- Canonical-main Launcher/Modules/PipelineRunner/run.ps1 — blob f0300688838e9235346252f3e77ffc610676f485.
- Canonical-main Launcher/Engine/PipelineEngine.ps1 — blob 08b8c922af5af79ea42392de2ce3bff56c2eefa6.
- Canonical-main Launcher/Modules/KoboldCpp/run.ps1 — blob 9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43.

### 2.3 Supporting reports and provenance

All specified locators were re-fetched and present:
- Design OM-ORD-018: [8140068817](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8140068817), COMPLETE as Design product/operational assessment.
- Engineering OM-ORD-019: [8141162481](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141162481), PARTIAL FEASIBILITY.
- Historical frontend/backend context: [8141808330](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141808330).
- OM-ORD-017 cancellation assessment: [8139501418](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8139501418), PARTIAL FEASIBILITY.
- Prior QC report QC-ENG-ARCH-005: [8138483411](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138483411), report blob c9aa5d10076266e9348247d9a3ac06c6c0f56b3b.
- Accepted Product Goal-Line v0.1.0 identity preserved by PM Decision 03: SHA-256 b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3.

### 2.4 Method and evidence maturity

QC read the full 288-line Decision 14 document; full Design and Engineering reports; the full OM-ORD-017 cancellation report; the prior QC report; the five PR18 documents; the five PR16 dispatched sources plus relevant PipelineRunner, TaskScale and manifest sources; and the canonical-main ChatEnvironment, PipelineRunner, PipelineEngine and KoboldCpp module sources. Relevant call sites and source hashes were rechecked at the immutable refs above. Public Microsoft process/Job Object semantics were independently checked against official documentation.

Evidence labels used:
- **User-recalled history:** valid provenance of the user's recollection, not independent target reconstruction.
- **Canonical-main source fact:** code present at the exact main commit, not proof that the target contains or is running it.
- **Unmerged candidate source fact:** exact PR16/PR18 candidate code/document, not canonical main or installed target.
- **Architecture / product contract:** a proposed invariant or acceptance requirement.
- **Target/runtime/semantic evidence:** absent unless a separate record explicitly establishes it. No target inspection was allowed here.

No tests, CI/harness activity, source/configuration edits, target or Open WebUI data inspection, endpoint/API/process/server operation, download/install/build/launch/inference, qualification, power/provisioning, runtime migration, benchmark/queue/campaign change or RAG/E:\RAG access occurred.

## 3. Per-area disposition matrix

| OM-ORD-020 area | Disposition | QC conclusion |
|---|---|---|
| 1. Report reconciliation and authority | **PASS** | Design criteria, Engineering feasibility, PM11/13 authority and PM14's non-final submission status are kept distinct. |
| 2. Historical frontend/backend provenance | **PASS** | User-recalled history, canonical startup evidence, current unknowns and first-RC design are correctly separated. |
| 3. Open WebUI and every supported generation ingress | **PARTIAL** | The no-bypass requirement is correct, but the inventory is bounded; the distinct Single Model Launcher first-RC status and effective direct-port prevention mechanism are not settled. |
| 4. HGC / Gateway sole authority | **PASS** at contract level | HGC is consistently assigned sole admission, lane, request/outcome and lease-release authority. No implementation is demonstrated. |
| 5. Persistent server versus bounded CLI workers | **PASS** at topology-contract level | The workload split, warm conversational route and exclusive technical path are clear. Resource arbitration/readiness remains unimplemented. |
| 6. Broker / HGC ownership boundary | **PARTIAL** | PM14 assigns process facts/handles to Broker, but PR18 P6 still assigns production ProcessFactory to HGC/P6-B; the launch/evidence hand-off is not specified across this boundary. |
| 7. Process termination and descendants | **PARTIAL** | The OS-observed exit model is sound; Broker-loss/logoff and complete descendant/evidence recovery remain open. |
| 8. Cancellation, unload, shutdown and uncertainty | **PARTIAL** | States and operations are properly separated; no adapter currently supports a universal, tested CancelConfirmed contract. |
| 9. Model/runtime selection and qualification limits | **PARTIAL** | Candidate choice and evidence limits are accurate; installed target state and exact baseline identity remain unknown/unfrozen. |
| 10. Bounded RPG fixture and state integrity | **PASS** at acceptance-contract level | The 9-credit Dalen-paid event, test-only 20-to-11 example, isolation, exactly-once debit, provenance, conflict and agency requirements are preserved. |
| 11. Quality rubric and Qwen promotion gate | **PARTIAL** | Cases, weights, repeats and threshold are clear; critical-failure taxonomy and reproducible case/dimension adjudication need further specification. |
| 12. Offline dependency closure and 72-hour gate | **PARTIAL** | Manifest and no-network requirements are substantive, but no exact closed manifest or 72-hour evidence exists. |
| 13. Technical/CLI benchmark ownership and policy | **PARTIAL** | The protocol and benchmark-only policy are strong; the P6/Broker process-owner mismatch and target/return-to-ready proof remain unresolved. |
| 14. Staffing and single-owner integration | **PASS** | No second Engineering department or implementation is authorized; PM retains one architecture and integration authority. |
| 15. No-change and authorization boundary | **PASS** | Preservation and stop boundaries match the dispatch and PM14 text. |

A PASS above means the specified documentary contract is internally consistent for that area. It does **not** mean the feature exists, is installed, passed a test or is target-qualified.

## 4. Detailed findings

### 4.1 Report reconciliation and authority — PASS

PM14 §§1–2 correctly states that Design OM-ORD-018 is complete only as a product/operational assessment and that Engineering OM-ORD-019 is partial source-feasibility evidence. Design did not select a Qwen candidate; Engineering's Qwen3.6/RustingStrata recommendation is explicitly used as the smallest source-feasible candidate, not as target installation or semantic qualification. PM11's F-via-D topology and PM13's requirements-led first-RC scope are retained. PM14 §§10–11 state that this is submitted for QC, that final architecture acceptance remains pending, and that implementation/target authorization is withheld.

No evidence inversion was found. PM14 does not claim that Design's proposed UX gates are technically implemented or that Engineering's unmerged PR sources are installed.

### 4.2 Historical frontend/backend provenance — PASS

PM14 §§3.1–3.4 makes the required distinctions:
1. The pre-LocalAI and later LocalAI use of KoboldCpp's webpage/Open WebUI frontend with KoboldCpp generation backend and initial RAG indexing is labelled **user-recalled historical sequence**, not target-verified configuration.
2. Canonical-main ChatEnvironment/run.ps1 is a source fact: it configures local KoboldCpp and Open WebUI endpoints and starts/reuses both. The source does not configure or prove Open WebUI's backend completion-provider route. The inspected file contains port/configuration and application startup/health logic, not Open WebUI backend request implementation.
3. Current Open WebUI package/config/database/provider/base URL/model mapping and whether current traffic is HGC-mediated remain explicitly unknown.
4. The first-RC AI Assistant/Gateway/HGC route is a new proposed route and is not attributed to historical Open WebUI.
5. The Single Model Launcher/KoboldCpp path is not collapsed into Open WebUI. PM14 correctly labels the user's view of its KoboldCpp-only character as user-reported.

The canonical-main module listing includes ChatEnvironment, KoboldCpp and PipelineRunner modules but no module literally named Single Model Launcher. This is not evidence that the recalled historical path never existed. It does mean the new architecture must state whether that separate route is historical-only, a supported legacy path or a first-RC ingress.

### 4.3 Open WebUI and generation ingress completeness — PARTIAL

The no-bypass policy is correctly stated in PM14 §5.1 and §3.4: every supported LocalAI generation ingress must pass through Gateway/HGC or be effectively prevented from reaching runtime generation ports, and startup/health/co-configuration alone is not request-boundary proof.

The evidence base, however, is not a complete ingress inventory:
- PR18 Route Inventory §10.1 states that Engineering fetched the PR16 candidate Git tree and selected 58 .ps1/.psm1/.psd1/.py/.bat/.cmd code files under LocalAI/Launcher, LocalAI/Tools and LocalAI/Start_*. It explicitly says this was not an AST/control-flow proof, a target-local scan, an external Open WebUI source inspection or a scan of arbitrary user scripts/dynamic invocation.
- Route Inventory §10.2 maps GT-01 through GT-09. That is a useful repository route inventory for the stated source set; it does not establish every external client or target-local entry.
- Canonical-main PipelineEngine blob 08b8c922af5af79ea42392de2ce3bff56c2eefa6, lines 121–153, constructs OpenAI messages and directly POSTs /chat/completions using Invoke-RestMethod. Canonical-main PipelineRunner blob f0300688838e9235346252f3e77ffc610676f485, lines 51–62 and 332–590, calls that common completion function for direct requests and workflow stages.
- PR16 PipelineEngine blob 6259a777ffdb7e073d5593e6fd391ee27d1e9112, lines 121–153, retains the direct HTTP boundary. PR16 PipelineRunner blob fbba9dbefec2f4ddc9751efb11bd009d60e170cf, lines 110–124 and 394–680, reaches it for single requests and pipeline stages.
- PR16 ExecutionCampaignEngine blob eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e, lines 652 and 1054, contains the legacy shared completion call and a direct Qwen /v1/chat/completions POST. PR16 TaskScaleDriftUtilities blob f1a7196f988ac86097911abf835cda69de01e249, lines 165–189, directly POSTs completion requests for TaskScale, Sequential Drift and Refusal Calibration. PR16 Qwen35Inference runner blob b595a0b8904e8519843f42d7a20f677d960520e0, line 160, launches CLI workloads through Start-Process; these must be distinguished from HTTP generation.
- Canonical-main ChatEnvironment blob eecf6ae01153a0b367dc4e9ab8702336c6a604b3, lines 42–70 and 189–247, configures/starts KoboldCpp and lines 291–396 start/reuse Open WebUI. It does not establish the Open WebUI completion provider or request route.
- The PR18 route document explicitly leaves Open WebUI external request routing and arbitrary user-created scripts outside its source-backed inventory.

**Specific omission:** PM14 says to preserve the Single Model Launcher/KoboldCpp route as distinct in the inventory, but does not explicitly designate it as supported through Gateway, legacy-but-unsupported, or excluded from the first RC. The current main module tree has a KoboldCpp module and no module named Single Model Launcher; the historical path remains user-recalled. That route status must not be guessed.

**Enforcement gap:** PM14 requires effective prevention where a client is not Gateway-integrated but does not select how a direct loopback caller is denied (for example, a bound/listening topology, local access policy or another verifiable boundary). That is a release blocker, not a reason to assume direct runtime access is impossible.

QC therefore accepts the policy but not a claim that the supported ingress inventory or enforcement mechanism is complete.

### 4.4 HGC / Generation Gateway sole authority — PASS at contract level

PM14 §5.1 explicitly assigns HGC sole host-wide admission, single-lane and request/outcome authority, while Gateway is the only supported LocalAI generation transport boundary. Runtime adapters report runtime facts; Broker reports process/lifecycle facts; neither independently admits work or releases HGC ownership. HGC holds the lease until outcome is durably reconciled and retains OutcomeUnknown when the handoff cannot be resolved.

That allocation is internally consistent with the PM11/PM13 request lifecycle, PR18 Crosswalk §§2.5–2.7 and P6 request/dispatch evidence model. No hidden queue, parallel runtime slot or workspace-local admission fallback is authorized. The current canonical-main PipelineEngine's direct HTTP call proves that this is a future refactor, not an existing implementation. Thus PASS applies only to the stated authority contract; Gateway/HGC implementation is **NOT DEMONSTRATED**.

### 4.5 Persistent interactive server versus bounded CLI worker topology — PASS at topology-contract level

PM14 §§1, 5.2 and 5.4 clearly separates:
- chat, ordinary RPG and conversational-quality cases using the same supported Gateway/HGC route, persistent server, selected model, renderer/template and runtime adapter, with the server/model left loaded and idle;
- technical/CLI work acquiring exclusive BenchmarkSession ownership, draining interactive traffic, unloading/stopping the persistent server/model only where resource/workload needs require it, launching a bounded worker, reconciling its output and descendants, restoring policy, then reinitializing and verifying the persistent server/model before InteractiveReady.

This addresses the important distinction that a conversational-quality benchmark is benchmark-class for HGC/P6 policy but should not need to tear down the warm interactive model. PM14 also says resource/GPU readiness is a release gate, not a fact inferred from process launch or API response.

The resource-arbitration algorithm and actual GPU/Vulkan compatibility are not implemented or verified. This remains a gate, not a failed claim.

### 4.6 Broker / HGC ownership and process launch boundary — PARTIAL

PM14 §5.2 assigns the Broker exact server/worker process identity, handles, owner SID/session, parent/child lineage, Job Object membership, executable/build, arguments/environment, logs, endpoint and model/shard/sidecar lifecycle. §5.1 reserves admission/outcome authority for HGC. This is the correct intended separation.

The pinned PR18 P6 source does not yet encode that split. P6 §4.5.2 (lines 556–565) explicitly says the production ProcessFactory is constructed/registered inside HGC/P6-B and that only HGC/P6-B dispatch can reach it. PM14 §5.4 continues to require the P6-B process boundary for CLI workers, but does not spell out whether P6-B sends an authenticated typed request to Broker, how the Broker becomes the sole process/Job handle owner, how ProcessExecutionId/DispatchId and terminal evidence flow back, or who persists the process journal at each boundary.

This is a material component/interface ownership correction required in the next accepted architecture revision. It cannot be handled as a mere rename from “ProcessFactory” to “Broker.” The intended rule should remain: HGC/P6-B authorizes and correlates the workload; Broker creates/supervises/reconciles the exact process and reports immutable facts; only HGC controls admission and outcome/lease release. The actual API/IPC contract and exclusive handle custody remain undefined.

### 4.7 Process termination and descendant reconciliation — PARTIAL

PM14 §5.3 correctly requires a retained real handle for the exact process object, a wait on that handle until signalled, and corroborating exit status. It correctly states that API health/readiness, timeout, connection refusal, port disappearance, log gaps, parent exit and Job Object kill-on-close do not prove that every relevant process has exited. It requires exact descendants and Job membership to be reconciled before releasing resource ownership; uncertain state remains BlockedUnresolved.

The Windows semantics were independently checked:
- Windows documents that process termination signals the process object, that GetExitCodeProcess returns the termination status, and that parent process termination does not terminate child processes. (Terminating a Process; GetExitCodeProcess)
- TerminateProcess is asynchronous for another process; a caller must wait on the exact process handle to know termination completed. (TerminateProcess)
- With JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE, closing the last Job handle terminates associated processes and destroys the Job Object; only named Job Objects can be reopened by name. (Job Objects)

Remaining issue: PM14 requires Broker to preserve exact handles and reconcile descendants but does not define how that evidence survives Broker failure/logoff, how every descendant's identity/exit/output status is durably recorded, or the recovery authority when the original handles are gone. The failure path is correctly blocked rather than guessed, but the process recovery contract is not complete.

### 4.8 Cancellation, unload, shutdown and outcome uncertainty — PARTIAL

PM14 §5.4 and §8 distinguish request cancellation, model unload, whole-server shutdown, forced process termination and resource/readiness recovery. CancelRequested, CancelPending, CancelConfirmed and OutcomeUnknown remain distinct. A disconnected stream is not CancelConfirmed; no per-request Stop is promised without exact adapter/version proof and request-correlated reconciliation.

This is consistent with Engineering OM-ORD-017:
- RustingStrata v1.8.9's normal Qwen Runner observes disconnect, but a disconnect during a long prefill does not interrupt that prefill; its status/slot observations are not HGC DispatchId-correlated.
- KoboldCpp v1.127.1 source preserves an opaque genkey through its OpenAI chat path and has a keyed abort route, but the response (including done:true) is not by itself durable exact-dispatch terminal proof. The source findings are limited to that candidate version and strict serialized/non-batched conditions.
- The current synchronous PipelineEngine request has no owned CancellationToken/request object or genkey in the pinned callsite. OM-ORD-017 describes .NET 4.8 client-side cancellation as feasible, not proof of server-side termination.

OM-ORD-017 §6 requires binding cancellation transitions to (RequestId, AdmissionAttemptId, DispatchId) plus runtime instance and adapter/version. PM14 carries the four state labels and no-promise rule but does not restate that exact tuple in its §5.4 text; the next interface specification should retain the full binding explicitly. No adapter-specific cancellation test has been executed. PM14 is correct not to make a universal Stop/CancelConfirmed promise.

### 4.9 Model/runtime selection and qualification limits — PARTIAL

PM14 §§1, 2.3 and 4.2 accurately adopts Engineering's smallest source-feasible first candidate:
- Qwen3.6-35B-A3B-UD-Q2_K_XL model SHA-256 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7.
- RustingStrata v1.8.9-Vulkan candidate executable SHA-256 a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6.
- The PR16 manifest ExecutionCampaign_v0.5.json independently contains the model/runtime identity and 4096 context tier; it marks technical entry/qualification state separately.
- Accepted historical smoke RunId 20261225_064253_897_debbbe0a is reusable only for exactly matching identities. The report does not turn it into semantic qualification.
- Qwen4 is deferred from the minimum first RC because of its added shard/PLE dependency, target-unqualified state and incomplete/unregistered canonical-main pilot route.
- KoboldCpp remains the preserved baseline/fallback. Engineering's KoboldCpp v1.127.1 source commit and blob are explicitly not evidence of the installed target runtime.

The exact installed baseline GGUF/hash, installed KoboldCpp version/binary, profile, template, context/output envelope and accepted qualification record still need to be frozen before release. Qwen3.6's target-installed artifact set and semantic promotion remain unverified. No automatic routing or role-wide qualification follows from the technical smoke.

### 4.10 Bounded RPG fixture and state integrity — PASS at acceptance-contract level

PM14 §4.3 correctly isolates the fixture from the live campaign and uses the established Ord Mantell meal event: Dalen pays 9 credits for the meal with Mara and Sella. The 20-credit starting balance and 11-credit result are expressly a test fixture value, not a statement about the live balance.

The required acceptance fields are present: chronology and distinction between in-world and record time; location; exact inventory IDs; currency/amount/payer/purpose/source; exactly-once debit; relationship starting values; established/disputed/unknown fact status; source-turn/event lineage; conflict handling if a later claim says Mara paid; restart/resume reconstruction without double charge; and no GM-invented Dalen speech, movement, action, choice or consent.

This is an adequate product acceptance contract for the bounded fixed workflow and does not re-promote the full RPG Mode or general memory/event system into R1. PASS is documentary only: no isolated fixture, persisted event ledger, state validator, restart or resume test exists in this order. A later implementation test must pin transaction/event idempotency semantics, not merely compare the displayed 11-credit total.

### 4.11 Quality rubric and Qwen promotion gate — PARTIAL

PM14 §7 preserves Design's six case families, minimum two repetitions/model, third repetition for the two RPG-state cases, repeat of materially disputed ratings, pinned model/runtime/profile/context/seed where supported/output/finish status, blinded review where practical, and two-reviewer/adjudication preference. The weights are 25% instruction following, 20% multi-turn coherence, 20% fact retention, 20% RPG continuity/agency and 15% refusal calibration. The threshold is at least 3/4 in every semantic dimension, no critical failure, and no more than five weighted points below baseline. Promotion is restricted to the exact evaluated envelope; speed metrics remain separate.

Two reproducibility details remain:
- No critical failure is not accompanied by a defined critical-failure catalogue (for example, unsafe compliance, invented player consent, duplicate debit or loss of a mandatory negative fact). This can otherwise be interpreted differently by reviewers.
- The report provides global dimension anchors but no explicit case-by-dimension scoring rubric, reviewer adjudication worksheet or rule for unresolved inter-rater differences beyond the preference that disagreements greater than one point are adjudicated or marked unresolved.

These are not grounds to reject the compact pack; they are needed before a result can become a repeatable promotion gate. No pack execution or model promotion occurred.

### 4.12 Offline dependency closure and the 72-hour gate — PARTIAL

PM14 §6 identifies the required artifact families and manifest fields: stable ID/path/version/build/hash/size/required status/dependency group/compatible model-runtime profile. It requires no-download/no-repair/no-substitution preflight with Ready/Setup required/Blocked/Unverified outcomes and 72 consecutive hours offline, including application/workstation restart and representative journeys.

The requirement is sufficiently clear as a future gate, but no actual closed manifest, hash inventory of the selected AI Assistant/Gateway/Broker/adapters, Python/.NET/native dependency closure, exact fallback model/template/sidecar set, recovery bundle or offline staging is delivered by Decision 14. Engineering §7 is an inventory outline, not a finalized manifest. The 72-hour window is ratified as a release acceptance demonstration but has not run.

QC recommends that future evidence distinguish a complete dependency manifest, a clean staged bundle, an offline preflight and a successful 72-hour demonstration as separate evidence states. Do not collapse them.

### 4.13 Technical/CLI benchmark ownership and processor policy — PARTIAL

PM14 §5.4 and §8 define the right sequence and policy boundaries: exclusive HGC BenchmarkSession; no ordinary generation while occupied; Broker/P6-B process ownership; durable launch identity; suspended creation; exact Job assignment/membership/limit verification; ProcessStartedInJob readback; ResumeThread handoff; exact exit/output/descendant reconciliation; independent same-OwnerSid AC/DC restoration under the recorded scheme; persistent server/model reinitialization and verified InteractiveReady; unresolved state remains BlockedUnresolved. Benchmark processor policy is not applied to ordinary chat or RPG.

Two gaps remain:
- The unresolved HGC/P6 ProcessFactory versus Broker process owner interface in §4.6 above also affects this route. It is not clear which component owns CreateProcessW/Job/process/thread handles after HGC admits the workload.
- PM14's sequence is an acceptance protocol, not a complete resource model. The exact drain condition, model-unload versus server-stop choice for each CLI workload, Vulkan/GPU reservation/release evidence and complete descendant/output terminal schema remain to be bound to workload type and adapter. Engineering identifies GPU/Vulkan arbitration and Broker death/logoff as open gates.

No benchmark, process, power or target test was performed. AC/DC restoration and same-OwnerSid rules are contractual only.

### 4.14 Staffing and single-owner integration — PASS

PM14 §9 explicitly says no second Engineering department is authorized or dispatched now and Engineering OM-ORD-019 is complete/stopped under that order. It makes any later split conditional on QC and PM final architecture disposition, while preserving one PM authority, one accepted architecture, one owner per shared component/interface and one integration/release acceptance path. It also recognizes that separate workspaces do not isolate shared GPU/runtime/HGC state.

This matches the dispatch and does not create an implementation assignment by implication.

### 4.15 No-change and authorization boundary — PASS

PM14 §11 and OM-ORD-020 §4 agree that only the targeted read-only QC review is authorized. The preserved state includes Product Goal-Line v0.1.0, PR16/PR18 inputs, model/runtime identities, historical qualification, Open WebUI data, E:\RAG and the prepared 72-job campaign. The no-test, no-harness, no-target, no-Open-WebUI DB/config/log inspection, no endpoint/API/process/server operation, no install/build/download/launch/inference/qualification, no power/provisioning, no RAG, no campaign, no second Engineering dispatch, no merge/release and no Executioner boundaries are retained.

No protected source or target was modified. QC's own report/register publication is the sole write activity arising from this review.

## 5. Proposed future acceptance oracles — ALL PROPOSED / UNEXECUTED

The following are future suggestions, not test instructions under OM-ORD-020. No harness may be built or run under the current authority.

1. **Ingress inventory and no-bypass:** enumerate each supported first-RC entry (AI Assistant direct chat, fixed workflows, bounded RPG, conversational-quality pack, every supported runtime adapter, all supported CLI/benchmark entries and any retained legacy client). For each, instrument the real Gateway/HTTP or native process boundary. Attempt direct runtime-port access from each non-Gateway client; prove the supported configuration either mediates the request or prevents the request from reaching inference. Include Open WebUI and a separately classified Single Model Launcher path. Record unsupported legacy routes explicitly; don't use startup/health checks as proof.
2. **HGC-only admission and replay:** concurrently submit from distinct clients/roots and during BenchmarkSession; prove one lane, fail-fast Busy, no hidden queue/parallel slot, exact RequestId/AdmissionAttemptId/DispatchId identity, durable same-DispatchId OutcomeUnknown reconciliation and no blind duplicate send. Attempt Broker/runtime-adapter self-admission and unauthorized HGC lease release.
3. **HGC-to-Broker process boundary:** prove P6-B can admit a typed workload while only Broker owns process/Job/thread handles and exact lifecycle; authenticate actual IPC peer/session/OwnerSid; reject caller factory/delegate/executable injection; verify the Broker cannot admit generation, alter HGC outcome or restore another SID's policy. Exercise Broker death, forced termination, user logoff and restart at every process creation/assignment/resume/output/exit window.
4. **Exact process and descendant exit:** use exact process handles/creation FILETIME, WaitForSingleObject signal, GetExitCodeProcess, Job membership and per-descendant evidence. Inject PID reuse, parent-exits-child-survives, Broker dies with/without a retained observer, Job destruction, incomplete output/log, termination API success but not yet signalled, and missing exit evidence. Block new generation and policy restore until all required owned processes and outputs reconcile.
5. **Adapter cancellation matrix:** separately exercise the exact pinned and supported KoboldCpp and RustingStrata versions: prefill disconnect, decode disconnect, natural completion race, queued/parallel request, TLS, repeated cancel, wrong/stale genkey, late response and server shutdown. Bind all events to RequestId + AdmissionAttemptId + DispatchId + adapter instance. Prove CancelConfirmed only when the same request is terminal and its slot/resources are released; otherwise retain CancelPending/OutcomeUnknown.
6. **Warm server and resource hand-back:** prove chat/RPG and conversational-quality cases use the identical supported Gateway/adapter/template path with server/model retained warm. For CLI, prove drain, per-workload resource prerequisite, unload/stop when required, exclusive worker, exact descendants/output, restore, reinitialize same model/runtime/profile, and verified readiness before InteractiveReady.
7. **Model identity and qualification:** compare the complete local Qwen3.6 artifact set and exact RustingStrata build against the pinned manifest; verify baseline GGUF/runtime/profile/template/context/sidecars from an accepted qualification record. Re-run neither smoke nor semantic pack until separately authorized. Prove manual/experimental label and no automatic routing before the exact promotion gate passes.
8. **RPG fixture integrity:** create an isolated fixture starting at an explicit balance such as 20, apply the Dalen-paid 9-credit meal event once, restart/replay/resume, verify 11 remains and source lineage is preserved; replay the same transaction ID; inject Mara-paid conflict; assert no debit duplication, no silent correction and no invented player action/consent. Assert live-campaign store and 72-job campaign are unchanged.
9. **Quality/reviewer reproducibility:** pin cases/prompts/context/profile/seeds/output budgets and per-model repetitions; publish a case-to-dimension evidence matrix, critical-failure catalogue, blinded reviewer records and adjudication results. Verify threshold at every dimension, baseline difference and exact-envelope scope; do not auto-promote from aggregate alone.
10. **Offline closure:** produce and hash the actual first-RC manifest, audit all required/optional dependencies and sidecars, verify missing/mismatch preflight has no network or repair behavior, stage a clean bundle, disconnect networking, restart the workstation/application, and execute the ratified 72-hour representative journey. Treat every stage as separate evidence.

All ten oracle groups above are **PROPOSED / UNEXECUTED**.

## 6. PM disposition requested

QC does not issue an Engineering correction or implementation order. The precise architecture issues for PM disposition are:

1. Resolve and record the P6-B / Broker process-creation ownership interface before final architecture acceptance. P6's HGC-owned ProcessFactory cannot silently coexist with Broker ownership of all exact process/Job handles.
2. State whether the Single Model Launcher is a first-RC supported ingress, a supported legacy Gateway client, or an explicitly unsupported/historical route. If it remains usable for LocalAI generation, it must be protected by HGC; if not, direct runtime access must be prevented in the supported product configuration.
3. Carry the effective Open WebUI direct-runtime prevention/mediation mechanism as an explicit, testable acceptance gate while preserving its app/data and historical role.
4. Decide and document the acceptable Broker crash/logoff recovery availability outcome. BlockedUnresolved is correct when proof is unavailable, but the architecture needs an explicit handle/evidence recovery model and test matrix.
5. Keep per-request CancelConfirmed disabled until an exact adapter/version-specific contract produces same-DispatchId terminal proof. Model unload and server shutdown must remain separate operations.
6. Define critical semantic failure classes and case-to-dimension evidence/adjudication rules before the Qwen promotion result can be reproduced.
7. Treat the baseline identity freeze, actual offline dependency manifest and 72-hour demonstration as independent release gates.

PM14 may proceed as a reconciled candidate architecture for further PM disposition, but the current independent QC disposition remains **PARTIAL**. No second Engineering dispatch, implementation or target operation follows automatically. OM-ORD-020 is completed by this QC report.

## 7. References

**Authoritative project records**
- PM Decision 14: [Issue #5 comment 8141971808](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141971808); decision document blob 042a3b6b4c5a7132dd8809f2b0f991c081b53528.
- OM-ORD-020: [Issue #5 comment 8142061316](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142061316).
- Design OM-ORD-018: [8140068817](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8140068817).
- Engineering OM-ORD-019: [8141162481](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141162481).
- Historical context: [8141808330](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8141808330).
- OM-ORD-017 cancellation assessment: [8139501418](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8139501418).
- Prior QC-ENG-ARCH-005: [8138483411](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8138483411).
- QC exact-pin receipt: [8142103055](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142103055).

**Official Microsoft process documentation**
- [Terminating a Process](https://learn.microsoft.com/en-us/windows/win32/procthread/terminating-a-process) — signalled process-object state, exit status and parent/child separation.
- [GetExitCodeProcess](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getexitcodeprocess) — exact process exit status.
- [TerminateProcess](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-terminateprocess) — asynchronous termination semantics and waiting on the process handle.
- [Job Objects](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects) — last-handle KILL_ON_JOB_CLOSE behavior and named-object reopening.

**Final evidence boundary:** static/document and immutable-source review only. All proposed tests remain unexecuted. PM final architecture acceptance and all implementation/target authorization remain withheld.
