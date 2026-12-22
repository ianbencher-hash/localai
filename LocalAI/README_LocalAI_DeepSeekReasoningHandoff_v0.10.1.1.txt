LOCALAI DEEPSEEK REASONING-ONLY HANDOFF v0.10.1.1 - INSTALLER REPAIR
=====================================================================

WHY THIS REISSUE EXISTS
-----------------------
The original v0.10.1 installer accessed the optional ReasoningRequired property
on every stage. Non-DeepSeek stages do not define that property, so Windows
PowerShell StrictMode correctly stopped the installation before copying files.
This is an installer defect, not a user workflow error.

This reissue keeps the v0.10.1 pipeline payload and fixes the installer. It also
adds a shared installer-validation helper and regression checks.

INSTALLATION
------------
1. Keep the LocalAI launcher closed and stop any running pipeline.
2. Extract this complete ZIP directly into C:\LocalAI.
3. Optional preflight without changes: run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.1.ps1 -PreflightOnly`.
4. Run Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.1.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10.

The installer validates all payload files and SHA-256 hashes, parses all four
pipeline definitions, and treats ReasoningRequired/ReasoningHandoffOnly as
optional Boolean properties. It performs all preflight checks before making
backups or changing live files. It stages and verifies all payloads, backs up all
existing destinations before the first replacement, and rolls back files changed
by the update if a later replacement fails.

The previous failed v0.10.1 attempt stopped during validation, before its copy
loop, so it should not have changed the installed pipeline files. This reissue
uses a new installer filename and a new backup folder.

NEW DIAGNOSTIC
--------------
Option 10 now also writes:
  11_Installer_Preflight_Regression_Test.txt
It exercises seven optional-property cases and inspects the installer for hash
validation, staging and rollback safeguards.

SCOPE
-----
The seven existing v0.10.1 destinations are updated, and one shared helper is
added at Launcher\Engine\Diagnostics\InstallerValidation.ps1. Model files,
launch profiles, generation presets, RAG indexes, library sources, compute policy
and calculator are not modified.

TESTING STATUS
--------------
ZIP integrity, exact allowlist, manifest hashes, JSON, pipeline stage metadata,
optional-property test cases and static script structure were validated during
build. Windows PowerShell 5.1 execution remains to be confirmed on the target PC.
