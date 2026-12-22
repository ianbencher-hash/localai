LOCALAI EXTERNAL PIPELINE CORRECTIONS v0.8.2
=============================================

FIXES INCLUDED
--------------
1. Installer no longer counts every file beneath UpdatePayload. It validates and installs six exact allowlisted relative paths. Old files left in UpdatePayload by earlier ZIP extractions are ignored, not installed, and not deleted.
2. Installs the v0.8.1 Runtime Manager update containing Get-OrCreateKoboldLaunchProfile. When a pipeline targets an existing GGUF without a launch-profile JSON, the manager creates a starter profile in Config\ModelProfiles\KoboldCpp using Vulkan, context 4096, AutoFit GPU layers (-1), loopback host and the configured port. Existing profiles are not overwritten.
3. Activates Phi-4-mini-instruct's model-specific generation profile with four named presets. All four currently use temperature=0.0 only, reflecting Microsoft's published inference example; this is not claimed as a universal four-mode recommendation. We will adjust only after controlled local tests.
4. Confirms that Gemma-4-26B-A4B has all four model-specific presets already installed and selected by the decision pipeline. Gemma's decision-stage system prompt begins with <|think|>, following Google's Gemma 4 guidance.
5. All three external pipelines keep explicit final output stage declarations. Pipeline 1 and 2 end with Phi; pipeline 3 ends with Gemma 4 26B A4B.

INSTALLATION
------------
1. Close the LocalAI launcher. Running servers may remain open.
2. Extract the ZIP directly into C:\LocalAI, allowing files to merge with the existing folder.
3. Run Apply_ExternalPipelineCorrections_v0.8.2.bat.
4. Restart Start_LocalAI.bat.
5. In Model-Specific Generation Presets and Pipelines, check the model profile catalogue. Phi should now be ready with four presets; Gemma 4 26B A4B should remain ready with four presets.
6. Test the reasoning-to-literary pipeline with a short input.

WHY THE PREVIOUS INSTALLER FAILED
---------------------------------
The earlier installer enumerated every file beneath UpdatePayload and demanded exactly five. If an older v0.8.0 UpdatePayload folder was still present, extraction merged the new files with old files and the count became 45. v0.8.2 copies only the six exact required paths and leaves unrelated/stale files untouched.

PHI PRESET NOTE
---------------
Microsoft's official Phi-4-mini-instruct model card demonstrates inference with temperature=0.0 (and do_sample=false in its Transformers example). The card does not publish a universal four-preset sampler matrix. This update exposes all four conceptual modes but keeps the same conservative documented temperature baseline for each. Prompt/task instructions distinguish the roles. These are baseline profiles, not four independently benchmarked sampler recipes.

GEMMA 4 NOTE
------------
The Gemma 4 26B-A4B generation profile is not overwritten. The installer verifies that its Id, ReadyForGeneration flag and four presets exist. Its established model-card settings remain temperature=1.0, top_p=0.95, top_k=64. The decision pipeline adds Google's documented <|think|> trigger at the start of Gemma's system prompt.

SAFETY / BACKUPS
----------------
The installer validates payloads and pipeline references before copying. It backs up each overwritten destination beneath:
  Backups\ExternalPipelines_v0.8.2\<timestamp>\
No GGUF model files, source library, RAG data, embedding model, or Open WebUI configuration is modified.
The runtime manager will not overwrite an existing conflicting model launch profile. It only generates a missing starter profile for a resolved GGUF under the configured Models\GGUF root.

TESTING STATUS
--------------
Archive contents, exact relative paths, JSON files, stage/model profile bindings, Phi presets, Gemma presets and PowerShell installer structure were statically checked. Windows PowerShell execution was not available in the build environment; the installer must be run on the user's Windows machine.
