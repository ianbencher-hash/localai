LocalAI Benchmark Menu v0.7
=============================

PURPOSE
-------
This is a menu and discoverability update for the v0.6 benchmark campaign
installation. It does not replace the campaign engine or install either Qwen
semantic test battery.

INSTALL
-------
1. Close Start_LocalAI.bat and exit all LocalAI menus.
2. Extract this complete ZIP into a temporary folder, not into C:\LocalAI.
3. Run Install_LocalAI_BenchmarkMenu_v0.7.bat.
4. The installer defaults to C:\LocalAI. It checks exact payload hashes and
   recognized source versions, creates a timestamped backup, installs the update,
   and runs both regression suites.
5. Restart Start_LocalAI.bat.

WHERE THE NEW CAMPAIGN IS
-------------------------
Choose "Benchmark Campaign Center" in the main launcher menu.

It opens the current Matched Multi-Scenario Support-Model Pilot:
- 18 matched pipeline jobs.
- 51 serial model-stage generations.
- Three scenarios and three matched sampler sets.
- Each completed cell is checkpointed. Independent failed cells are preserved.
- Type RUN to begin pending cells.
- Type RESUME only to recover cells interrupted by a process exit.
- Type REPEAT after the first pass to create a separate matched replication.

The campaign center is a top-level menu entry. It is no longer buried as option 12
inside the normal Pipeline Workbench.

MENU CHANGES
------------
- "Benchmark Campaign Center" is the dedicated entry for the current matched pilot.
- "Pipeline Workbench and Model Presets" is for ordinary requests, normal pipeline
  runs, model presets, profile editing, and diagnostics.
- The old "Standalone Model Benchmark Workbench" is hidden from the main menu.
  Its v0.17.0 runner, module manifest, cooldown policy, nightly qualification,
  queue state, logs and archives are not deleted or overwritten.
- Four older Kestrel benchmark pipeline definitions are now marked BenchmarkOnly
  and disappear from the ordinary pipeline picker. Their JSON files are retained.
- Normal pipeline definitions and model generation profiles are not deleted.
- Existing standalone queue files are not changed by this update.

IMPORTANT SCOPE
---------------
This campaign center opens the existing 18-job matched support-model pilot only.
It does not launch the separate Qwen3.6 seven-request viability pilot or its
48-generation screening matrix. Those Qwen semantic benchmarks remain a separate
workstream. Qwen4 PLE qualification is also not included.

THERMAL FIX
-----------
The Pipeline Runner now initializes its script-scoped consecutive-heavy-run
counter before any benchmark stage can read it. The former null-check attempted
to read an undefined variable under StrictMode and could abort module loading.
The campaign still resets the counter at the start of each campaign execution.

PRESERVATION / SAFETY
---------------------
- The installer accepts only the exact base/v0.6 file hashes listed in its script,
  or the exact new payload hashes for an idempotent re-run. Unknown modifications
  are rejected before writing.
- Existing files are backed up under Backups\LocalAI_BenchmarkMenu_v0.7.
- A regression failure triggers rollback of only files changed by this installer.
- Standalone v0.17.0 files, queue state, result archives, model files, runtime files,
  generation profile values, RAG data, drivers, OMEN Gaming Hub, BIOS and power
  settings are not modified.
- This update does not clear, repopulate, or otherwise alter any benchmark queue.
