# Engineering Architecture Deliverable B — Benchmark and Formal Qualification Generation-Route Inventory

**Document ID:** LOCALAI-ENG-ROUTES-001  
**Version:** 0.1.0  
**Owner:** Engineering  
**Status:** Source-backed route inventory and architecture proposal; residual static-enumeration gate remains before implementation  
**Date:** 2026-12-27  
**Controlling classification:** PM-DECISION-2026-12-27-04 §§3–7  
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
| BR-13 | Qwen35Inference raw runtime performance route; PR #16 LocalAI/Launcher/Modules/Qwen35Inference/run.ps1; blob b595a0b8904e8519843f42d7a20f677d960520e0 | Invoke-LoggedCommand launches the selected inference-runtime executable with model/config inputs and captures runtime performance evidence | Benchmark-class when the selected executable performs model inference/generation; static version/integrity checks are not | Module is explicitly an inference-runtime benchmark surface; exact menu subroute/argument set was not fully enumerated in this pass. | Until individual actions are enumerated, fail closed for any executable action that performs inference or records model performance; keep pure version/integrity checks outside policy. Add each menu action to the route matrix before implementation. |
| BR-14 | Any other ExecutionCampaign phase whose job executes Invoke-ECLegacyJob or Invoke-ECQwenPhase | Manifest/phase dispatch and resume of queued/held jobs | Benchmark-class when it requests model generation for campaign evidence | The current engine has distinct route families and per-phase branching. Phase names alone do not provide a safe classification. | Build the phase-to-executor map from the exact manifest revision; P6-B classification attached to executor + evidence contract. |
| BR-15 | Any formal technical smoke/pilot used to satisfy a model/runtime qualification gate | Qwen/other runtime-specific technical gate, smoke or pilot entry point, including any future launcher surface | Formal qualification; benchmark-class if it generates model output used as gate evidence | The Qwen4 pilot demonstrates that a small seven-request or single-request run is still formal evidence. | Require a qualification origin and P6-B even for one generation. |
| BR-16 | Retry/resume/cancel/recovery of BR-01 through BR-15 | Queue retry, held-job resume, TaskScale RESUME/managed cleanup, Qwen4 RESUME, campaign recovery | Same class as the originating benchmark/qualification route | Existing modules maintain separate retry/checkpoint logic; no common policy/attempt contract. | Re-enter P6-B; never inherit a stale lease token; allocate a new AttemptId; preserve manifest and prior attempt records. |

## 4. Non-benchmark LocalAI generation routes that still require host admission

| Route ID | Route | Classification | Required treatment |
|---|---|---|---|
| IR-01 | ChatEnvironment / Open WebUI direct conversation with one model | Ordinary interactive generation; not benchmark-class | Every generation request obtains the ordinary host-generation admission. Must be blocked while a benchmark processor-policy lease is active. |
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
| GAP-07 | Qwen35Inference contains an inference-runtime performance runner. | Exact action-level classification still requires argument/menu enumeration. | Until complete, treat inference-performing actions as benchmark-class; do not misclassify pure static checks. |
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
- the exact Qwen35Inference action/argument map;
- all legacy ExecutionCampaign phase-to-executor dispatch;
- all retries/resumes/cancellation paths;
- Open WebUI and other ordinary generation clients;
- deterministic no-inference fixtures.

## 9. Inventory completeness statement

This inventory contains every explicit benchmark/qualification route family positively identified in the source material reviewed for this architecture pass, including StandaloneBenchmarks, ExecutionCampaign legacy/Qwen/Kestrel phases, BenchmarkCampaigns/PipelineRunner, TaskScale, Sequential Drift, Refusal Calibration, Qwen4 Semantic Pilot and the Qwen35Inference performance surface.

It is not yet a proof that no other target-local or uncollected script can issue a model-generation call. The code-search connector did not return a usable source-wide completion-call index, and current target/local files were not recursively inspected. Engineering therefore sets a mandatory final static enumeration gate before P6 implementation: enumerate all supported model-generation transport call sites in the accepted source candidate and bind each to one of these route IDs or add a new route ID. No uninspected route is presumed compliant.

## 10. Authority boundary

PM's qualification classification and host concurrency ruling are accepted as controlling. QC owns the independent route-completeness and fail-before-inference challenge. Design owns product-level user workflow intent. This document does not authorize source changes, target installation, model/runtime preparation, inference, campaign execution or benchmark execution.
