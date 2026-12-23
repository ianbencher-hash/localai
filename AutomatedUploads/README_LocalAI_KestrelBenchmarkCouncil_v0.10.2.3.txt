LOCALAI v0.10.2.3 - KESTREL INPUT-BINDING REPAIR
================================================

PURPOSE
-------
Fixes a PowerShell Windows PowerShell 5.1 parameter-binding bug in the Pipeline Runner.
An omitted typed [string] InputTextOverride parameter can appear as an empty string, so
checking `$null -ne $InputTextOverride` incorrectly treated an ordinary interactive
pipeline invocation as an explicitly supplied empty override. The runner now tests
`$PSBoundParameters.ContainsKey('InputTextOverride')`.

The Kestrel benchmark also declares DefaultInputFile. Selecting the Kestrel pipeline now
loads its supplied benchmark input automatically. The user no longer has to type an
`@Documentation\Benchmarks\...` path. Other pipelines without DefaultInputFile continue
to use the normal interactive prompt. Recovery Council calls that explicitly provide an
InputTextOverride continue to use that override, and explicitly empty overrides are rejected.

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving directories.
3. Optional preflight without changes: run:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.3.ps1 -PreflightOnly
4. Run Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.3.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10.
7. Confirm the new `15_Pipeline_Input_Binding_Regression_Test.txt` reports PASS.
8. Select `Kestrel Shelf Benchmark: Reasoning Council and Literary Integration`.
   The benchmark input file is loaded automatically.

The installer uses the same verified staging, backup, Move-Item replacement and rollback
method as v0.10.2.2. It adds preflight checks for the input-binding fix and validates the
Kestrel DefaultInputFile path and file content before writing any destination.

INPUT FILE
----------
Default source:
  Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt

The runner resolves this workspace-relative path, rejects rooted paths and path traversal,
verifies that the file exists and is non-empty, then reads UTF-8 text. The exact original
benchmark source remains separately archived in Documentation\Benchmarks.

The fix also preserves explicit InputTextOverride handling used by the Error Review Council.
An explicitly empty or null override remains an error; only an omitted override triggers
default-file or interactive input selection.

DIAGNOSTICS
-----------
Option 10 creates a new folder under:
  Logs\Diagnostics\PipelineReliability_v0.10.2.3\<timestamp>\

The new regression report tests four parameter-binding cases: omitted, empty, non-empty and
explicit null. It also validates that Kestrel's default input resolves within C:\LocalAI,
exists and contains text. This diagnostic does not load a model or make API calls.

TESTING STATUS
--------------
The patch and package were statically inspected; JSON, exact file allowlist, lengths, SHA-256
manifest and ZIP integrity were validated. The build environment does not contain Windows
PowerShell 5.1, so the new PowerShell regression test must be run on the target PC.
