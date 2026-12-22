LOCALAI PIPELINE OUTPUT CONTRACTS AND KESTREL LIFECYCLE HOTFIX v0.13.2
======================================================================

PURPOSE
-------
This update fixes the specialist-decomposition pipeline's unsupported schema
version and removes two superseded original Kestrel definitions from the active
Pipeline Runner menu. Historical definitions and run evidence are preserved.

WHAT CHANGED
------------
1. Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json now declares
   SchemaVersion 1, which matches the installed Pipeline Runner requirement.
   The six stages, models, prompts, sampler presets, output gates and budgets are
   otherwise unchanged from v0.13.1.
2. The original Kestrel_Shelf_Benchmark_Council.json (Ornith chain) and
   Kestrel_Shelf_Benchmark_Council_Gemma.json (pre-quality-gate Gemma chain) are
   moved out of the active menu into:
   Config\Pipelines\Archive\Superseded_Kestrel_Baselines\
3. The five-stage Kestrel_Shelf_Benchmark_Council_Gemma_Validated.json remains
   active as the broad-analysis Gemma control.
4. The six-stage Gemma specialist-decomposition pipeline remains active as the
   optimization candidate.
5. A benchmark pipeline disposition record formalizes future review requirements.

IMPORTANT PRESERVATION
---------------------
The two archive JSON files are byte-identical to the original v0.12.0 definitions.
Their active menu copies are removed only after the archive copies are hash-
verified. No run JSON/TXT files, Kestrel benchmark dataset entries, calculations,
recovery cases, original benchmark inputs or model outputs are deleted.

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving folders.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_PipelineOutputContracts_v0.13.2.ps1 -PreflightOnly
4. Run Apply_LocalAI_PipelineOutputContracts_v0.13.2.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10. Expected output-contract suite: 22 PASS, 0 FAIL.
7. Open Pipeline Runner. The superseded two original Kestrel pipelines should no
   longer appear. The validated Gemma control and specialist-decomposition variant
   should remain selectable.

INSTALLER SAFETY
----------------
- Exact payload allowlist, file lengths and SHA-256 checks.
- PowerShell payloads are ASCII-only for Windows PowerShell 5.1 no-BOM safety.
- Refuses to overwrite unexpected local changes.
- Verifies the installed v0.13.1 definition before applying the schema correction.
- Refuses to archive modified legacy definitions; only exact known baseline hashes
  and IDs may be retired from the menu.
- Stages and hash-verifies all payload files; keeps backups of replaced files.
- Restores archived active definitions and replaced files if an installation step
  fails after changes have begun.

VALIDATION LIMITS
-----------------
The archive, manifest, JSON, schema, stage references, known legacy definition
hashes, and static PowerShell integration checks are validated during packaging.
No Windows PowerShell 5.1 runtime or live KoboldCpp session is available in the
build environment. Local preflight and option-10 diagnostics remain required.
