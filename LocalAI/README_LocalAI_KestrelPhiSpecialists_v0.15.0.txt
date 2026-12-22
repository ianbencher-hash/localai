LOCALAI PIPELINE SPECIALIST OPTIMIZATION v0.15.0
================================================

PURPOSE
-------
This combined update responds to the v0.13.1 specialist benchmark truncation and the Recovery Council truncation. It archives the failed DeepSeek specialist definition, installs a Phi/Phi -> Gemma -> Stheno -> Phi -> Stheno candidate, replaces the DeepSeek/Ornith recovery council with a bounded Phi diagnostic, and updates both diagnostic suites to validate the current pipeline lifecycle.

INSTALLATION
------------
1. Stop pipelines and close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving folders.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelPhiSpecialists_v0.15.0.ps1 -PreflightOnly
4. Run Apply_LocalAI_KestrelPhiSpecialists_v0.15.0.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10.

PIPELINE CHANGES
----------------
New active candidate: Kestrel Shelf Benchmark: Gemma + Phi narrow specialist decomposition. The first task uses Phi normal content (not reasoning-only) to extract chronology; the second Phi stage extracts NPC knowledge/player agency; Gemma adjudicates both; the downstream Stheno/Phi stages retain their prior roles and gates. Same default Kestrel input and calculation plan as the active Gemma control. The new Phi-specialist reference duplicates the factual content while removing the stale Ornith-specific introductory description.

The v0.13.1 DeepSeek-specialist definition is copied to Config\Pipelines\Archive\Failed_Specialist_Experiments and removed from the active menu. Its run JSON, benchmark mirror and RecoveryCase are untouched. The previous three-stage DeepSeek/Ornith/Phi Recovery Council is archived; the active Pipeline_Error_Review_Council now uses one bounded Phi failure diagnosis.

EXPECTED DIAGNOSTICS
--------------------
Pipeline Reliability should complete with 0 FAIL. Pipeline Output Contracts should complete with 0 FAIL. The exact PASS/INFO totals can vary if optional inventory components differ, but failures are not expected. These checks do not generate text or load models.

NEXT BENCHMARK
--------------
After diagnostics pass, run the new Phi specialist Kestrel pipeline. Use the same Kestrel_Model_Comparison dataset and opt into the shared engineering benchmark. The broad Gemma control is retained; do not rerun it just to recreate the baseline. No Ornith Kestrel run is required.

TESTING LIMITS
--------------
Archive hashes, manifests, JSON, stage references, source references, pipeline/preset parity, diagnostic edits, and ZIP integrity were checked statically. This build environment does not contain the target Windows PowerShell 5.1/KoboldCpp runtime. Run the installed preflight and diagnostics locally before generation. No actual model generation or thermal tests were performed during packaging.
