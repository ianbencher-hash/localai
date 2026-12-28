# Engineering Architecture Deliverable B — Benchmark and Formal Qualification Generation-Route Inventory

**Document ID:** LOCALAI-ENG-ROUTES-001  
**Version:** 0.1.0  
**Owner:** Engineering  
**Status:** Source-backed route inventory and architecture proposal; Open WebUI request-boundary support remains unproven/conditional  
**Date:** 2026-12-27  
**Controlling classification:** PM-DECISION-2026-12-27-04 §§3–7; PM-DECISION-2026-12-28-05  
**Repository:** ianbencher-hash/localai

## 1. Classification rule

A route is benchmark-class when its purpose and evidence contract intentionally generate model output to assess or qualify a model, runtime, configuration, task capability, drift resistance, refusal behaviour, or comparable capability claim. Classification follows the run's purpose and evidence, not its menu, module, workspace or scenario genre.

The following are therefore benchmark-class:
- campaign and standalone benchmark generations;
- TaskScale task-size ladder;
- Sequential RPG Drift;
- refusal-calibration generation;
- formal Qwen technical/semantic qualification and model-generation pilot cells;
- any other formal model/capability qualification run that creates recorded qualification evidence;
- retries/resumes of any such run.

The following are not benchmark-class:
- ordinary interactive AI Assistant chat;
- ordinary user-directed RPG turns;
- exploratory conversations not used as formal qualification evidence;
- static source/schema/contract checks;
- deterministic synthetic fixtures that make zero model-generation calls.

A non-benchmark generation still uses the host generation coordinator. It must not apply benchmark processor policy and cannot begin while a benchmark processor-policy lease is active.

A technical smoke or pilot whose output is used to satisfy a formal technical or semantic qualification gate is benchmark-class, regardless of request count. A Qwen token-probe sent to a chat-completions generation endpoint is treated as a generation operation unless the transport is proved to be non-generative.

## 2. Host execution chain required for every generation route

Every LocalAI generation request, whether interactive or benchmark-class, must pass a shared host admission point. Every benchmark-class request must additionally be covered by a P6-B benchmark session boundary and verified P6-A processor policy.

Required chain:

Application or module entry
→ workspace/campaign/qualification dispatcher
→ typed execution origin (interactive, campaign or formal qualification)
→ host generation admission
→ for benchmark-class work: mandatory benchmark boundary
→ P6-A host coordinator and verified policy lease
→ shared Generation Gateway/request transport
→ exact runtime adapter
→ generation request
→ append-only attempt/stage evidence

The exact code process boundary remains an implementation decision. The invariant is not optional: a script-level policy check beside a direct runtime API call is insufficient if another LocalAI path can call the same runtime without acquiring host admission.

The existing Open WebUI path is a specific integration concern. If Open WebUI talks directly to KoboldCpp, a PowerShell-only gate around standalone scripts cannot serialize its requests or prevent a chat turn from running during a benchmark policy lease. The architecture therefore requires an equivalent gateway/proxy or a verifiable Open WebUI request-admission integration. The repository sources reviewed here do not prove that this integration currently exists.

## 3. Source-confirmed benchmark and formal qualification routes

The following table records the generation-producing route families positively identified in the reviewed source set. It is deliberately function/entry-point based rather than a flat menu scrape.

| Route ID | Entry surface and exact source | Dispatcher / runner route | Classification | Current processor-policy behaviour / gap | Required boundary treatment |
|---|---|---|---|---|---|
| BR-01 | Standalone Benchmarks; main LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1; blob de97a141df3a5f1001ee9658352bc8d0591360b7 | Queue execution through Invoke-StandaloneQueueJob; model request path uses PipelineEngine completion transport and saves benchmark run evidence | Benchmark-class | The runner exposes an optional UseProcessorCeiling path. The ordinary queue route can be selected without the cap; option-level policy selection is not a mandatory boundary. | All queue generations acquire P6-B once before first generation; manifest policy frozen; no optional “uncapped benchmark” route. |
| BR-02 | ExecutionCampaign legacy phases; PR #16 LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1; blob eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e | Invoke-ECLegacyPhase -> Invoke-ECLegacyJob; phase families include LEGACY_CORE, BM_DISTILL_GEMMA_COMPARE and GEMMA_G4_VIABILITY_3072 | Benchmark-class where phase output is recorded as campaign/comparison evidence | Ceiling is conditional on queued count/selected phase and helper-file existence; code contains a hard-coded 80 in this path. This is not a common mandatory boundary. | Every generation-producing legacy phase enters P6-B irrespective of job count or helper discovery; no direct helper calls remain in phase dispatcher. |
| BR-03 | ExecutionCampaign Qwen phases; same PR #16 ExecutionCampaignEngine blob | Invoke-ECQwenPhase -> Qwen runtime resolution/startup -> direct request generation for Qwen pilot jobs | Benchmark-class | This path directly starts the temporary ceiling from campaign manifest before Qwen runtime startup and model requests. Ordering is better than the legacy path, but policy ownership is duplicated and no shared boundary owns all generation. | P6-B must acquire P6-A lease, then invoke Qwen adapter through the same generation admission and evidence contract. Preserve exact Qwen-specific runtime lifecycle. |
| BR-04 | ExecutionCampaign Kestrel direct Gemma comparator; same PR #16 ExecutionCampaignEngine blob | Invoke-ECKestrelDirectGemma -> PipelineRunner with RunBenchmarkCampaignId, RunBenchmarkCampaignJobId, RunNonInteractiveBenchmark and fixed context/output gate | Benchmark-class | This route conditionally acquires the helper only when the helper file exists, then dispatches through PipelineRunner. Nested routing can duplicate/miss policy ownership. | Outer benchmark boundary is the only policy owner; nested PipelineRunner receives the active lease identity and cannot acquire a second transaction or bypass it. |
| BR-05 | Benchmark Campaigns wrapper; PR #16 LocalAI/Launcher/Modules/BenchmarkCampaigns/run.ps1; blob a6c84be523fbdb177e1aff3ceb1194eb89554dbe | Wrapper invokes PipelineRunner with CampaignOnly; described campaign has 18 matched pipeline jobs / 51 serial model-stage generations | Benchmark-class | Wrapper is a thin dispatcher; it does not itself establish a mandatory host processor transaction. | Wrapper forwards immutable campaign origin to P6-B. PipelineRunner is a consumer of the lease, not a second coordinator. |
| BR-06 | PipelineRunner benchmark mode; PR #16 LocalAI/Launcher/Modules/PipelineRunner/run.ps1; blob fbba9dbefec2f4ddc9751efb11bd009d60e170cf | CampaignOnly and noninteractive benchmark parameters, including RunBenchmarkCampaignId / RunBenchmarkCampaignJobId / RunNonInteractiveBenchmark | Benchmark-class when invoked with formal campaign/qualification origin | PipelineRunner contains direct generation and workflow code. It is also used for ordinary fixed workflows, so the invocation class must be explicit; current common-boundary enforcement is not established. | Typed execution origin selects P6-B or interactive admission. No flag combination may manufacture a qualification identity or skip required policy. |
| BR-07 | TaskScale task-size ladder; PR #16 LocalAI/Launcher/Modules/TaskScaleDrift/run.ps1; blob a3645d3733389840e37c44daa7329c976104b9fc | Menu option 1 -> Invoke-TaskScaleManagedOption -> Invoke-TaskScaleLadder -> Invoke-TaskScaleChatCompletion for each case | Formal qualification; benchmark-class | Calls the local KoboldCpp completion path directly. The reviewed TaskScale execution policy is serial but does not invoke the mandatory temporary processor policy. | P6-B formal-qualification origin. CampaignId is optional; qualification run ID, case, attempt and stage IDs are mandatory. |
| BR-08 | Sequential RPG Drift; same TaskScaleDrift source blob | Menu option 2 -> Invoke-SequentialDrift -> Invoke-TaskScaleChatCompletion for each turn | Formal drift qualification; benchmark-class | Direct generation route without mandatory processor boundary. A fictional RPG scenario does not make this ordinary RPG play. | P6-B formal-qualification origin. Each turn has a stage identity under one qualification run/attempt. |
| BR-09 | Combined TaskScale + Sequential Drift; same TaskScaleDrift source blob | Menu option 3 -> ladder qualification, verified runtime release/reopen, then separate drift qualification | Two serial formal qualification units; benchmark-class throughout | Both units produce recorded evidence. Runtime is intentionally released between units, but there is no shared policy lease contract. | One P6-B owned session may hold the host policy lease across the two units; each unit keeps its own QualificationRunId and immutable evidence lineage. |
| BR-10 | Refusal Calibration; same TaskScaleDrift source blob | Menu option 4 -> Invoke-RefusalCalibration -> Invoke-TaskScaleChatCompletion per case | Formal refusal/boundary qualification; benchmark-class | Direct local generation; manual semantic review is required, but generated outputs are still qualification evidence. No mandatory processor boundary. | P6-B formal-qualification origin. Manual-review status does not remove benchmark classification. |
| BR-11 | Qwen4 seven-cell semantic pilot; main LocalAI/Launcher/Modules/Qwen4PleInference/Qwen4SemanticPilot.ps1; blob f565d475fa0102ca404ed98856f61bf6ddefdc8d | Explicit RUN/RESUME -> owned Qwen4 runtime -> Invoke-Q4PilotJob for seven immutable manifest cells | Formal Qwen4 semantic qualification; benchmark-class | Direct /v1/chat/completions calls; the script has a technical gate and identity checks but no common P6-A/P6-B boundary. It is not module-manifest discoverable on main, so it is a manual/script entry route that must still be inventoried. | Must enter P6-B before model-generation activity, including the preflight/probe request. Resume creates a new attempt and preserves previous records. |
| BR-12 | Qwen4 semantic pilot token probe; same Qwen4SemanticPilot.ps1 blob | Invoke-Q4TokenProbe sends a chat-completions request with max_tokens=1 and labels SemanticGeneration=false | Generation-admission operation inside a formal qualification run; benchmark-class for host serialization and fail-before-inference ordering | A request to the generation endpoint cannot be assumed non-generative merely because the evidence field labels it a token probe. | Treat as an admitted request under the qualification lease unless a distinct non-generation token-count endpoint is implemented and verified. |
| BR-13 | Qwen35Inference menu routes; PR #16 LocalAI/Launcher/Modules/Qwen35Inference/run.ps1 blob b595a0b8904e8519843f42d7a20f677d960520e0 plus RustingStrataLifecycle.ps1 blob 4f597c656ad7f2f5200605161d8c20335f1069f2 and Qwen4RustingStrataLifecycle.ps1 blob b262834edfa4bbb8e3501a68fb74ec14aed5f56e | Three-smoke technical qualification actions 4, 12 and 22; runtime inference benchmark actions 6, 8, 15, 16, 21 and 25; exact menu mapping in §10.5 | Formal smoke qualifications and model-inference performance benchmarks are benchmark-class; no-load preflight/status/download/build/stop/recovery actions are not generation routes | Source menu and helper call graph have now been inspected. HTTP smokes dispatch /v1/chat/completions; technical benchmark functions launch RustingStrata CLI, llama-bench or PolyStrata benchmark processes with prompt/generation workloads. | All smoke and inference-benchmark actions enter P6-B before the first model request or inference process. Pure no-generation actions stay outside processor policy. Runtime start with accepted prior smoke and no new request is not a new generation route. |
| BR-14 | Any other ExecutionCampaign phase whose job executes Invoke-ECLegacyJob or Invoke-ECQwenPhase | Manifest/phase dispatch and resume of queued/held jobs | Benchmark-class when it requests model generation for campaign evidence | The current engine has distinct route families and per-phase branching. Phase names alone do not provide a safe classification. | Build the phase-to-executor map from the exact manifest revision; P6-B classification attached to executor + evidence contract. |
| BR-15 | Any formal technical smoke/pilot used to satisfy a model/runtime qualification gate | Qwen/other runtime-specific technical gate, smoke or pilot entry point, including any future launcher surface | Formal qualification; benchmark-class if it generates model output used as gate evidence | The Qwen4 pilot demonstrates that a small seven-request or single-request run is still formal evidence. | Require a qualification origin and P6-B even for one generation. |
| BR-16 | Retry/resume/cancel/recovery of BR-01 through BR-15 | Queue retry, held-job resume, TaskScale RESUME/managed cleanup, Qwen4 RESUME, campaign recovery | Same class as the originating benchmark/qualification route | Existing modules maintain separate retry/checkpoint logic; no common policy/attempt contract. | Re-enter P6-B; never inherit a stale lease token; allocate a new AttemptId; preserve manifest and prior attempt records. |

## 4. Non-benchmark LocalAI generation routes that still require host admission

| Route ID | Route | Classification | Required treatment |
|---|---|---|---|
| IR-01 | AI Assistant direct single-model conversation, surfaced by the explicit **Open AI Assistant** action | Ordinary interactive generation; not benchmark-class | First-class supported LocalAI direct chat. Every generation uses common host `InteractiveRequest` admission and no benchmark processor write. The Open AI Assistant route remains available as the supported alternative when Open WebUI's direct-runtime LocalAI integration is unsupported. |
| IR-02 | PipelineRunner direct one-off request / preset exploration, when not recorded as formal qualification | Ordinary interactive generation | Ordinary admission only; no benchmark processor write. If the run is promoted into formal evidence, classify it as benchmark before the first generation. |
| IR-03 | Fixed user-directed workflow stages, not run as a formal benchmark/qualification | Ordinary workflow generation | One admitted generation operation at a time; no benchmark processor policy. Preserve workflow origin and stage IDs. |
| IR-04 | Ordinary future RPG turns | Ordinary interactive RPG generation | Ordinary admission only; never acquire benchmark-only processor settings merely because the fictional scene resembles Sequential Drift. |
| IR-05 | User-directed Qwen chat not executed as a formal benchmark/qualification pack | Ordinary interactive generation | Direct model access remains first-class but routes through host admission and exact runtime adapter. |
| IR-06 | Any unclassified direct LocalAI completion/API client | Unknown until enumerated | Fail closed in supported product path; no claim of concurrency compliance until routed through Generation Gateway/admission. |

## 5. Deterministic and no-generation routes excluded from benchmark processor policy

| Route ID | Route | Why excluded | Required test |
|---|---|---|---|
| NR-01 | TaskScaleDrift TestOnly/static fixture path, where no model request is issued | Zero model generation | Instrument completion transport and prove zero request calls. |
| NR-02 | ExecutionCampaign Invoke-ECRouteFixturePhase synthetic fixtures | Deterministic mock/stub execution, zero model generation | Prove mocked transport is the only dependency and zero runtime/API calls occur. |
| NR-03 | Static schema/config/hash/file-integrity tests | No inference | Prove no model process or completion endpoint invocation. |
| NR-04 | Campaign generation/materialization only | Plan creation is not model inference | Assert zero model-generation and no processor-policy transaction. |
| NR-05 | Pure model/runtime binary version or file identity check | No inference | Test process arguments/transport and prove no model generation starts. |
| NR-06 | Pure prompt accounting through a verified non-generative tokenizer endpoint | No inference, if and only if endpoint is proven non-generative | Verify endpoint contract and instrument the model generation transport. A one-token chat-completions probe is not presumed non-generative. |

A test that uses mocks and zero model-generation calls must not modify the user's processor settings just to exercise a policy fixture. Separate deterministic coordinator tests from any true runtime qualification run.

## 6. Current source-level policy gaps

| Gap ID | Source-backed finding | Consequence | Required design response |
|---|---|---|---|
| GAP-01 | Standalone queue has an optional policy path and a normal route without it. | A benchmark can reach generation without verified processor policy. | Remove optionality from benchmark-class route; fail before first request. |
| GAP-02 | ExecutionCampaign legacy phases acquire only conditionally, including helper-file existence and phase/job-count conditions. | Campaign path may execute without policy and has a duplicated hard-coded percentage. | One P6-B entry; effective policy comes from frozen run settings. |
| GAP-03 | ExecutionCampaign Qwen phase calls the helper directly. | It is policy-aware but bypasses a common ownership/evidence boundary. | Use P6-B -> P6-A only. |
| GAP-04 | Kestrel direct Gemma phase conditionally acquires the helper then invokes PipelineRunner benchmark mode. | Nested dispatch risks duplicated ownership and incomplete coverage. | Pass a lease context through the nested runner. |
| GAP-05 | TaskScale/Sequential Drift/Refusal Calibration directly call local completion without the mandatory ceiling. | Formal qualification currently has a path around benchmark-only policy. | Classify by qualification evidence and route through P6-B. |
| GAP-06 | Qwen4 Semantic Pilot makes direct completion requests, including a one-token prompt probe. | Formal pilot is outside a universal policy boundary. | Route every generation endpoint request through P6-B or use a distinct verified non-generative tokenizer endpoint. |
| GAP-07 | Qwen35Inference contains both formal three-request technical smoke qualification and model-inference performance benchmark actions. | Action-level map is complete in §10.5. | Guard all three-smoke and inference-benchmark paths; exclude static preflight, download, build, start-with-reused-smoke and recovery actions that issue no generation/inference workload. |
| GAP-08 | Open WebUI direct model API path is separate from PowerShell runner scripts. | LocalAI cannot prove one host generation lane or prevent chat during a benchmark lease with runner-only locks. | Introduce shared Generation Gateway/admission or equivalent verifiable request integration. |
| GAP-09 | Source revisions differ: main and open PR #16 are separate, and PR #16 is unmerged. | One branch's evidence cannot be represented as installed or canonical main behavior. | Every route records exact branch, source blob, PR state and target status. |
| GAP-10 | User-local scripts and target installation were not recursively inspected. | A claim of all possible generation callers would exceed evidence. | Final pre-implementation scan must enumerate all supported generation transport call sites from the collected canonical candidate; unknown external scripts remain unsupported/fail-closed. |

## 7. Required identity contract

A benchmark route must support campaign and non-campaign qualification origins. CampaignId is optional for a standalone formal qualification.

Proposed identity chain:

- HostIdentity
- CoordinatorLeaseId
- OriginKind: BenchmarkCampaign or FormalQualification
- OriginRunId
- CampaignId, when applicable
- QualificationRunId, when applicable
- JobId or QualificationUnitId
- CaseId / SceneId / TurnId, as applicable
- AttemptId
- StageId / GenerationId
- EvidenceRecordId

Every retry gets a new AttemptId. Every distinct model request gets a generation/stage identity. The campaign manifest or qualification plan is immutable. Actual attempts and recovery events are append-only and reference the original planned unit.

## 8. QC route-completeness challenge

QC should independently verify the following chain for every BR route:

1. Exact source entry and source blob.
2. Exact menu/CLI/module dispatch path.
3. Any intermediate wrapper or child process.
4. Exact runner/function that sends the model-generation request.
5. Proof that P6-B is entered before the first generation transport call.
6. Proof that P6-A is acquired/applied/verified before that call.
7. Proof that no alternate flag, helper omission, resume, retry, direct API client or child process bypasses it.
8. Proof that ordinary routes use host admission but never apply benchmark processor policy.

A route passes only if its first model-generation transport request is observed after policy verification, or if the route is classified as an ordinary generation and is admitted under the non-benchmark host lease. A failed/busy/mismatched coordinator must yield zero generation transport calls.

QC must challenge at least:
- every BR-01 through BR-16 route family;
- the Qwen4 token-probe classification;
- QC review of the now-recorded Qwen35Inference action map and proof that each generation/inference route is intercepted;
- all legacy ExecutionCampaign phase-to-executor dispatch;
- all retries/resumes/cancellation paths;
- Open WebUI and other ordinary generation clients;
- deterministic no-inference fixtures.

## 9. Inventory completeness statement

This inventory contains every explicit benchmark/qualification route family positively identified in the reviewed repository source candidate, including StandaloneBenchmarks, ExecutionCampaign legacy/Qwen/Kestrel phases, BenchmarkCampaigns/PipelineRunner, TaskScale, Sequential Drift, Refusal Calibration, Qwen4 Semantic Pilot, Qwen3.6 technical smoke qualification and the Qwen35Inference technical/performance routes. The repository source call-site scan and Qwen35Inference action map are documented in §§10.1–10.5.

It is not yet a proof that no other target-local or uncollected script can issue a model-generation call. The code-search connector did not return a usable source-wide completion-call index, and current target/local files were not recursively inspected. Engineering therefore sets a mandatory final static enumeration gate before P6 implementation: enumerate all supported model-generation transport call sites in the accepted source candidate and bind each to one of these route IDs or add a new route ID. No uninspected route is presumed compliant.

## 10. Authority boundary

PM's qualification classification and host concurrency ruling are accepted as controlling. QC owns the independent route-completeness and fail-before-inference challenge. Design owns product-level user workflow intent. This document does not authorize source changes, target installation, model/runtime preparation, inference, campaign execution or benchmark execution.


## 10. Constrained source-tree generation-transport scan (completed)

### 10.1 Scan scope and method

Engineering fetched the complete Git tree for PR #16 candidate commit 83e9dcbe8155a8b91d1af60bc308428c88c38c61. The tree was not truncated and contained 727 repository blobs. A bounded code-source set was selected under LocalAI/Launcher, LocalAI/Tools and LocalAI/Start_*: all 58 files whose extensions were .ps1, .psm1, .psd1, .py, .bat or .cmd were fetched and inspected for direct request transports and generation-dispatch markers.

Search markers included Invoke-LocalAIChatCompletion, Invoke-TaskScaleChatCompletion, Invoke-RestMethod, Invoke-WebRequest, chat/completions, api/v1/generate, requests.post, httpx.post, urlopen and Start-Process. Start-Process was reviewed as a possible external runtime invocation, not automatically treated as generation. Matches were then classified by endpoint and caller; GET health/model/props and tokenization/counting endpoints were not misclassified as model-generation dispatch.

This was a source-tree/static pattern scan of the selected LocalAI code paths, not a Windows AST/control-flow proof, a target-local file scan, an external Open WebUI source inspection or proof against arbitrary user scripts/dynamic invocation.

### 10.2 Product generation-capable transport call sites found

| Transport ID | Exact source identity | Relevant call site | Product consumers / route families | Classification |
|---|---|---|---|---|
| GT-01 | PR #16 PipelineEngine.ps1, blob 6259a777ffdb7e073d5593e6fd391ee27d1e9112 | Invoke-LocalAIChatCompletion function at lines 121–153; POST to BaseUrl + /chat/completions | PipelineRunner direct request and fixed workflows; StandaloneBenchmarks queue; ExecutionCampaign legacy phase | Shared KoboldCpp-compatible completion transport. Origin selects interactive admission or P6-B benchmark boundary. |
| GT-02 | PR #16 ExecutionCampaignEngine.ps1, blob eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e | Invoke-LocalAIChatCompletion call at line 652 | ExecutionCampaign legacy generation phase | Uses GT-01 shared completion transport; formal campaign classification is supplied by campaign origin. |
| GT-03 | PR #16 ExecutionCampaignEngine.ps1, same blob | POST /v1/chat/completions at line 1054 | Qwen ExecutionCampaign phase | Direct generation transport for RustingStrata/Qwen execution. Must dispatch through P6-B and shared HGC. |
| GT-04 | PR #16 TaskScaleDriftUtilities.ps1, blob f1a7196f988ac86097911abf835cda69de01e249 | Invoke-TaskScaleChatCompletion; POST URI ending /chat/completions at lines 165–189 | TaskScale ladder, Sequential RPG Drift, Refusal Calibration; callers in TaskScaleDrift/run.ps1 lines 397, 433 and 471 | Direct formal-qualification generation transport. Must dispatch through P6-B. |
| GT-05 | PR #16 RustingStrataLifecycle.ps1, blob 4f597c656ad7f2f5200605161d8c20335f1069f2 | POST http://127.0.0.1:8081/v1/chat/completions at line 1152 | Qwen3.6 and other supported RustingStrata inference route using this adapter | Direct runtime-specific generation transport. Keep runtime adapter distinct; centralize admission/policy. |
| GT-06 | PR #16 Qwen4RustingStrataLifecycle.ps1, blob b262834edfa4bbb8e3501a68fb74ec14aed5f56e | POST http://127.0.0.1:8081/v1/chat/completions at line 295 | Qwen4 RustingStrata generation route | Direct runtime-specific generation transport. Must use P6-B for qualification and HGC for interactive use. |
| GT-07 | main Qwen4SemanticPilot.ps1, blob f565d475fa0102ca404ed98856f61bf6ddefdc8d | POST /v1/chat/completions at lines 108 and 130 | Qwen4 prompt-token probe and seven-cell semantic pilot | The token probe uses the chat-completions generation endpoint with max_tokens=1. Treat as a generation/admitted request unless replaced by a proven non-generative tokenizer API. |
| GT-08 | PR #16 Qwen35Inference/run.ps1, blob b595a0b8904e8519843f42d7a20f677d960520e0 | Invoke-LoggedCommand starts the selected executable at line 160; Run-LlamaCppBenchmark, Run-PolyStrataBenchmark and RustingStrata benchmark functions call it | llama-bench prompt/token generation workloads and PolyStrata built-in benchmark | Process-based model-inference benchmark route; P6-B must guard process launch for benchmark workloads, not only HTTP completions. Pure setup/build/static actions are excluded. |
| GT-09 | PR #16 RustingStrataLifecycle.ps1, blob 4f597c656ad7f2f5200605161d8c20335f1069f2 | Invoke-Qwen36Cli starts the runtime executable; Invoke-Qwen36Benchmark invokes it with bench, prompt-processing and token-generation arguments | RustingStrata Qwen3.6 technical performance benchmark actions 6, 16 and 21 | Process-based model-inference benchmark; P6-B must acquire verified policy before the external inference CLI starts. |

All other observed product Invoke-RestMethod uses within the scanned set were health/status/model discovery, runtime unload, tokenizer/token counting or detokenization rather than model-generation requests. In particular, PipelineEngine calls /api/extra/tokencount and /api/extra/detokenize, and ExecutionCampaignEngine calls /v1/messages/count_tokens and /tokenize. These are not classified as generation dispatches from the inspected source. A Qwen4 max_tokens=1 chat-completions request is different and remains admitted as a generation operation.

### 10.3 Test-only transport stubs excluded from product routes

The scan also found endpoint-like stubs in:
- Test-Qwen36RustingStrataAutoCleanup.ps1 (PR #16 blob 65e712b22018852d6aa5b0669552b56c435b7afd);
- Test-Qwen4RustingStrataMenuRouting.ps1 (PR #16 blob 94ebccef783fcd6c22319e254e1bce5c1d8304c8);
- Test-TaskScaleRuntimeOrchestrationV01.ps1 (PR #16 blob cebd7d64c119bf3a06ad3fe1292ac6c2eab37d44);
- Test-TaskScaleThermalPacingV01.ps1 (PR #16 blob 7e32a38a71e325be19dde2c9cf9cfd05c9d8f874).

These are test stubs/fixtures, not additional product generation transports. Their tests must continue to prove zero real generation requests for deterministic fixtures.

### 10.4 Remaining route-completeness limits

The Qwen35Inference menu/action-to-argument classification is complete and recorded in §10.5. The earlier Qwen action-map gap is closed; it is not part of the remaining route-completeness work.

The following limitations remain explicit:

1. **Open WebUI is not verified as a protected LocalAI route.** ChatEnvironment launches the application from an external Python/runtime installation. That application's source is outside the reviewed LocalAI repository code set. Its actual backend generation request path, endpoint selection and support for a gateway/proxy/request hook have not been inspected or demonstrated to pass HGC.
2. **Process launch and request admission are separate boundaries.** Starting Open WebUI, placing a PowerShell wrapper around its startup, checking a port, or documenting an intended gateway does not prove that each generated completion is admitted. The actual request/transport path must be instrumented.
3. **Unsupported direct path must not be represented as supported.** Until actual request-level HGC mediation is verified, direct-runtime Open WebUI generation remains unsupported/unavailable as a protected LocalAI route. The supported LocalAI AI Assistant direct-chat route remains first-class and must use the common HGC admission mechanism. If a direct Open WebUI path is included in a product configuration, that configuration must prevent unsupported bypass before it can be called a supported LocalAI integration.
4. The scan does not include arbitrary user-created scripts, third-party API clients or uncollected target-local files. Those are not claimed as supported LocalAI product routes unless explicitly adopted and routed through HGC.
5. Static text-pattern search is not a Windows AST/control-flow proof and cannot prove the absence of dynamic/reflection-generated endpoints. The later implementation must enforce at the shared transport boundary and QC must instrument attempted bypasses at that boundary.

Accordingly, BR-01..BR-16 and GT-01..GT-09 represent the current source-backed route inventory for the stated source set. Qwen35Inference's 25 action classifications are complete in §10.5. The remaining external-source gate is Open WebUI: either prove actual generation requests pass HGC or make the direct-runtime LocalAI path unsupported and prevent that path in the supported product configuration. QC must test the effective boundary, not an upstream startup wrapper.

### 10.5 Qwen35Inference menu action map

The PR #16 Qwen35Inference menu (source blob b595a0b8904e8519843f42d7a20f677d960520e0, menu/dispatch near lines 697–765) contains 25 actions. Their execution class is now mapped:

| Menu option | Action | Generation/inference classification | P6 treatment |
|---|---|---|---|
| 1 | Show Qwen3.6/runtime/model status | Static status and asset-presence inspection only | No generation lease or processor policy |
| 2 | Download RustingStrata 1.8.8 | Asset download | No generation lease or processor policy |
| 3 | Qualify Qwen3.6 + RX 6600M Vulkan device | Hash/device no-load preflight; source explicitly says no model load or text generation | No processor policy; ordinary host maintenance only |
| 4 | Start Qwen3.6 server and run three API smoke repetitions | Three /v1/chat/completions requests; technical runtime qualification, not a semantic quality benchmark | Formal qualification; mandatory P6-B and P6-A before first smoke request |
| 5 | Unload/stop Qwen3.6 | Runtime lifecycle cleanup | No new generation; keep exact process ownership safeguards |
| 6 | RustingStrata technical speed benchmark | Invoke-Qwen36Benchmark launches RustingStrata CLI bench with prompt-processing and token-generation workload | Benchmark-class process execution; P6-B before CLI process launch |
| 7 | Download llama.cpp b13515 | Asset download | No generation lease or processor policy |
| 8 | llama.cpp b13515 benchmark | llama-bench with prompt tokens and generation-token workload | Benchmark-class process execution; P6-B before CLI process launch |
| 9 | Open inference logs | File/log viewer | No generation lease or processor policy |
| 10 | Build experimental RustingStrata | Source/dependency build; no inference | No generation lease or processor policy |
| 11 | Qualify experimental RustingStrata + RX 6600M Vulkan device | Hash/source/device preflight; no model generation | No processor policy |
| 12 | Start experimental Qwen3.6 server and run three API smoke repetitions | Three technical completion smoke requests | Formal qualification; mandatory P6-B and P6-A |
| 13 | Unload/stop experimental Qwen3.6 | Runtime lifecycle cleanup | No new generation; exact process ownership |
| 14 | Download llama.cpp b13689 | Asset download | No generation lease or processor policy |
| 15 | llama.cpp b13689 benchmark | llama-bench with prompt-processing/token-generation workload | Benchmark-class process execution; P6-B |
| 16 | Experimental RustingStrata technical benchmark | Invoke-Qwen36Benchmark through Invoke-Qwen36Cli | Benchmark-class process execution; P6-B |
| 17 | Download RustingStrata 1.8.9 | Asset download | No generation lease or processor policy |
| 18 | Qualify RustingStrata 1.8.9 + RX 6600M Vulkan | Exact model/runtime hash/device no-load preflight | No processor policy |
| 19 | Start RustingStrata 1.8.9 Qwen3.6 and reuse accepted smoke | Starts/health-checks runtime, reuses historical three-smoke evidence; code says no completion request is sent | No new generation request. Runtime start/ownership still uses lifecycle safeguards; does not re-run qualification |
| 20 | Unload/stop RustingStrata 1.8.9 Qwen3.6 | Runtime lifecycle cleanup | No new generation |
| 21 | RustingStrata 1.8.9 technical benchmark | Invoke-Qwen36Benchmark through Invoke-Qwen36Cli | Benchmark-class process execution; P6-B |
| 22 | Qualify Swift Qwen4 + RustingStrata 1.8.9 | Loads exact model and sends three technical API smoke requests before unload | Formal technical qualification; mandatory P6-B and P6-A |
| 23 | Recover/stop Swift Qwen4 RustingStrata 1.8.9 | Runtime recovery/cleanup | No new generation; preserve unresolved ownership state |
| 24 | Prepare PolyStrata Swift Qwen4 staged comparison | Validates files, creates/validates symbolic links, builds with --no-start and writes runtime config | Setup/build only; no model generation |
| 25 | PolyStrata Swift Qwen4 staged comparison benchmark | Starts the PolyStrata Python benchmark entry with benchmark prompt-token and max-token arguments | Benchmark-class process execution; P6-B before launching Python inference workload |

Additional source links:
- RustingStrata technical CLI helper Invoke-Qwen36Cli: PR #16 RustingStrataLifecycle.ps1 blob 4f597c656ad7f2f5200605161d8c20335f1069f2, lines 465–520.
- RustingStrata benchmark function Invoke-Qwen36Benchmark: same blob, line 1430 onward.
- Qwen3.6 three-smoke request path: same blob, line 1152 and surrounding Start-Qwen36Server smoke loop.
- Llama.cpp benchmark command: Qwen35Inference/run.ps1 blob b595a0b8904e8519843f42d7a20f677d960520e0, Run-LlamaCppBenchmark near lines 399–413.
- PolyStrata benchmark command: same blob, Run-PolyStrataBenchmark near lines 586–618.
- Qwen4 technical qualification: same module's option 22 dispatches Qualify-RustingStrata189Qwen4 and invokes Invoke-Qwen4TechnicalQualification through the Qwen4 lifecycle adapter.

This resolves the previous Qwen35Inference action-map gap. It does not remove the separate Open WebUI integration gate. The menu's no-load checks, downloads, builds, runtime stop/recovery and reused-smoke start are not model generation; they must not acquire benchmark processor policy merely because they reside in an inference module.


## 11. PM Decision 2026-12-28-05 / 06 / 07 — product-facing admission, request lifecycle and proposed verification

### 11.1 Workspace naming

The visible R1 workspace label is **Tools**. Its stable internal workspace identity remains **Other**. This is a display alias only; it does not rename accepted Design v0.1 or create a sixth workspace.

### 11.2 Two-stage action eligibility before Busy

Resolve the requested action in two distinct stages. Do not check or return transient Busy until the exact requested action is intrinsically eligible.

**Stage 1 — intrinsic eligibility**

1. Permission: deny absent owner/policy authority; unknown or unverifiable permission fails closed.
2. Integrity, health and durable recovery: fail closed as Blocked for failed/unknown integrity or health, or an unresolved durable recovery blocker.
3. Implementation and route support: return Unavailable/deferred for a missing implementation or unsupported route.
4. Explicit owner/product disablement: return Disabled.
5. Known, satisfiable prerequisites: return Setup required only where a safe, supported setup path exists.
6. Exact requested-use eligibility: resolve the manual or automatic action against the correct qualification scope. Manual use may be permitted without semantic qualification; automatic routing requires an exact task/role/model/runtime/adapter/profile/context/output/evaluation envelope. When manual use is permitted but automatic routing is not qualified, show Manual use only and expose the permitted manual action. Never show a global Qualified state.

Any Stage 1 result ends evaluation. In particular, an active benchmark lease cannot mask an unrelated permission denial, unsupported route, failed health check, setup prerequisite or automatic-qualification failure.

**Stage 2 — host generation admission**

Only a generation action that passes Stage 1 reaches HGC admission. If another valid LocalAI generation or benchmark session owns the lane, return Busy. Busy means this otherwise-executable request was rejected before dispatch because the host generation lane is occupied. It is transient and is not stored as a capability state. An unknown/unverifiable coordinator or durable recovery state is Blocked, not Busy. Non-generation actions (viewing existing evidence, settings, diagnostics or campaign records) remain usable unless their own intrinsic eligibility says otherwise.

### 11.3 Duplicate replay, explicit retry and separate Busy / OutcomeUnknown presentation

- `RequestId` identifies one user intent plus exact payload hash.
- A replay with the same `RequestId + AdmissionAttemptId` is idempotently reconciled to the original admission outcome. It cannot allocate a new attempt or dispatch.
- An explicit user Retry after a proven pre-dispatch rejection creates a new `AdmissionAttemptId`, retaining the same `RequestId` and unchanged payload/hash. Changed payload requires a new RequestId.
- Busy creates an admission attempt but no `DispatchId`; actual HTTP generation dispatch and process-start counts are both zero.
- `DispatchId` is created only at an admitted actual transport/process handoff and is bound to the request, admission attempt, payload, origin, route/runtime and workload identity. Duplicate submission of the same RequestId/payload cannot generate again.
- A possibly-started handoff with a lost result is `OutcomeUnknown`. Reconcile the **same DispatchId** and never blindly resend. Only proof that no handoff occurred plus an explicit user retry permits a new DispatchId under a new AdmissionAttemptId and the same RequestId lineage.

**Busy user presentation:** say the message was **not sent to a model** because the LocalAI generation lane is occupied. Preserve the exact prompt in the originating composer/draft. Say explicit retry is available after release. Do not display mutex/lease/campaign internals, an empty assistant response or a normal queue state. Do not imply unrelated non-generation work is blocked.

**OutcomeUnknown user presentation:** say the request **may already have been sent** and its outcome is being reconciled using the same DispatchId. Clearly instruct the user **not to submit it again while reconciliation is unresolved**. Do not show a normal Retry action that could create a second dispatch. This is not an ordinary failure or Busy response.

These are target architecture and proposed test contracts, not assertions of current product implementation.

### 11.4 Open WebUI application availability and LocalAI integration support

Keep two independent status facts:

| User-facing fact | Meaning |
|---|---|
| External Open WebUI application availability | Whether the separate Open WebUI application is installed/launchable for its own supported purposes. It may remain available even when its LocalAI direct-runtime route is unsupported. |
| Open WebUI LocalAI direct-runtime integration | Whether each actual completion request is protected by common HGC admission. Until proven at the real request/transport boundary, or until the unsupported direct path is effectively prevented and QC verifies prevention, this integration is Unsupported / unverified as a protected LocalAI route. |

Do not mark the whole external application unavailable solely because its LocalAI direct-runtime integration is unsupported. Do not leave an actionable tile/button whose label or description implies direct-runtime LocalAI chat is supported/protected when it is not. If the external application is shown, describe its external availability separately and label the LocalAI integration as unsupported/unverified.

Provide the explicit supported alternative **Open AI Assistant** for first-class LocalAI single-model chat through common HGC `InteractiveRequest` admission. This route is independent of workflow selection. Its availability/support must not depend on the external Open WebUI installation.

The future P6-B hard gate remains unchanged:
- **Supported integration alternative:** actual completion requests are observed at the real transport boundary and pass InteractiveRequest admission; active BenchmarkSession or unresolved recovery blocks before generation, and ordinary Open WebUI generation performs no benchmark processor-policy writes.
- **Unsupported direct-runtime alternative:** the supported product configuration effectively prevents Open WebUI LocalAI completion requests from reaching the direct runtime endpoint; QC independently verifies prevention while Open AI Assistant still reaches generation only through HGC.

Startup wrapper, launch status, health check, port check or a documentation assertion is not proof of either alternative. See P6B-T19.

### 11.5 P6-B request-lifecycle and Stage 1 precedence test cross-reference

The current P6-B request/eligibility coverage is P6B-T37..T45. T37/T38 exercise repeated Busy → explicit Retry → Busy → explicit Retry under one unchanged RequestId/payload with unique AdmissionAttemptIds and idempotent same-pair replay. T43 requires authoritative, durable no-handoff proof at the actual HTTP and OS process boundaries before any second DispatchId. T45 verifies Stage 1 intrinsic eligibility takes precedence over Busy while HGC is occupied. These are proposed contracts only; none has been executed under this architecture-document order.

### 11.6 PM07 suspended-process and owner-death test contract cross-reference

P6B-T30/T32 require native CreateProcessW(CREATE_SUSPENDED) → AssignProcessToJobObject → IsProcessInJob / JobObjectBasicProcessIdList and job-limit readback → durable ProcessStartedInJob flush/readback → ResumeThread. No unsuspended fallback is permitted. P6B-T31/T33 cover unsupported API, CreateProcessW failure, assignment/membership/limit failure and durable-record failure with no resume and exact-handle exit confirmation or BlockedUnresolved. P6B-T36 injects owner death at six separate transitions and requires full InterruptedOwnerDeath evidence; see P6 §4.5.3 and §4.12. Current proposed inventory is 31 P6-A + 45 P6-B = 76 unique cases, zero executed.
