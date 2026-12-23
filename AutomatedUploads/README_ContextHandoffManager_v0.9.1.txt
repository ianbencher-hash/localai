LOCALAI CONTEXT AND HANDOFF MANAGER v0.9.1
============================================

FIX
---
Fixes the v0.9.0 installer failure caused by reading the optional
HandoffTokenLimits property on the first DeepSeek stage under PowerShell
StrictMode. The first stage intentionally has no prior model output to hand off.

The installer now checks whether a property exists before reading it.
HandoffTokenLimits remains optional generally and is validated when present.
The three downstream stages in the main pipeline are required to contain
explicit handoff limits.

INSTALLATION
------------
1. Close the LocalAI launcher. Running model servers may remain open.
2. Extract this ZIP directly into C:\LocalAI, preserving folders.
3. Run Apply_ContextHandoffManager_v0.9.1.bat.
4. Restart Start_LocalAI.bat.

The installer backs up and replaces exactly five files:
- Launcher\Engine\PipelineEngine.ps1
- Launcher\Modules\PipelineRunner\run.ps1
- Three Config\Pipelines JSON definitions

It does not change model files, launch profiles, generation profiles, RAG
indexes, source libraries or user data. Backups are stored in:
Backups\ContextHandoffManager_v0.9.1\<timestamp>\

The v0.9.0 package did not complete its installation because validation failed
before copying the update files. This v0.9.1 package contains the complete
corrected update payload, so no manual cleanup is required.

TEST
----
After installation, open Model-Specific Generation Presets and Pipelines and
run the same short pipeline test. The context diagnostics option remains
available. Check the resulting run JSON for per-stage token counts, applied
output budgets, handoff limits, finish reasons and failure details.

TESTING STATUS
--------------
Package paths, five-file allowlist, JSON syntax and optional-property handling
were statically inspected. Windows PowerShell execution was not available in
the build environment; actual installation and API behaviour must be tested
on the target Windows machine.
