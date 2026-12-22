LOCALAI EXTERNAL PIPELINE CORRECTIONS v0.8.1
============================================

This patch corrects three items in the v0.8.0 external task pipelines.

1. AUTOMATIC KOBOLDCPP LAUNCH PROFILE CREATION
   If a pipeline stage resolves to a real GGUF but has no matching file under
   Config\ModelProfiles\KoboldCpp, Runtime Manager now creates a starter launch
   profile using the same defaults as the LocalAI KoboldCpp selector:
   - Backend: Vulkan
   - Context: 4096
   - GPU layers: -1 (AutoFit)
   - Host/port: configured loopback endpoint
   - Threads: automatic
   It first searches for an existing profile whose ModelFile exactly matches.
   Duplicate exact matches or a conflicting canonical profile are errors; no
   existing launch profile is overwritten. Review generated profiles after use.

2. EXPLICIT FINAL OUTPUT
   Pipelines now declare their final output stage and label. PipelineRunner prints
   that stage's actual output and records it as FinalOutput in the run JSON.
   For the reasoning/literary pipeline, the displayed result is Phi's integrity
   assessment. Earlier stage outputs remain available in the run log.

3. GEMMA TARGET CORRECTION
   Question, Assumption and Decision Stress Test now targets Gemma-4-26B-A4B,
   not Gemma-4-12B. The profile ID must exist before that pipeline can run.

INSTALLATION
------------
1. Close the LocalAI launcher. KoboldCpp and Open WebUI may remain running.
2. Extract the complete ZIP directly into C:\LocalAI.
3. Run Apply_ExternalPipelineCorrections_v0.8.1.bat.
4. Restart Start_LocalAI.bat.

FIRST TEST
----------
Run the Reasoning to Literary Output and Integrity Check with a short input.
The first preflight may create the Phi KoboldCpp launch profile automatically.
The console should announce the default profile and its starter settings.
After completion, the last displayed section should be:
  FINAL OUTPUT: Phi contradiction and fidelity assessment

The new default launch profile is only a starting point. Review it under
Config\ModelProfiles\KoboldCpp after the first successful load, especially if
you later want to adjust context size, backend, GPU layers or thread count.

BACKUP AND ROLLBACK
-------------------
Replaced files are backed up under Backups\ExternalPipelines_v0.8.1\<timestamp>.
Restore the corresponding files from that backup to roll back this patch.
No GGUF files, source libraries, embeddings, indexes or existing run logs are
modified.

VALIDATION
----------
JSON profiles and pipelines, stage references, model IDs, output-stage IDs and
archive structure were checked during packaging. PowerShell execution on the
user's Windows installation is still required for final verification.
