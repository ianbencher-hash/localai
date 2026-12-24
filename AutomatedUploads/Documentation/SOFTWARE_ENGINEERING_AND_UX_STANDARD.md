# Software Engineering and Operational UX Standard

Status: Active project-wide design standard
Applies to: New software, scripts, installers, launchers, diagnostics, downloaders, indexers, benchmark tools, model/runtime workflows, and maintenance utilities developed collaboratively for this project.
Date adopted: 2026-12-24

## 1. Visible activity is a default requirement

A user must not be left looking at a static console, window, or menu while software performs non-trivial work. Any operation expected to take more than approximately two seconds, or whose duration is unpredictable, must provide visible evidence that it is still working.

The interface must communicate:
- what operation or phase is currently running;
- whether the operation is making progress, waiting on another process/service, or awaiting user input;
- how much work is complete when that can be measured;
- whether it has completed, failed, been cancelled, or is blocked.

This applies to the whole workflow, not just its main command. Preflight checks, file discovery, hashing, downloads, extraction, builds, indexing, model loading, API checks, benchmarks, cleanup, and shutdown can all take long enough to need feedback.

Short, effectively immediate operations do not need an elaborate animation. They should still report meaningful outcomes.

## 2. Use determinate progress when the total is known

When a reliable total can be established, prefer a progress bar or progress line with a percentage and an absolute count.

Useful measures include:
- bytes read or written versus the known file size;
- files or archive entries completed versus a known count;
- records/chunks indexed versus a known total;
- benchmark repetitions or defined phases completed versus the planned total;
- build stages or compilation units completed, when the underlying tool exposes a trustworthy count.

Where useful, also display the current filename/item, throughput, and elapsed time. An ETA may be shown only when the remaining work and recent processing rate support a reasonable estimate. Do not manufacture a percentage, file size, or completion time.

For operations such as hashing a large file, use a progress-capable streaming implementation when practical so the display can report bytes processed. A blocking hash call with no progress output is not sufficient UX for a long read. Integrity verification must not be silently removed merely to avoid the wait.

## 3. Use indeterminate activity when the total is unknown

When a reliable total or completion estimate is unavailable, show an animated spinner, cycling dots, or another clearly changing indicator. Pair it with a short description of the current activity and an elapsed-time counter where practical.

Examples:
- `Scanning model folders...`
- `Waiting for Vulkan device initialization...`
- `Building Rust dependencies...`
- `Waiting for the local API to become healthy...`

A row of dots printed once and left on screen is not an activity indicator. The indicator must visibly change or refresh until the operation changes phase or finishes.

If the number of files is unknown during recursive discovery, use indeterminate progress while enumerating. Once a reliable count is available, switch to determinate progress. If a child process offers no measurable progress, keep a heartbeat visible and identify the child process/phase rather than pretending to know its percentage.

## 4. Long workflows must expose phases

Break multi-stage operations into named phases. Show a new status when entering each phase and keep the active phase visible while work continues.

For example:
1. Checking prerequisites
2. Locating the selected model
3. Verifying model integrity (show bytes/percentage when possible)
4. Initializing the selected backend (indeterminate activity if necessary)
5. Recording the result
6. Complete

Do not let a silent wait in one stage make the entire application appear frozen. When the software is waiting for user input, say exactly what input is needed and what the choice will do. Do not animate as though work is progressing while waiting for a person.

## 5. Refresh and logging behaviour

- Interactive progress should refresh often enough to look alive, normally several times per second for a spinner or when meaningful progress changes for a determinate bar.
- Persistent logs should record phase transitions, important checkpoints, failures, and final outcomes. Do not write a log entry for every animation tick.
- For long waits on child processes or external services, emit periodic heartbeat/status updates and elapsed time. Surface the child's latest meaningful output where available.
- When stdout/stderr are redirected to preserve logs, do not leave a visible child CMD window blank. Mirror meaningful output into the parent UI as it arrives, or hide the redundant child window and stream output into the parent. Keep complete raw stdout/stderr logs independently of the live display. If the child emits no new text, retain a changing heartbeat rather than implying output is flowing.
- Keep output readable in Windows PowerShell 5.1, CMD/BAT launchers, and supported terminals. Provide a plain-text fallback when Unicode progress symbols are unreliable.
- Do not erase the last useful status when returning to a menu or clearing a screen; preserve the final result and the path to detailed logs.

## 6. Honest state and failure reporting

Progress feedback must reflect actual work. A moving bar is not proof of progress if the underlying task is stalled. When possible, track last activity and detect a prolonged lack of progress.

Always distinguish:
- active work;
- waiting on an external process, device, service, or network;
- awaiting user input;
- a retry or recovery phase;
- successful completion;
- failure or cancellation.

On failure, show the failed phase and a concise reason, preserve diagnostic logs, and identify where those logs were written. Never silently swallow an error or leave the interface appearing to run forever after the underlying process has exited.

Cancellation must be explicit about whether it is safe and what cleanup will occur. Do not imply that a task can be cancelled when it cannot.

## 7. Resource-aware implementation

Progress reporting must not create a new performance or stability problem. Avoid excessive polling, busy loops, high-frequency disk writes, or heavyweight monitoring. Prefer the progress information already exposed by the underlying operation. If additional instrumentation is needed, use bounded reads, periodic updates, and modest CPU priority for long background tasks where appropriate.

For file scans and hashing, make the scope visible: name the selected root or file, and report the actual items/bytes being processed. Do not imply that a whole-drive scan is underway when only one configured model directory or one file is being examined.


## 8. Scoped resource recovery and failure isolation

Errors must release resources owned by the failing operation without disrupting unrelated work that is still healthy.

- Prefer a short-lived worker process for operations with large, uncertain, or failure-prone memory use when isolation materially improves recovery. Examples include large-file hashing, archive inspection/extraction, format conversion, indexing batches, and build stages.
- The controller should supervise the exact worker it launched, collect its exit code and diagnostics, and remain usable when the worker fails. A worker failure must not automatically close the launcher or stop unrelated services.
- On worker completion or failure, dispose owned streams, cryptographic objects, buffers, handles, temporary files and other resources. A short-lived worker's process exit provides a clear boundary that releases its managed heap, native allocations, and process handles.
- Do not perform broad process termination by executable name, and do not terminate a healthy inference server because a separate hash, installer, browser, or diagnostic worker failed.
- Before stopping a process, verify ownership using its recorded PID plus executable path and other available identity evidence such as command line and start time. Stop only the exact process owned by the failing operation and only when its failure state requires termination.
- Classify failures by boundary: controller/launcher, helper worker, inference runtime/server, device/backend, external service, or user cancellation. Record the failing phase and process identity. Recovery scope must match the failure scope.
- Do not routinely purge the Windows file cache, standby list, or other system-wide caches after errors. These are OS-managed and normally reclaimable; global cache purges can disrupt unrelated applications and obscure the real cause. Prefer releasing the failing process's own memory and recording before/after resource snapshots.
- Preserve the original error and diagnostic record even when cleanup succeeds. Cleanup must not overwrite the cause of failure or silently convert failure into success.

## 9. Acceptance checklist for recovery

Before a software change is considered complete, verify that:
- a helper-worker failure leaves the parent controller usable where technically possible;
- only resources and processes owned by the failed operation are released or stopped;
- a healthy unrelated inference server is not stopped by a failure elsewhere in the workflow;
- large-operation workers record enough before/after resource evidence to diagnose memory/handle pressure;
- global OS caches and unrelated processes are not cleared as a generic recovery action.

## 10. Progress and resource recovery acceptance checklist

Before a software change is considered complete, verify that:
- every non-trivial long-running phase has a visible determinate or indeterminate indicator;
- determinate percentages and ETAs use real totals/rates only;
- unknown-duration waits show a changing indicator, a meaningful phase label, and elapsed time where practical;
- user-input waits are visibly distinct from active work;
- success, failure, cancellation, and recovery have clear final states;
- useful diagnostics are retained without flooding the log with animation updates;
- progress reporting does not alter the operation's safety checks, integrity checks, or resource limits;
- redirected child-process output is visible in the parent UI without losing complete raw logs or exposing an empty child console;
- reported idle CPU overhead is measured and attributed to processes before runtime migration or polling changes are selected.

This standard is project-wide. It should be applied to existing tools when they are next materially revised, and to all new collaborative software from the outset.


## 11. Idle-state CPU baselines and attribution

A report of persistent CPU use while an application is otherwise idle must be treated as a measurable baseline, not immediately attributed to a particular runtime or fixed by reducing arbitrary timers.

Before changing poll intervals, loops, resident helpers, services or inference runtimes:
- define the idle state (launcher open/closed, model loaded/unloaded, server running/stopped, other applications and background workloads);
- capture Windows total CPU and per-process CPU for the launcher/controller, helper processes, monitoring components, runtime/server processes and other significant consumers;
- sample over a stable interval long enough to separate persistent activity from startup, short polling bursts and unrelated background work;
- record the measurement method, duration and process identities;
- change one suspected source at a time and repeat the same baseline.

A runtime migration can reduce the idle overhead of the runtime component, but cannot be assumed to remove CPU work performed by the application launcher, controller, monitoring loops or resident helpers. Attribute the load before selecting the remedy.

## 12. Server unload and process shutdown are separate lifecycle stages

A server lifecycle must not conflate releasing a model from memory with stopping the
server process that hosts the API.

- Expose separate phases for process ownership, API health, active-request drain,
  model-unload request, unloaded confirmation, server-exit request, process-exit
  verification and final state archival.
- Require positive evidence that the model is unloaded before using a process-stop
  fallback on a healthy server.
- Prefer a supported graceful process-exit mechanism where one exists. If the only
  available method is forced termination, identify it explicitly and constrain it to
  the exact process whose PID, executable and other identity fields were verified.
- Do not describe a forced process termination as a graceful shutdown.
- A port collision check should identify the listening process and ownership when
  practical. An unknown or unrelated listener must be left untouched; do not present
  it as a known Qwen process.
- Distinguish "process exited; cause unknown" from a confirmed crash. A missing PID
  alone does not prove a runtime fault; manual Ctrl+C and normal process exit also
  remove the PID.
- Preserve separate evidence for model-unload success/failure and server-process
  shutdown success/failure.

