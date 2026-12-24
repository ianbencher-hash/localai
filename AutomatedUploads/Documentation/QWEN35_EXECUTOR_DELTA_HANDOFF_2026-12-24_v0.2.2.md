# Qwen 3.6 executor handoff - v0.2.2

Date: 2026-12-24
Repository: `ianbencher-hash/localai`
Branch: `uploaderworkaround`
Latest documentation source commit: pending this commit
Qwen v0.2.6 source commit: `a31e864410849776d0a9a955a2574d062f032f5a`
Qwen v0.2.6 Windows CI run: `51675895471` (success)
Qwen v0.2.6 artifact ID: `17804038905`

This document is the current Qwen executioner handoff. The v0.2.0 and v0.2.1
handoffs remain historical records; this document supplements and supersedes their
outdated target status.

## Target and scope

- HP OMEN 16-n0033dx
- Ryzen 7 5800H
- 16 GB system RAM
- Mobile AMD Radeon RX 6600M 8 GB, gfx1032; user-reported GPU power range 110-115 W
- Windows 11 Home, 64-bit PowerShell 5.1
- Workspace: `C:\LocalAI`
- Qwen3.6 model:
  `C:\LocalAI\Models\GGUF\Qwen3.6-35B-A3B-UD-Q2_K_XL\Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf`
- Model size: 11.45 GiB
- Model SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`
- Stable RustingStrata:
  `C:\LocalAI\Applications\Other\RustingStrata\v1.8.8\rustingstrata.exe`
- Runtime SHA-256:
  `7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a`

Keep KoboldCpp and its Runtime Manager independent. This module does not stop or
switch another inference runtime. Only one runtime process should be used at a time.
Do not touch E:\RAG, the Qwen4 PLE, OMEN Gaming Hub, global PATH or unrelated
processes as part of this work.

## Current target qualification

### Option 3: stable Vulkan/model preflight - PASS

Target output established:
- 64-bit PowerShell on 64-bit Windows.
- Free physical memory before model hash: 10.64 GiB / 15.35 GiB.
- OS free virtual memory: 19.56 GiB.
- PowerShell private memory: 89.45 MiB.
- Full 11.45 GiB model hash completed in approximately 15 seconds with the isolated
  fixed 1 MiB-buffer worker.
- RustingStrata executable hash: 36.80 MiB, 0.5569803 seconds.
- External no-weight-upload Vulkan/model preflight exit code: 0.
- Selected device: AMD Radeon RX 6600M.
- Device-coherent memory: yes.

Evidence:
- Preflight:
  `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_224724_078_058f3dfb.json`
- Hash worker:
  `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_224708_339_68c548ae.hash-worker.json`
- Hash supervisor:
  `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_224708_339_68c548ae.hash-supervisor.json`

This is a real target-side Vulkan device/model preflight, but it did not upload model
weights or establish model load/inference.

### Option 4: first server startup - controller defect

The first option 4 attempt launched RustingStrata and then failed in the health polling
catch handler with a PowerShell `SetValueInvocationException`: `LastHealthStatus`
did not exist on the server-state PSCustomObject.

The initializer also omitted other fields later assigned by model identity, API smoke
and stop/recovery code. Therefore the attempt does not establish whether model loading
succeeded, failed or remained in progress. The code deliberately did not auto-restart
or terminate the child process.

### v0.2.6 lifecycle state hotfix - CI PASS

Source commit: `a31e864410849776d0a9a955a2574d062f032f5a`

Changes:
- The initial server state now declares `ApiModelId`, `SmokeStatus`,
  `SmokeRepetitions`, `SmokeRecordPath`, `LastHealthStatus` and `StoppedAt`.
- `Initialize-Qwen36ServerState` fills missing optional values when option 5 reads
  older state records, preserving any existing values.
- Static regression checks validate the initial state schema and normalization path.
- A functional synthetic regression creates a v0.2.5-shaped legacy record, normalizes it,
  and exercises the writes that previously failed.

Windows CI run `51675895471`: parser/regression PASS; payload assembly PASS; artifact
upload PASS. Artifact ID `17804038905`; Actions outer digest
`8f6a8e06c31f54fdeda7c5258310a24b2705697ab250596f8b5a610cf6021148`.

Installer ZIP:
- `LocalAI_Qwen35Inference_v0.2.6.zip`
- 60,904 bytes
- SHA-256:
  `b9b8466ffa5a2529c6e49019439ddad1c89cbbf0914cf05a90375f22d48b7938`
- Independent ZIP integrity check: all entries passed.

The CI suite does not load Qwen weights or qualify the target laptop. The package version
used for the later option 6 run is not embedded in that run record; do not infer it.

### Option 6: RustingStrata CLI technical benchmark - PASS

Run ID: `20261224_231620_675_82a31372`
Date: 2026-12-24
Runtime: RustingStrata v1.8.8 / Vulkan
Model: Qwen3.6-35B-A3B-UD-Q2_K_XL
Process ID: 9392
Exit code: 0
EvidenceStatus: `Complete`
External phase duration: 111.8253324 seconds (00:01:51)
Post-run fixed idle cooldown: 60 seconds

Evidence:
- JSON:
  `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_231620_675_82a31372.json`
- stdout:
  `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_231620_675_82a31372.stdout.log`
- stderr:
  `C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_231620_675_82a31372.stderr.log`

Arguments:
`bench --model <Qwen3.6 GGUF> --gpu --backend vulkan --ctx 4096 --pp 512,2048 --tg 128 --reps 2 --threads 4`

| Prompt tokens | Prefill | Decode (128-token generation) |
|---:|---:|---:|
| 512 | 44.3 tok/s (44.2-44.4) | 38.2 tok/s (38.1-38.3) |
| 2,048 | 70.9 tok/s (70.9-71.0) | 46.3 tok/s (44.0-48.6) |

Runtime/device evidence:
- AMD Radeon RX 6600M; device-coherent memory yes.
- Cooperative matrix f16: no; int8: no.
- Int8 dot product: yes.
- Shared-memory preflight: 81 kernel/specialization pairs; largest kernel used the full
  49,152-byte reported limit.
- Weights and state: 2,057 MB, including 80 MB KV and 512 MB prefill allocation.
- Experts resident on GPU: 4,760 of 10,240 (about 46.5%), reported as 4,667 MB.
- Expert cache hit rate: 91.8%; 13,387 misses; 3,081 cache swaps.
- Expert traffic: 313.8 MB/token; worker stalls: 0.
- RustingStrata stated it was not calibrated on this machine; defaults were used.

Post-run snapshot:
- Free physical memory: 11,516,977,152 bytes.
- Free virtual memory: 20,464,394,240 bytes.
- Pagefile current use: 53,477,376 bytes; peak: 54,525,952 bytes.
- CPU temperature and dedicated GPU memory telemetry were not measured.

Interpretation:
- This is the first actual target-side model/runtime benchmark, not just a no-weight
  Vulkan preflight. The model/runtime/GPU combination executed the benchmark with partial
  expert offload.
- The 111.8 seconds represent the complete benchmark phase, including setup and all
  repetitions, not a separately measured model-startup time.
- The post-run free-memory snapshot does not reveal peak memory during the run.
- Speed only; no semantic quality, completeness, instruction-following or role score.
- This does not prove the long-running API server lifecycle works.

## Current qualification matrix

| Stage | State |
|---|---|
| Model SHA-256 | PASS |
| RustingStrata executable SHA-256 | PASS |
| RX 6600M Vulkan preflight | PASS |
| Device-coherent-memory requirement | PASS |
| RustingStrata CLI benchmark | PASS |
| API server /health and /v1/models | Not yet confirmed |
| Three API smoke repetitions | Not yet confirmed |
| API unload and exact-process stop | Not yet confirmed |
| Semantic task quality | Not tested |
| Temperature / thermal cycling / peak dedicated VRAM | Not measured |

## Observed UX and resource concerns

### Child output invisible during the run

The user reports that RustingStrata opens a CMD window but no output is visible while it
runs. Source inspection confirms the cause: `Invoke-Qwen36Cli` redirects child stdout
and stderr to permanent log files, waits using a controller-side one-second heartbeat,
and only reads the files once the process exits. The child process is started without
hiding its window, so the visible CMD can remain blank.

This is an observability issue, not a failed benchmark. Future improvement: hide the
redundant child window and stream meaningful stdout/stderr lines into the LocalAI
controller while retaining full raw logs. Keep a changing heartbeat when no new child
output is available. Do not remove output capture.

### LocalAI idle CPU reported at 11-13%

The user reports 11-13% idle CPU consumption attributed to LocalAI while no inference
or other task is active. Attribution, sampling interval and exact process scope are not
yet recorded. Capture a stable Windows total-CPU and per-process baseline before
changing poll intervals or runtime selection. A runtime migration may reduce runtime
idle overhead, but it will not automatically reduce CPU consumed by the launcher,
controller, monitors or helper processes.

## Next execution sequence

1. Confirm v0.2.6 is installed and restart the LocalAI launcher.
2. Run option 5 first. It must unload/stop the exact owned server, archive an already
   exited process, or refuse if ownership is ambiguous. Never bypass a refusal.
3. After the old server is confirmed stopped/exited, run option 4 and capture
   `/health`, `/v1/models`, and all three API smoke repetitions.
4. Run option 5 after a successful start and verify unload plus exact owned-process
   termination.
5. Only after server lifecycle qualification, begin semantic/task benchmarks.

## Thermal/resource constraints

- Keep one inference process at a time.
- Do not run indexing or source builds concurrently with model load.
- User prefers CPU threads capped at four and process priority below normal for
  sustained workload where appropriate.
- Sustained benchmark batches should use the recovery-safe temporary 80% Windows
  processor maximum-performance ceiling, restoring exact prior AC/DC values afterward.
- Evaluate peak temperature and repeated thermal cycling; do not add long fixed idle
  delays unless workload evidence justifies them.
- The option 6 benchmark recorded no CPU temperature or dedicated VRAM telemetry.

## Repository and future work

- Branch: `uploaderworkaround`; no merge to `main`.
- Keep v0.2.0-v0.2.6 source/package history intact.
- Keep the package v0.2.6 artifact immutable; these target results and open UX/resource
  notes belong in documentation, not by silently rewriting the released ZIP.
- Future code revision should address live child output visibility and add an idle CPU
  diagnostic that attributes load by process without excessive polling.
- Consider RustingStrata calibration only as a separately measured optimisation.
- The orchestrator chat designs benchmark suites; executioner chat reviews/challenges
  their workload and safety assumptions before implementing large batches.
