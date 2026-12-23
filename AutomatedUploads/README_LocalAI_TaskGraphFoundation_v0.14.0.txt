LOCALAI TASK-GRAPH FOUNDATION AND PIPELINE DIAGNOSTICS v0.14.0
===============================================================

INSTALLATION
------------
1. Stop running pipelines and close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving directories.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_TaskGraphFoundation_v0.14.0.ps1 -PreflightOnly
4. Run Apply_LocalAI_TaskGraphFoundation_v0.14.0.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10.

EXPECTED RELIABILITY SUMMARY
----------------------------
The lifecycle-aware reliability suite has 19 checks. Expected in a complete
installed environment: PASS 17 | FAIL 0 | INFO 2. Model files and profiles are
checked from the local workspace. The diagnostic does not load models, send
requests to KoboldCpp, test VRAM fit, or generate text. It runs the lightweight
deterministic Kestrel calculation plan and disposable file/task-graph tests.

If a check fails, inspect the individual report. Do not start a long model
benchmark until the FAIL is understood. INFO entries are informational and are
not test failures.

FIXES / IMPLEMENTATION
----------------------
- Replaces hard-coded v0.10.2.5 reliability checks that expected the retired
  Ornith and old broad Gemma pipeline definitions. Active pipeline definitions
  are now discovered from top-level Config\Pipelines JSON files.
- Supports both ActiveKoboldCppModel and StageSpecificKoboldCppModels.
- Archived Kestrel baselines are checked as archived, not required as active.
- Corrects the six-stage Gemma specialist pipeline to SchemaVersion 1. The
  installer accepts only the known SchemaVersion 3 baseline hash or the already
  corrected SchemaVersion 1 hash; unknown local edits are never overwritten.
- Adds the first reusable task-graph schema and PowerShell 5.1 validator, with a
  five-task example covering obligation extraction, source claims, deterministic
  numeric verification, evidence adjudication and final synthesis.
- No dynamic prompt planner, model dispatcher or task-graph execution is enabled.
- Does not change Kestrel prompts, roles, presets, sampler settings, budgets or
  model topology. It is safe to benchmark the existing control and candidate
  after option 10 reports no FAIL.

BENCHMARK NEXT STEP
-------------------
Use the already archived broad-Gemma control result as the comparison baseline.
Run the current six-stage specialist candidate once, sequentially, with the same
Kestrel input and source references. Opt into Kestrel_Model_Comparison. Do not
run multiple model pipelines concurrently. The poem/sampler experiment remains
separate. No third Kestrel variant is introduced before this candidate is scored.

FILES / SAFETY
--------------
No model files, generation profiles, RAG indexes, source libraries, historical
run logs, benchmark result files, calculation reports or recovery cases are
modified. The two original Kestrel definitions remain byte-for-byte archived;
only exact hash-verified copies are removed from the top-level menu. Backups are
retained under Backups\TaskGraphFoundation_v0.14.0\<timestamp>.

Windows PowerShell 5.1 is the target runtime. Package contents are statically
checked here, but this environment cannot execute the user's Windows PowerShell
runtime. The installer performs the task-graph validator check on the user's
actual PowerShell runtime during PreflightOnly.
