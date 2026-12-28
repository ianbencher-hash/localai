# FRC-IMPL-004 source-to-contract ledger (implementation checkpoint)

**Branch:** first-rc-pipeline-integration-2026-12-28  
**Exact parent:** PR29 d4596c0ff8af72c4b917d7da743e894eb2271477  
**Scope:** source/CI only. This ledger is a current checkpoint, not an assertion that FRC-IMPL-004 is complete.

## PM40 / FRC-IMPL-005A Phase A checkpoint

**Authority:** PM Decision 40 and FRC-IMPL-005A. **Starting pin:** PR32 `0c11928431939dd0eff02a97bf4f4d2c0766a8a5`. **PR29 base:** `d4596c0ff8af72c4b917d7da743e894eb2271477`. **Evidence head:** `6412ba110ceee62ac32ad56303b4ef2c8912f27b`.

P6-A is implemented as a policy-only HGC benchmark-session transaction:
- Reuses the pre-provisioned Global mutex, verified enrollment/owner context and protected active journal. The mutex remains owned by the same synchronous PowerShell thread for the complete policy lease.
- Captures the active scheme GUID and AC/DC baselines only after mutex acquisition. Independently applies `min(original, requested ceiling)`; a stricter original value is never raised.
- Persists and canonically reads back Prepared state before the first setting write. Each side has independent intent, compare-before-write, write, exact readback and durable event.
- Restores each side independently only when its current value remains exactly the LocalAI-applied value. Preserves external changes. Restores against the recorded scheme GUID without switching the user's active scheme.
- Same-OwnerSid recovery checks prior PID and process-creation identity, rejects a live exact prior owner, distinguishes PID reuse and requires zero generation/process-dispatch evidence.
- Terminal state stays blocked on ambiguous or non-durable outcomes. Required event append and active-state readback precede `RestoredVerified`.
- Interactive leases do no processor-policy API access. P6-A leases explicitly retain `GenerationPermitted=false`, `GenerationPermitIssued=false`, `P6BRequired=true`. Generation remains denied.

### Phase A source pins at the evidence head

| Path | Blob |
|---|---|
| `HostGenerationCoordinator.ps1` | `6dafb04122df246a65026af53a4639d92005a82a` |
| `HostProcessorPolicyTransaction.ps1` | `cbdb0bd3bc9a3bcc160e3d06d479a8494c0f5efd` |
| `Test-HostProcessorPolicyTransaction.ps1` | `6847dc6bb2f895372d9c37bf5f1265527358fa12` |
| `test-first-rc-preflight.yml` | `04814a8685f43b097a7addf29309f322d78beae0` |
| Out-of-scope `Test-PipelineIntegrationContract.ps1` (unchanged) | `8b94369fa49c0009721d2331719c5e167cf1fac1` |

### Windows PowerShell 5.1 evidence

[Exact-head PR run #52409687698](https://github.com/ianbencher-hash/localai/actions/runs/52409687698), head `6412ba110ceee62ac32ad56303b4ef2c8912f27b`:

| Suite | Assertions |
|---|---:|
| Stage 0 preflight | 48 passed |
| Existing HGC/Gateway | 46 passed |
| Gateway route | 7 passed |
| Gateway evidence integrity | 50 passed |
| **P6-A transaction/recovery** | **70 passed** |

The P6-A test exercises actual HGC/provider control flow with deterministic enrollment, process-identity, journal and fake per-user power API seams. It additionally uses a disposable real Global mutex to test production `GetAccessControl()` owner/DACL readback and rejects an extra Everyone ACE. A separate PowerShell process calls actual HGC admission from a second workspace while the parent holds the mutex; the child receives `Busy`.

The overall PR run is **failure**, not green. The subsequent pre-existing `Tests/FirstRC/Test-PipelineIntegrationContract.ps1:46` step asserts that P6-A is still unimplemented and also requires the old blocked-stub marker/no-enrollment behavior. Those checks directly contradict the newly authorized Phase A implementation. This file was one of the nine pre-existing PR32 paths but is **not** in FRC-IMPL-005A's authorized path list. It remains unchanged. Artifact build/upload was skipped; no artifact was produced by this run.

**PM disposition required:** editing `Tests/FirstRC/Test-PipelineIntegrationContract.ps1` requires a separate scope decision. The implementation owner has not modified, bypassed or weakened that test. No further Phase A source change outside PM40's path list is authorized.

No P6-B/Broker work, benchmark generation, target ACL/enrollment operation, real power API call, runtime/model launch, campaign activity, Open WebUI/`E:\RAG` access, protected 72-job campaign change, merge or release occurred.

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

- P6-A Phase A is implemented as documented in the PM40 checkpoint above. It provides policy ownership only and does not authorize generation.
- ExecutionCampaignEngine continues to require authenticated same-session ProcessBroker custody before benchmark admission. No ProcessBroker source exists in PR29/PR32, so formal campaign phases remain blocked before runtime, policy or generation.
- The optional Gateway benchmark HTTP lease route is not P6-B process-workload dispatch and cannot authorize campaign inference.
- Formal CLI benchmark admission remains unavailable until P6-B is separately authorized, implemented and accepted.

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
- PR32 remains the single draft successor on the PR29 branch. Phase A's dedicated 70-assertion Windows PowerShell 5.1 suite passed on the exact head recorded above.
- The full PR workflow is not green because the existing, out-of-scope pipeline integration test asserts the superseded P6-A stub. PM scope decision is required before modifying it.
- CI does not establish target Windows power behavior, target mutex DACL/enrollment, target identity state, WFP, signing/revocation, or Broker custody. The P6-A test uses deterministic fixtures for target-only services and power APIs; only its disposable named-mutex DACL readback/contention is real Windows behavior.
- No workstation, target, runtime, model, generation API, process launch, real power-setting write, campaign, Open WebUI or `E:\RAG` operation was performed.
