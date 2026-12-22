LOCALAI v0.10.2.2 - KESTREL BENCHMARK COUNCIL AND CALCULATION INTEGRATION
=======================================================================

PURPOSE
-------
This update merges the v0.10.1 DeepSeek reasoning-only handoff fix and adds a
purpose-built Kestrel Shelf benchmark pipeline. It also connects the existing
v1.0.0 deterministic calculation verifier to pipelines that explicitly declare
a CalculationPlanPath.

The Kestrel chain is:
  DeepSeek reasoning trace only
    -> Ornith independent source audit
    -> Stheno scene draft
    -> Phi audit of the actual draft
    -> Stheno final literary integration

The final displayed result is the final Stheno scene. It incorporates accepted
findings and deterministic arithmetic; the audit is not shown as a separate
user-facing report.

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving directories.
3. Optional preflight without changes: run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.2.ps1 -PreflightOnly`.
4. Run Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.2.bat.
5. Restart Start_LocalAI.bat.
6. Open Model-Specific Generation Presets and Pipelines.
7. Run option 10 for the complete diagnostic suite.

The installer updates the pipeline engine, Pipeline Runner, reliability diagnostic,
four existing pipeline definitions, and adds the Kestrel pipeline and calculation
plan. It also installs two benchmark input text files and a shared installer-validation
helper.

Before touching the workspace, the installer validates payload lengths and SHA-256
hashes, checks optional stage properties, and tests three actual file operations in
a disposable TEMP folder. Installation uses a verified temporary sibling plus
PowerShell Move-Item -Force. It does not call .NET File.Replace. All existing
destinations are backed up and hash-verified before the first write, and rollback
restores touched files with hash checks.

Existing GGUFs, model profiles, launch profiles, RAG indexes, source libraries and
compute policy are not changed.
Backups go under Backups\KestrelBenchmarkCouncil_v0.10.2.2\<timestamp>.

KESTREL BENCHMARK INPUT
-----------------------
Use the context-optimized equivalent benchmark source:
  Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt

When the pipeline asks for input, enter:
  @Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Council_Input_v0.10.2.txt

The exact prior source text is also preserved at:
  Documentation\Benchmarks\Kestrel_Shelf_Benchmark_Original_Source_v0.10.2.txt

The optimized input retains the established records, NPC knowledge boundaries,
player-agency rules, time limit, uncertainty and output constraints. It is slightly
shorter to conserve the 4096-token contexts. It is not byte-for-byte the original.

DETERMINISTIC CALCULATIONS
--------------------------
The Kestrel pipeline automatically runs:
  Config\Calculations\Examples\KestrelShelf_Benchmark_CalculationPlan_v1.json

The existing v1.0.0 CalculationVerifier.py is invoked before any model stage. The
resulting JSON and TXT reports are saved under:
  Logs\Calculations\Pipelines\<RunId>_CalculationVerification.*

The concise verified packet is injected as {{verified_calculations}}. It verifies
seven items, including:
- Tank decline: 300 L with worst-case interval 250-350 L (±50 L).
- Ordinary twelve-hour use: approximately 150 L.
- Nominal pump output: 145.2 L, not 27 L. The 27 L claim is flagged MISMATCH by 118.2 L.
- Conductivity rise: approximately 5.909% (not proof of contamination).
- Ordinary stock duration: approximately five days.
- Miro watch correction: 150 min - 8 min = 142 min after midnight, about 02:22; still approximate.

The calculator checks arithmetic and units only. It does not assign cause, infer
actual uncalibrated pump flow, diagnose contamination, or identify the silhouette.
If any plan entry is unsupported/invalid, the pipeline stops before model generation
and produces a recovery case.

TOKEN AND ROLE DESIGN
---------------------
- DeepSeek is instructed to place its critical analysis in the model-exposed reasoning
  trace. Its ordinary final answer is archived but never used by the next stage.
- Ornith receives the original source, DeepSeek's trace and the verified calculation
  packet. It independently audits and returns corrected constraints.
- Stheno writes an initial scene draft.
- Phi audits the actual draft against the source and accepted findings. It returns a
  compact PASS/correction packet, not a rewrite.
- Stheno applies accepted corrections and produces the final scene.

Each stage uses the exact active-model KoboldCpp tokenizer, configured output ceilings,
per-stage minimum useful outputs and a 256-token safety margin. Handoffs are limited
where specified. No silent truncation or approximate token fallback is used.
The final Stheno stage intentionally uses the prior scene draft, Ornith's compact
accepted findings, Phi's correction packet and verified numbers. It does not receive
DeepSeek's ordinary answer.

RECOVERY COUNCIL
----------------
If any stage fails, the pipeline saves a recovery case and asks whether to run the
existing Pipeline Error Review Council. This council diagnoses and recommends; it
does not automatically retry, alter model settings or terminate processes.
Gemma 4 26B A4B remains available in the existing decision pipeline. It is not loaded
for every routine Kestrel run or error because its large GGUF may impose substantial
RAM/VRAM and thermal costs. It can be considered as a later, explicit escalation.

QWEN3-RERANKER
--------------
This release detects the Qwen3-Reranker-4B Q5_K_M GGUF and inspects captured KoboldCpp
help output. It does not yet enable reranking. The model is not a chat generator and
is not part of the closed Kestrel benchmark, which explicitly forbids RAG/external
sources. Actual runtime support and /v1/rerank response format must be confirmed
before connecting it to shared retrieval.

DIAGNOSTICS
-----------
Option 10 writes separate TXT reports under:
  Logs\Diagnostics\PipelineReliability_v0.10.2.2\<timestamp>\

New reports:
  11_Kestrel_Deterministic_Calculation_Integration.txt
  12_Kestrel_Literary_Integration_Validation.txt
  13_Qwen3_Reranker_Runtime_Readiness.txt
  14_Installer_Preflight_Regression_Test.txt

That report includes seven optional-property cases and three isolated filesystem
transaction tests (overwrite, rollback restore and new-file installation).

The diagnostic executes the lightweight deterministic calculator test plan and an
isolated file-transaction self-test, but never loads a model, launches the reranker,
performs actual ranking, indexes RAG, performs OCR or measures CPU/GPU thermals.

FIRST LIVE TEST
---------------
After diagnostics pass, run the Kestrel Shelf Benchmark pipeline with the @path above.
The first live run is expected to take longer because it switches models multiple
times. Watch CPU temperature, RAM and VRAM. Stop the run if the laptop approaches
its known thermal danger zone or shows instability.

Inspect the run JSON and check:
1. DeepSeek has a non-empty separate reasoning field and its ordinary answer is not
   present in downstream prompt templates.
2. Ornith's expanded prompt contains the DeepSeek reasoning and calculator packet.
3. Stheno's draft is 450-700 words and respects player agency.
4. Phi's audit addresses the draft and numerical/continuity checks.
5. The displayed FINAL OUTPUT is Stheno's integrated scene.
6. The final scene includes the corrected nominal pump figure and approximate Miro
   time only if relevant; it does not imply proof of cause or contamination.

TESTING STATUS
--------------
Archive layout, exact installer manifest, JSON validity, calculation plan and static
PowerShell source checks were tested in the build environment. Windows PowerShell
5.1 execution, live KoboldCpp token counting, model switching, model quality, GPU
fit and thermal behaviour must be confirmed on the target PC.


INSTALLER REPAIR NOTE
---------------------
The previous v0.10.2.1 installer failed inside a .NET File.Replace call with
"The path has an invalid format." The exception did not establish which path
argument or filesystem condition was responsible. Microsoft's .NET Framework
documentation permits a null destination-backup path, so the null argument is
not claimed as the proven cause.

This v0.10.2.2 release removes File.Replace from install and rollback. Its preflight
tests the exact Move-Item -Force overwrite and restore operations in an isolated
temporary directory before touching the LocalAI workspace.

Microsoft API reference:
https://learn.microsoft.com/dotnet/api/system.io.file.replace?view=netframework-4.8

The earlier v0.10.2.1 installer backup, if created, remains untouched. This release
uses a separate Backups\\KestrelBenchmarkCouncil_v0.10.2.2 folder.
