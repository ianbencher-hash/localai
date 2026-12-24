# Qwen 3.6 executor handoff - v0.2.3

Date: 2026-12-25
Repository: `ianbencher-hash/localai`
Branch: `uploaderworkaround`
Previous handoff: `QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-24_v0.2.2.md`
Qwen v0.2.6 source commit: `a31e864410849776d0a9a955a2574d062f032f5a`
Qwen v0.2.6 Windows CI run: `51675895471` (success)
Package v0.2.6 remains unchanged.

## Target

HP OMEN 16-n0033dx; Ryzen 7 5800H; 16 GB RAM; mobile AMD Radeon RX 6600M 8 GB
(gfx1032); Windows 11 Home; 64-bit PowerShell 5.1.
Qwen3.6-35B-A3B-UD-Q2_K_XL.gguf; 11.45 GiB;
SHA-256 `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`.
Stable RustingStrata v1.8.8 SHA-256:
`7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a`.

Keep KoboldCpp separate; one inference runtime at a time. Do not touch E:\RAG,
the Qwen4 PLE, OMEN Gaming Hub, global PATH or unrelated processes.

## Qualification state

- Option 3 full model/runtime hashes, Vulkan preflight, RX 6600M device and
  device-coherent-memory gate: PASS.
- First option 4 attempt: controller state-schema defect in v0.2.5; model load outcome
  not proven.
- v0.2.6 fixes initial state fields and legacy option 5 record normalization. CI passed.
- Option 6 target-side CLI technical benchmark: PASS twice.
- API server health, model identity, three smoke requests, clean unload and verified
  server-process shutdown: not yet conclusively established.

## CLI benchmark runs

First:
  Run ID 20261224_231620_675_82a31372
  Evidence path:
  C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-24\20261224_231620_675_82a31372.json
  Exit 0; EvidenceStatus Complete; total phase 111.825 s
  512 prefill 44.3 / decode 38.2 tok/s
  2048 prefill 70.9 / decode 46.3 tok/s
  Expert hit rate 91.8%; misses 13,387; swaps 3,081; stalls 0.

Second:
  Run ID 20261225_004126_376_b89b261c
  Evidence path:
  C:\LocalAI\Logs\Benchmarks\InferenceRuntimes\2026-12-25\20261225_004126_376_b89b261c.json
  Exit 0; EvidenceStatus Complete; total phase 115.805 s
  512 prefill 44.3 / decode 42.3 tok/s
  2048 prefill 71.0 / decode 46.4 tok/s
  Expert hit rate 92.8%; misses 11,846; swaps 1,721; stalls 0.

Both used:
  --ctx 4096 --pp 512,2048 --tg 128 --reps 2 --threads 4
  GPU RX 6600M; device-coherent memory yes
  4,760/10,240 experts on GPU (4,667 MB); weights/state 2,057 MB
  Runtime defaults; no calibration performed.

Comparison:
- Prefill and 2048-token decode are effectively unchanged.
- The 512-token decode result was higher on run two, but the second range (38.3-46.4) touches run one's range (38.1-38.3) only at the 38.3 tok/s boundary. Do not promote this two-run difference as a stable gain.
- The hit rate increased one point and misses/cache swaps decreased, but cause unknown.
- Run two post-run free physical memory 11,277,369,344 bytes, free virtual memory
  20,228,128,768 bytes, pagefile current use 31,457,280 bytes. Not peak telemetry.
- CPU temperature, dedicated GPU peak and per-process CPU use were not measured.

These are technical speed/runtime results only, not semantic or model-role qualification.
The 111.8/115.8 sec are full external phases including runtime setup and repetitions,
not pure model startup duration.

## Option 6 port conflict and option 5 shutdown issue

Option 6 was first attempted while port 8081 was still occupied by the Qwen3.6 server.
It correctly refused to launch another runtime. The user says option 5 did not complete;
they switched to the RustingStrata console and pressed Ctrl+C. The subsequent LocalAI
state reported the process as exited/crashed. The exact option 5 error and exit record
were not supplied, so the exact failing gate is unknown.

Do not infer a runtime crash from a missing PID: manual Ctrl+C also causes the process
to disappear. Current status logic labels any missing PID ExitedOrCrashed.

Current healthy-server stop path:
1. Validate PID/executable/model path/port/start time.
2. GET /health and require waiting=0.
3. POST /api/unload.
4. Poll /health until unloaded=true (up to 60 sec).
5. Recheck owner and call Stop-Process -Force on exact PID.
6. Archive state and remove active state record.

Current option 6 port guard only checks whether a listener exists on port 8081; it
does not identify PID/executable before displaying "Stop Qwen3.6 first." Improve this
to distinguish a LocalAI-owned Strata process from unknown/unrelated listeners.

Open shutdown work:
- Show option 5 phases and exactly which health, waiting, unload, ownership or process
  exit gate blocked.
- Investigate a safe graceful Windows console-control exit after successful model
  unload. Current Stop-Process -Force is forced termination, not graceful shutdown.
  Preserve exact process identity validation; force only as an explicit fallback.
- Distinguish model unload from server process stop and preserve both outcomes.
- Use neutral "process exited; cause unknown" unless an exit code or explicit user
  action establishes more. The exact failed option 5 message remains necessary to
  pinpoint the specific condition, but do not ask the user to reproduce it by force.

Upstream references:
- https://github.com/RustingStudio/RustingStrata/blob/main/docs/USAGE.md
- https://github.com/RustingStudio/RustingStrata/blob/main/docs/HOSTING.md

## Other queued work

- LocalAI idle CPU: reported 11-13%; process attribution/duration not measured.
- RustingStrata child CMD appears blank because stdout/stderr are redirected and only
  displayed after completion. Later hide child console and stream into parent UI while
  retaining raw logs.
- Consider calibration only as a separate measured optimisation.
- No CPU temperature, peak dedicated VRAM or thermal-cycle telemetry yet.
- Keep four-thread caps, below-normal priority, temporary 80% Windows processor ceiling
  for sustained benchmark batches with exact restoration, and thermal pacing based on
  measured load/cycles rather than arbitrary long idle waits.
- The orchestrator chat designs benchmark suites; this executioner chat reviews and
  challenges their workload and safety assumptions before implementation.
