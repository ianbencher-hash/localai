LOCALAI PIPELINE OUTPUT CONTRACTS v0.13.0
==========================================

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI launcher. Close any manually
   started KoboldCpp instance if the Runtime Manager needs to switch models.
2. Extract the complete ZIP into C:\LocalAI, preserving folders.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_PipelineOutputContracts_v0.13.0.ps1 -PreflightOnly
4. Run Apply_LocalAI_PipelineOutputContracts_v0.13.0.bat.
5. Restart Start_LocalAI.bat.
6. Open Pipeline Runner and choose option 10. Review the new timestamped
   PipelineOutputContracts_v0.13.0 diagnostic report.

NEW EXPERIMENTAL PIPELINE
-------------------------
Select:
  Kestrel Shelf Benchmark: Gemma adjudication with deterministic output gates

Use the same default Kestrel input. Opt into Kestrel_Model_Comparison so this
run is saved alongside the original Gemma control and mirrored into the common
engineering benchmark Logs\Benchmarks\LocalAI_System_Engineering. The old Gemma and Ornith
pipeline files are not modified.

Every opted-in pipeline run, including failures, is now mirrored into the common
engineering benchmark at Logs\Benchmarks\LocalAI_System_Engineering\, while
retaining the existing dataset-specific folders. Dataset names remain nested
tracks under one project-wide benchmark.

The new pipeline checks draft and final word count (450-700), required NPC
names and opening pattern. A mechanical gate rejects Phi's PASS if the draft
contract failed. The final Stheno response fails closed if the final contract
is not met. Raw model outputs remain archived separately from any effective
correction handoff.

This tests measurable structure only. A passing gate is not proof of factual
accuracy or good writing. A failed final check creates a normal recovery case;
there is no automatic retry.

WHAT IS REPLACED / ADDED
-----------------------
Replaces the shared PipelineEngine.ps1 and Pipeline Runner with versions that
support validation-report handoffs and optional deterministic quality gates.
Adds one validator module, one diagnostic script, one experimental Kestrel
pipeline, and documentation. No existing pipeline definition, model profile,
generation preset, GGUF, calculation verifier, calculation plan or RAG index
is changed.

Backups are stored under:
  C:\LocalAI\Backups\PipelineOutputContracts_v0.13.0\<timestamp>\

The installer verifies exact payload hashes, refuses unexpected modifications
to the known baseline engine/runner, stages all files, verifies backups, and
rolls back touched destinations on failure.

VALIDATION LIMITS
-----------------
The package passed static build checks and ZIP integrity tests. It was not run
under the target Windows PowerShell 5.1 + KoboldCpp environment here. Local
option-10 diagnostics and a live benchmark run are required to confirm runtime
behaviour.
