# FRC-IMPL-004 source-to-contract ledger (implementation checkpoint)

**Branch:** first-rc-pipeline-integration-2026-12-28  
**Exact parent:** PR29 d4596c0ff8af72c4b917d7da743e894eb2271477  
**Scope:** source/CI only. This ledger is a current checkpoint, not an assertion that FRC-IMPL-004 is complete.

## Integrated or partially integrated routes

| Source path / entry | Route class | Current source treatment | Contract status |
|---|---|---|---|
| Engine/PipelineEngine.ps1::Invoke-LocalAIChatCompletion | Product chat generation | Direct chat-completions POST replaced with Invoke-LocalAIGenerationThroughGateway; requires WorkspaceRoot and explicit Origin; returns RequestId, AdmissionAttemptId, DispatchId, payload hash and stage lineage. | Gateway source path integrated. Target no-bypass remains unverified. Runtime process creation/model switching is not yet Broker-owned. |
| Modules/PipelineRunner/run.ps1::Invoke-SingleRequest | Single interactive request | Creates InteractiveRequest origin with RequestId, ConversationId, TurnId, parent operation and stage; calls PipelineEngine/Gateway. | Partial integration. |
| Modules/PipelineRunner/run.ps1::Invoke-PipelineDefinition | Ordered workflow stages / bounded RPG-style workflow | Creates per-stage WorkflowStage or BenchmarkCampaign origin; records parent, StageId, sequence, role, model profile and returned request/attempt/dispatch evidence; stages execute serially in the existing runner. | Partial integration. Durable parent/stage WAL, replay, output-contract validation, reviewer disposition, checkpoint/restart and terminal reconstruction remain incomplete. |
| Engine/Benchmarks/ExecutionCampaignEngine.ps1::Invoke-ECLegacyJob | Legacy Kobold HTTP generation | Constructs BenchmarkCampaign origin and calls PipelineEngine/Gateway with explicit BenchmarkSession lease. | Source route changed, but outer session fails closed because ProcessBroker is absent; no inference can be admitted. |
| Engine/Benchmarks/ExecutionCampaignEngine.ps1::Invoke-ECQwenJob | Qwen/RustingStrata HTTP generation | Constructs BenchmarkCampaign origin and calls Gateway with runtime identity and HGC lease; direct chat-completions POST removed. | Source route changed, but outer session fails closed because ProcessBroker is absent; no inference can be admitted. |
| Engine/Benchmarks/ExecutionCampaignEngine.ps1::Invoke-ECLegacyPhase | Multi-job legacy benchmark phase | One outer HGC benchmark-session lease spans serial jobs; ambiguity blocks later jobs; policy restore suppressed for unresolved outcome. | Partial. Cannot acquire lease until P6-B Broker dispatch is implemented. |
| Engine/Benchmarks/ExecutionCampaignEngine.ps1::Invoke-ECQwenPhase | Multi-job Qwen benchmark phase | Same outer session pattern, one serial model phase; Gateway transport for each generation. | Partial. Cannot acquire lease until P6-B Broker dispatch is implemented. |
| Engine/Benchmarks/ExecutionCampaignEngine.ps1::Invoke-ECKestrelDirectGemma | Kestrel direct-Gemma comparator | Passes outer HGC lease into scripted PipelineRunner stage sequence. | Partial. Cannot acquire lease until P6-B Broker dispatch is implemented. |
| Modules/Qwen35Inference/RustingStrataLifecycle.ps1::Start-Qwen36Server | Qwen3.6 persistent-server start / technical smoke | Accepted historical smoke RunId can be reused without sending inference. New direct HTTP smoke fallback now throws before the legacy POST. | Fresh smoke fallback is blocked. Persistent server Start-Process and broader Qwen lifecycle process ownership are not yet Broker-integrated. |
| Modules/StandaloneBenchmarks/run.ps1 | Legacy single-model benchmark runner | Explicit protected-mode throw inserted immediately after workspace normalization, ahead of directory creation, registry/queue reads and direct PipelineEngine generation call. | Protected-off. Legacy benchmark queue is not PM36 generated matrix authority. |

## Enumerated but not integrated / unsupported in protected First-RC

| Source path / entry | Observed route | Current disposition / unresolved work |
|---|---|---|
| Modules/Qwen35Inference/RustingStrataLifecycle.ps1::Invoke-Qwen36Cli and Qwen35 menu options | GT-08/GT-09 process-based CLI inference/benchmarks (including llama-bench/PolyStrata/RustingStrata option families) | No typed HGC DispatchBenchmarkProcess, authenticated Broker, suspended creation, creation-time Job membership, exact observer handle, authorization acknowledgement or ResumeThread boundary exists. These routes must remain unavailable in protected First-RC until P6-B is implemented. |
| Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1 | Qwen4 runtime launch and direct chat-completion smoke | Qwen4 is outside this First-RC model/runtime scope; direct route remains legacy/out of scope and has not been integrated. Must remain unavailable in protected First-RC. |
| Modules/KoboldCpp/run.ps1 | Legacy standalone KoboldCpp server launch | Starts runtime through Start-Process; not yet integrated with the common runtime/process custody path. The legacy Single Model Launcher must remain unavailable in protected First-RC until this is mediated. |
| Modules/ChatEnvironment/run.ps1 / Open WebUI | Open WebUI startup and browser/UI connection | No HGC ingress is verified for direct Open WebUI-to-runtime generation. Direct LocalAI inference from Open WebUI is unsupported in protected First-RC. No Open WebUI data or configuration was accessed or changed. |
| PipelineRunner runtime-switch calls | Runtime Manager startup/model switching between stages | Generation calls now use Gateway, but runtime start/switch lifecycle still needs a Broker-owned/verified adapter and must not silently fall back to Start-Process. |
| RustingStrata/Qwen4 lifecycle control endpoints | Health, model list, props, tokenize, unload | These are control/diagnostic/tokenization paths, not generation calls. They are not evidence of generation admission or process custody. |

## HGC / Gateway changes in this checkpoint

- PR29's HGC benchmark-session entry point remains explicitly blocked because the P6-A transaction provider is not implemented. No new AC/DC transaction, power-policy access or benchmark-session lease is claimed in this branch.
- ExecutionCampaignEngine checks for an authenticated same-session ProcessBroker before attempting HGC benchmark admission; no ProcessBroker source exists in the PR29 baseline, so all campaign phases fail before policy/runtime/generation.
- Gateway contains an optional benchmark HTTP lease route for a future session, but that is not P6-B process-workload dispatch and cannot authorize current campaign work.
- No Broker source file exists in this revision. Formal CLI benchmark admission remains unavailable.

## Required remaining implementation before QC review

1. Implement the single authenticated same-session ProcessBroker and private immutable ProcessFactory required by P6-B. The Broker must own native CreateProcessW, exact process/thread/Job control handles, creation-time Job association, standard-handle allowlist, output capture, ResumeThread and append-only process evidence.
2. Implement the authenticated fixed IPC protocol, peer PID plus creation identity/SID/session/executable checks, one-time authorization, idempotent MessageId+payload handling, and exact restricted observer-handle duplication to the live HGC instance. No PID reopen/scan.
3. Add HGC ProcessLaunchIntent, ProcessExecutionId/WorkloadId/AttemptId and one-use ResumeAuthorizationCommitted/ResumeBoundaryRecorded; correlate Broker API entry, API return and previous suspend count separately.
4. Implement child/descendant terminal observation, spool hashes, restart/HGC-loss/Broker-loss recovery and the exact ADR retry gate. No policy restore or lane release while child state is unknown.
5. Integrate GT-08/GT-09 Qwen CLI paths and any process-based benchmark workload through typed P6-B dispatch; keep Qwen4 outside First-RC.
6. Make all single-model/runtime start and model-switch paths either use the supported process/runtime authority or unavailable in protected First-RC.
7. Replace the legacy benchmark-job source as formal qualification authority with the PM36 generated matrix; bind exact plan/queue/job/unit/attempt/run/model/runtime/profile/scenario/request/response identities and hashes. Do not read, mutate, schedule or execute the protected 72-job campaign.
8. Add source-to-contract and route-coverage checks for all product-owned entry points, durable stage WAL/replay/checkpoint/output validation and semantic-quality provenance.
9. Extend Windows PowerShell 5.1 disposable CI with real Broker child-creation/resume/failure/restart tests and all 16 P6B-T36 crash points using fixture workloads. Tests must prove no process start/dispatch at blocked boundaries. Synthetic tests do not establish target OS/build, WFP, signer, OwnerSid/ACL or production target behavior.

## Evidence and limitations

- The accepted PR29 Gateway evidence-integrity baseline remains the exact parent.
- Successor draft PR #32 exists. First exact-head Windows PowerShell 5.1 CI run #52397560569 failed in the pre-existing HGC contract step because the initial experimental HGC benchmark block was malformed. This branch is reverting that malformed block to the exact PR29 baseline and correcting the test/ledger to describe the genuine P6-A/P6-B block. A rerun is required.
- The source parser and contract test added with this document are CI proposals until a Windows PowerShell 5.1 run succeeds.
- No workstation, target, runtime, model, API, process, power-policy, campaign, Open WebUI, or E:\RAG operation was performed.
