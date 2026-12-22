LOCALAI PIPELINE DIAGNOSTICS + PROMPT OBLIGATION FOUNDATION v0.14.1
=====================================================================

PURPOSE
-------
Repairs the lifecycle-aware Reliability diagnostics and the Output Contracts
diagnostic, then adds the next task-graph implementation increment: a bounded
source-anchored prompt-obligation extraction contract. The active Kestrel control
and specialist candidate are deliberately unchanged for the pending matched run.

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI launcher.
2. Extract this ZIP directly into C:\LocalAI, preserving directories.
3. Optional no-change preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_TaskGraphFoundation_v0.14.1.ps1 -PreflightOnly
4. Run Apply_LocalAI_TaskGraphFoundation_v0.14.1.bat.
5. Restart Start_LocalAI.bat and run Pipeline Runner option 10.

CHANGES
-------
- Reliability checks use safe access for optional legacy pipeline fields. Missing
  ModelBinding defaults to the supported legacy ActiveKoboldCppModel mode.
- Calculation-plan and default-input checks enumerate only actual declarations.
- Reports 11 and 15 include a failure phase for easier diagnosis.
- Output Contracts diagnostic uses literal source matching for the intentional
  non-recursive pipeline menu scan. Archived nested definitions remain hidden.
- Adds PromptObligationValidator.ps1 and a JSON example. Exact quoted excerpts are
  checked against the original prompt. The validator does not claim completeness.
- Adds a Phi-4-mini extraction prompt template. It is a template only; no model call
  or automatic dispatch is enabled in this version.

EXPECTED DIAGNOSTICS
--------------------
Reliability: 18 PASS, 0 FAIL, 2 INFO if all existing workspace dependencies are
present. Output Contracts: 22 PASS, 0 FAIL. These are target-PC expected results,
not runtime results from the build host.

SAFETY
------
Only known v0.14.0 Reliability diagnostics and v0.13.2 Output Contracts diagnostics
are accepted for replacement. Unexpected local edits are preserved and cause the
installer to stop. Each destination is backed up and verified before replacement.
No pipeline definitions, model profiles, GGUFs, RAG indexes, logs, source data or
benchmark records are changed.

LIMITATIONS
-----------
Windows PowerShell 5.1 is not available in this build environment. Run preflight
and option 10 on the target PC. No KoboldCpp request, model load, embedding, OCR,
reranking or generation is performed by these diagnostics.
