LOCALAI CALCULATION CLAIM EXTRACTION + GEMMA KESTREL v0.12.0
============================================================

PURPOSE
-------
This update adds a reusable model-assisted, source-grounded numerical-claim
extraction stage to the shared Pipeline Runner and adds a second Kestrel benchmark
pipeline using Gemma 4 26B-A4B instead of Ornith for the independent audit stage.

The existing Kestrel/Ornith pipeline remains available as the control. Both Kestrel
pipelines now ask whether the run should be copied into the same benchmark dataset.
The ordinary run archive remains saved regardless of the answer.

INSTALLATION
------------
Prerequisites:
- LocalAI Pipeline Research Foundation v0.11.0, installed and diagnostics passing.
- Kestrel/Pipeline Reliability v0.10.2.5 or later, with option 10 diagnostics passing.
- Gemma-4-26B-A4B generation profile installed (provided by the existing Model-Specific
  Generation Profiles v0.3.1 / External Pipeline Corrections v0.8.2 work).
- Runtime Manager with Get-OrCreateKoboldLaunchProfile support (v0.8.2 correction).

Steps:
1. Close the LocalAI main launcher and stop active pipelines.
2. Extract this ZIP directly into C:\LocalAI, preserving folders.
3. Optional preflight-only validation:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_CalculationClaimExtraction_v0.12.0.ps1 -PreflightOnly
4. Run Apply_LocalAI_CalculationClaimExtraction_v0.12.0.bat.
5. Restart Start_LocalAI.bat.
6. Open Model-Specific Generation Presets and Pipelines.
7. Run option 10. It now executes three suites: Pipeline Reliability, Research Foundation,
   and Calculation Claim Extraction. The new extraction suite should report 15 PASS, 0 FAIL.

The installer updates the Pipeline Runner and CalculationVerifier.py, adds the new
calculation-extraction diagnostic and Gemma Kestrel pipeline, and adds benchmark opt-in
configuration to the existing Ornith Kestrel definition. It does not modify model files,
model profiles, RAG indexes, source libraries, the fixed Kestrel calculation plan or
existing source facts. Every replaced file is backed up and hash-verified; rollback is
provided if installation fails.

NEW: DYNAMIC NUMERICAL CLAIM EXTRACTION
---------------------------------------
A pipeline may declare CalculationExtraction.Enabled and identify its extractor stage.
The extractor stage must be the first pipeline stage. It returns strict JSON with
source quotations, source numeric literals, units, a proposed operation and, where
explicitly stated, the claimed result. The deterministic verifier checks quotations,
operand literals and units against the exact original prompt before computing anything.

The supported contract, status definitions, limitations and example are in:
  Documentation\CALCULATION_CLAIM_EXTRACTION_v1.1.0.txt

Important:
- The dynamic extractor is not enabled in existing pipelines automatically.
- Fixed CalculationPlanPath and dynamic CalculationExtraction cannot be enabled in
  the same pipeline definition.
- A valid quote and explicit numbers/units are required for a candidate to be calculated.
- Ambiguous, incomplete or unsupported candidates remain visible but are not calculated.
- The arithmetic result is conditional on the extractor-proposed relationship. The
  deterministic engine does not independently determine whether the proposed operation
  is semantically correct, and it does not interpret causality.
- More than 32 combined candidates/unresolved claims is a hard error, not silent clipping.
- Malformed extractor JSON creates a normal pipeline failure/recovery record.

This update provides the reusable service contract. It does not yet add the full
Nemotron/Phi Research Assistance S/L pipeline; that is the next workflow-definition step.

KESTREL BENCHMARK COMPARISON
----------------------------
Two selectable pipelines are available:

1. Kestrel Shelf Benchmark: Reasoning Council and Literary Integration
   Existing five-stage control:
   DeepSeek reasoning-only -> Ornith audit -> Stheno draft -> Phi audit -> Stheno final.

2. Kestrel Shelf Benchmark: Gemma Adjudicator and Literary Integration
   Comparison variant:
   DeepSeek reasoning-only -> Gemma 4 26B-A4B adjudication -> Stheno draft -> Phi audit -> Stheno final.

Both definitions use the same:
- default benchmark input;
- compact authoritative facts reference;
- static seven-item calculation plan;
- DeepSeek reasoning-only analysis stage;
- Stheno drafting and final-integration stages;
- Phi audit stage;
- five-minute scene and 450-700-word output requirements.

Only the independent audit model and its model-specific generation profile change.
Both audit stages use the same 1,450-token output ceiling, 650-token minimum output,
and the same 350-500 word target. The Gemma stage does not force an explicit <|think|>
trigger. This mirrors the successful standalone Gemma test more closely and avoids
spending the bounded audit output on a reasoning trace that is not handed downstream.
The models naturally use different model-specific sampler settings and reasoning behaviour.

Before running either pipeline, close any KoboldCpp instance started manually outside LocalAI.
The Runtime Manager will manage only processes it owns; it deliberately will not terminate an
unmanaged/manual KoboldCpp process. Start the pipeline from LocalAI so model switching is
controlled and checked.

The Gemma stage resolves the model through:
  ModelProfileId: Gemma-4-26B-A4B
  GenerationPreset: Analytical-Conservative
  Installed baseline: temperature 1.0, top_p 0.95, top_k 64

The installed profile's filename pattern must uniquely match the intended 26B-A4B GGUF.
If multiple GGUF variants match, set the exact ModelFile in that profile before running.
The Runtime Manager can create a missing starter KoboldCpp launch profile through its
existing safe profile-resolution path. Review any generated launch settings before use.

Both pipelines now prompt:
  Add this run to the comparison benchmark? (Y/N)

Answer Y for both runs to save comparison copies under:
  Logs\Benchmarks\Kestrel_Model_Comparison\<PipelineId>\
Answer N to retain only the ordinary immutable pipeline archive under Logs\Pipelines.
The comparison copy is additional; it does not replace the ordinary run archive.

RESOURCE NOTE
-------------
Gemma 26B-A4B is the largest stage in this comparison. Model switching is serial.
Close unnecessary memory-heavy programs and monitor RAM, VRAM and sustained CPU
thermals. The configured compute policy still applies to LocalAI-launched workloads.
The Gemma variant has not been run end-to-end in the build environment. The standalone
Gemma poem response is a useful baseline, but it is not a Kestrel benchmark result.

VALIDATION STATUS
-----------------
Package validation includes ZIP integrity, exact manifest paths/lengths/SHA-256,
JSON parsing, calculation-verifier Python compilation and self-test, a source-grounded
verification fixture, Kestrel stage-reference checks, and static PowerShell structure
checks. This build host does not have Windows PowerShell 5.1 or the user's KoboldCpp
runtime. The local installer, three diagnostic suites and actual Gemma Kestrel run must
be verified on the target PC.
