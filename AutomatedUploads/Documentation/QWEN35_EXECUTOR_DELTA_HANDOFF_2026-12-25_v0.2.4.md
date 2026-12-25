# Qwen3.6 Executor Delta Handoff v0.2.4
Date: 2026-12-25
Repository: ianbencher-hash/localai
Branch: uploaderworkaround

## Purpose

This handoff supersedes the v0.2.3 executor delta for the Qwen3.6 RustingStrata v1.8.8 API-server lifecycle. The change repairs explicit model unload handling and makes server-stop failure evidence phase-specific. It does not claim a live API pass on the target laptop.

## Confirmed code defect

The previous healthy-server stop path performed:

1. GET /health and required waiting=0.
2. POST /api/unload.
3. Poll GET /health for unloaded=true.
4. Force-stop the exact owned server PID.

RustingStrata v1.8.8 documents the positive explicit-unload response on POST /api/unload as status=ok, success=true, unloaded=true. Following explicit unload, /health reports 503/no model. The /health unloaded=true field belongs to the separate --auto-unload state. Thus the old controller could wait for a health state that is not the explicit-unload confirmation, then report failure despite the model having been unloaded.

Upstream RustingStrata v1.8.8 documentation also says Windows Ctrl+C stops immediately without request draining. The v1.8.8 API documentation does not expose an HTTP server-shutdown route.

## v0.2.7 lifecycle changes

Source: AutomatedUploads/Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1

- Added Invoke-Qwen36ApiUnload.
- Pre-unload health must report status=ok and include waiting.
- Unload is refused when waiting is nonzero. No POST or process stop is attempted in that case.
- POST /api/unload must return status=ok, success=true and unloaded=true. A missing/negative acknowledgement preserves the running server and state.
- The controller no longer polls /health for unloaded=true after explicit unload.
- The positive unload response is persisted in UnloadResponse and UnloadStatus.
- StopPhase is written to the state record and displayed at each gate.
- Failures retain the active state with StopFailurePhase and StopFailure.
- After the explicit unload response, process ownership is checked again against PID, executable, command line/model path, port and process start time. Only that exact owned process is then stopped.
- The failed-load recovery branch still permits targeted termination only when the API is unhealthy, no API smoke has passed, and the exact process ownership checks pass.
- A missing PID is reported as ExitedUnknownCause, not as a proven crash.
- Port 8081 diagnostics report the listening PID/executable when Windows exposes them. Owner-unknown listeners are left untouched.

The post-unload process stop is intentionally a targeted exact-PID termination, not a graceful HTTP server shutdown. Model unload completes first, active API work is drained by the runtime's unload operation, and the ownership check is repeated before process termination. No process-name kill or broad cleanup is used.

## Regression tests

Updated Tests/Test_Qwen35InferencePatch.ps1:

- PowerShell parser validation for all shipped scripts.
- State-schema and legacy-state normalization checks.
- Static checks that the stop path uses the explicit API unload helper and preserves failure phase/error.
- Synthetic API contract: successful unload response, no post-unload /health poll, queued-request refusal before POST, and rejection of unloaded=false.
- Synthetic listener PID/executable formatting.
- Existing isolated worker SHA-256 and synthetic external CLI evidence tests remain.

GitHub Actions workflow:
- .github/workflows/package-qwen-inference-v0.2.7.yml
- Successful Windows run: 51691428280
- Job: validate-and-package, conclusion success.
- PowerShell parser/regression step: success.
- Exact payload assembly: success.
- ZIP upload/integrity step: success.

CI uses synthetic API responses and a Windows-hosted runner. It does not launch the target GGUF, use the RX 6600M, verify the live RustingStrata server, or establish semantic model quality.

## Package

File: LocalAI_Qwen35Inference_v0.2.7.zip
Size: 66,481 bytes (inner installer ZIP)
SHA-256: 401e43d22e685c18a1c6c96aaf7a155764163f610a95bf39189dd58e92743767

GitHub Actions artifact:
- Artifact ID: 17809839211
- Artifact name: LocalAI_Qwen35Inference_v0.2.7
- Wrapper artifact SHA-256: e87857b49c8e21a44c8efbcb17ce5c74447e4040b5ffa88562b61b11237801d6
- Artifact retention expiry: 2027-01-08
- Run: 51691428280

Installer entry:
Tools/Qwen35RuntimeKit/Install_Qwen35Inference_v0.2.7.bat

The package updates only the Qwen module, runtime registry, runtime-kit scripts/docs and static tests. It does not download weights/runtimes, change Launcher.json, touch E:\RAG, alter Qwen4 PLE, change OMEN settings, stop KoboldCpp, or start inference. The installer transaction backs up replaced files under Backups\Qwen35Inference_v0.2.7 and runs the target Windows PowerShell tests before completing.

## Prior target evidence remains unchanged

- Option 3: target model/runtime full hashes and RX 6600M Vulkan/coherent-memory preflight passed. It did not load model weights.
- Option 6: stable RustingStrata v1.8.8 CLI technical benchmark passed twice on target, at approximately 44.3 tok/s for 512-token prefill and 71 tok/s for 2048-token prefill. This does not qualify the API server.
- Option 4: no verified successful server start plus three API smoke repetitions has yet been supplied.
- Option 5: earlier user report says stop did not complete; exact old error/state evidence was not supplied. The identified post-unload health mismatch is a concrete defect in the old source, but the exact old failure phase was not captured.

## Target-side qualification sequence

1. Extract the v0.2.7 ZIP and run Install_Qwen35Inference_v0.2.7.bat. Confirm C:\LocalAI and type INSTALL. Restart Start_LocalAI.bat.
2. Select option 5 first to normalize/recover the existing server state. A previously absent PID should now be archived as ExitedUnknownCause. Do not use Ctrl+C or manually terminate a process. If ownership validation refuses, leave the PID untouched and retain the state/logs.
3. Once option 5 reports no active owned server, select option 4. It must report /health status=ok, confirm the /v1/models ID against the pinned Qwen GGUF filename, and pass all three /v1/chat/completions smoke repetitions.
4. Select option 5 to verify the fixed unload/stop path. Expect visible Server stop phase messages, a confirmed unload response and a stopped-state archive.
5. Do not start option 6 or a benchmark batch until the API lifecycle is proven.

On any option 4/5 failure, preserve and share the exact console error, the active server-state JSON, and the matching server stdout/stderr files. The new state fields identify the phase reached and exact failure. No additional benchmark should be run to diagnose an API shutdown failure.

## Boundaries

This package is a controller/API lifecycle repair. It does not change the Qwen model, RustingStrata v1.8.8 executable, Vulkan settings, expert offload profile, CPU thread count, or model hash. It does not qualify calibration, thermal behaviour, peak VRAM, semantic output quality, or a model role. Target-side server startup and stop are still required before any further model benchmark campaign.
