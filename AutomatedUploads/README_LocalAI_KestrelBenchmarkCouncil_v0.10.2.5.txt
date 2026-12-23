LOCALAI KESTREL BENCHMARK COUNCIL v0.10.2.5 - OPTIONAL CHECKPOINT FIELD FIX
===============================================================================

PURPOSE
-------
This small compatibility update fixes a PowerShell StrictMode failure in
Recovery Council diagnostic 17. The diagnostic created a valid synthetic stage
checkpoint without a Truncated property, but Get-LocalAIPipelineFailureClass
read $StageRecord.Truncated directly. A missing optional property therefore
caused the diagnostic itself to fail.

WHAT CHANGED
------------
- PipelineEngine now uses Get-LocalAIOptionalStageValue for optional checkpoint
  fields, including Truncated, Status, FinishReason and HttpStatus.
- Failure classification recognises an explicit Truncated=$true, Status='Truncated',
  FinishReason='length', or the corresponding error message.
- Missing/null/false Truncated values do not cause StrictMode exceptions.
- Recovery checkpoint summaries retain absent optional values as null/unknown
  instead of aborting recovery-case construction.
- Diagnostic 17 tests missing, null, false and true values, plus status/finish
  reason fallbacks, while continuing to test exact source preservation and the
  compact council prompt.
- Installer preflight checks for the safe optional-property accessor and the presence
  of all regression cases before any destination is changed; option 10 executes them.

INSTALLATION
------------
1. Stop any active pipeline and close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving folder structure.
3. Optional preflight-only command:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.5.ps1 -PreflightOnly
4. Run Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.5.bat.
5. Restart LocalAI and run Pipeline Runner option 10.

Expected result: 15 PASS, 0 FAIL, 2 INFO (assuming the unrelated INFO checks remain
informational). Report 17 should explicitly show the optional Truncated-field
matrix passing.

The installer updates the same 13 destinations as v0.10.2.4 and retains the
same exact-source archive, model/token safety controls, and rollback behaviour.
The authoritative-facts reference keeps its original v0.10.2.4 filename because
the reference content itself was not revised in this optional-field fix.
It creates a versioned backup under Backups\KestrelBenchmarkCouncil_v0.10.2.5.

PACKAGE REPAIR NOTES
--------------------
This repack corrects two package-level defects found during target installer
review:
- The batch launcher is saved without a UTF-8 BOM so CMD reads its first command
  correctly.
- The installer allowlist now matches the actual v0.10.2.4 authoritative-facts
  reference filename declared by the Kestrel pipeline and present in the manifest.
No payload source files or manifest entries were changed by these two corrections.

VALIDATION
----------
The package archive, allowlist, manifest hashes, JSON definitions and static
source checks are validated during build. The build environment does not provide
Windows PowerShell 5.1 or KoboldCpp, so local preflight and diagnostics remain
required. This update does not run model inference, embeddings, OCR or reranking.
