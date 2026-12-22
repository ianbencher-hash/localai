LOCALAI v0.15.4 - NEMOTRON INSTALLER MANIFEST HOTFIX
=====================================================

PURPOSE
-------
Fixes the v0.15.3 manifest identity/schema mismatch: the installer expected PackageId v0.15.3 while the embedded manifest still declared v0.15.2.
  The property "Sha256" was not found.

ROOT CAUSE
----------
The two Nemotron candidate pipeline JSON files are included in UpdatePayload as
reference copies, but v0.15.2 looked them up in the install-only Files manifest.
Those paths were intentionally not install entries, so the lookup returned null
and StrictMode raised a missing-property error.

CORRECTION
----------
The manifest now has two explicit sections:
  Files          Four files installed by this update.
  ReferenceFiles Two pipeline JSON reference copies validated but never installed.

The installer validates Path, Length and Sha256 explicitly before using them,
rejects missing/duplicate/unsafe entries, builds a verified path-to-hash map, and
uses that map instead of dereferencing a potentially null filtered object.
The two reference pipelines must already exist locally and match the reference
copies; neither is overwritten. The Phi control is also checked for matching
benchmark input, calculation plan and dataset.

NO MODEL OR BENCHMARK CHANGE
----------------------------
This is an installer-only repair. It does not alter pipeline engine logic,
Runtime Manager logic, model profiles, generation presets, GGUF files, active
pipeline definitions, historical run records or recovery cases. No benchmark run
is started by installation.

INSTALLATION
------------
1. Extract the ZIP into C:\LocalAI, preserving folders.
2. Run:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.4.ps1 -PreflightOnly
3. If preflight passes, run Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.4.bat.
4. Restart LocalAI. Run Pipeline Runner option 10 to confirm the existing suites
   still pass. The v0.15.2 error-archive feature remains unchanged.

VALIDATION STATUS
-----------------
Build-time checks: manifest schema/section counts, all six payload hashes and
lengths, exact required paths, PowerShell ASCII encoding, installer references,
JSON parse and ZIP CRC integrity.

Not performed in this environment: Windows PowerShell 5.1 execution, target-PC
preflight, live pipeline execution, model loading or KoboldCpp generation.
