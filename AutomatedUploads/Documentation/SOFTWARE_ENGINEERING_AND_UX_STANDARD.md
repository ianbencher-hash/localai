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
- For long waits on child processes or external services, emit periodic heartbeat/status updates and elapsed time. Where available, surface the child's latest meaningful output.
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

## 8. Acceptance checklist

Before a software change is considered complete, verify that:
- every non-trivial long-running phase has a visible determinate or indeterminate indicator;
- determinate percentages and ETAs use real totals/rates only;
- unknown-duration waits show a changing indicator, a meaningful phase label, and elapsed time where practical;
- user-input waits are visibly distinct from active work;
- success, failure, cancellation, and recovery have clear final states;
- useful diagnostics are retained without flooding the log with animation updates;
- progress reporting does not alter the operation's safety checks, integrity checks, or resource limits.

This standard is project-wide. It should be applied to existing tools when they are next materially revised, and to all new collaborative software from the outset.
