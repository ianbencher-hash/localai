LOCALAI DEEPSEEK REASONING-ONLY HANDOFF v0.10.1.2 - INSTALLER TRANSACTION REPAIR
===================================================================================

WHY THIS REISSUE EXISTS
-----------------------
The v0.10.1.1 preflight passed, but installation failed inside the three-argument
.NET File.Replace call with a Windows "The path has an invalid format" error.
The error does not identify which path argument or filesystem condition caused it.
Microsoft's API documentation explicitly permits a null destination-backup path,
so the null argument cannot responsibly be identified as the proven cause.

v0.10.1.2 removes System.IO.File.Replace entirely. It copies each staged file to
a temporary sibling in the destination directory, verifies its SHA-256, and uses
PowerShell Move-Item -Force to install it. Rollback uses the same tested operation.

INSTALLATION
------------
1. Keep the LocalAI launcher closed and stop any running pipeline.
2. Extract this complete ZIP directly into C:\LocalAI.
3. Optional preflight without changing workspace files:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.2.ps1 -PreflightOnly
4. If preflight passes, run Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.2.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10.

The installer validates all payload files and SHA-256 hashes, parses all four
pipeline definitions, and treats ReasoningRequired/ReasoningHandoffOnly as
optional Boolean properties. It performs all checks before backing up or changing
live files. It stages and verifies all payloads, backs up all existing destinations
before the first replacement, and rolls back every touched destination if a later
operation fails.

NEW INSTALLER PREFLIGHT TESTS
-----------------------------
Preflight includes seven optional-property cases and three file-transaction tests:
- overwrite an existing file using a temporary sibling + Move-Item -Force;
- restore the original file using the same method;
- install a new file with the same method.

These operations run in a unique disposable folder under the Windows TEMP
directory and are removed afterward. No live workspace destination is modified
by these tests.

The failed v0.10.1.1 attempt reported that all touched destinations were rolled
back. Its backups remain under:
C:\LocalAI\Backups\DeepSeekReasoningHandoff_v0.10.1.1\20261218_201416_782
Keep those backups until the new installation and diagnostics pass. This new
release writes to its own v0.10.1.2 backup directory.

NEW DIAGNOSTIC
--------------
Pipeline Runner option 10 writes:
  11_Installer_Preflight_Regression_Test.txt
It verifies optional properties, runs the isolated file-transaction test, and
checks that the installer no longer uses .NET File.Replace.

SCOPE
-----
The seven existing v0.10.1 destinations are updated, and one shared helper is
added at Launcher\Engine\Diagnostics\InstallerValidation.ps1. Model files,
launch profiles, generation presets, RAG indexes, library sources, compute policy
and calculator are not modified.

TESTING STATUS
--------------
ZIP integrity, exact allowlist, manifest hashes, JSON, pipeline stage metadata,
optional-property test cases, transaction-test source and static script structure
were checked during build. The target Windows preflight executes the real
PowerShell Move-Item file operations in a disposable directory before installation.
The full installation still requires your target-PC run.

Microsoft API reference:
https://learn.microsoft.com/dotnet/api/system.io.file.replace?view=netframework-4.8
