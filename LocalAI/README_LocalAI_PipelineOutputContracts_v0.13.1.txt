LOCALAI PIPELINE OUTPUT CONTRACTS HOTFIX AND SPECIALIST DECOMPOSITION v0.13.1
=============================================================================

WHY THIS HOTFIX EXISTS
---------------------
The v0.13.0 diagnostic passed its Unicode word counter, then stopped on its first
validator test with the PowerShell error "Argument types do not match". The
validator and test harness used generic .NET List[object] collections in places
that are fragile when converted/enumerated by Windows PowerShell 5.1. v0.13.1
uses ordinary PowerShell arrays in these validation paths and isolates each
self-test so an individual error is reported against its own test.

INSTALLATION
------------
1. Close LocalAI and stop active pipelines.
2. Extract this ZIP into C:\LocalAI, preserving folders.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_PipelineOutputContracts_v0.13.1.ps1 -PreflightOnly
4. Run Apply_LocalAI_PipelineOutputContracts_v0.13.1.bat.
5. Restart Start_LocalAI.bat and run Pipeline Runner option 10.
6. Confirm the v0.13.1 Output Contracts diagnostic report contains no failures.

PIPELINE OPTIMIZATION EXPERIMENT
--------------------------------
New experimental pipeline:
  Kestrel Shelf Benchmark: Gemma + narrow specialist decomposition

Stage structure:
  DeepSeek chronology-only reasoning trace
    -> Phi NPC knowledge and player-agency extraction
    -> Gemma evidence cross-check and adjudicated writer brief
    -> Stheno scene draft
    -> Phi actual-scene audit plus deterministic gate
    -> Stheno final integration

This is a direct optimization attempt based on the uploaded Gemma Kestrel run.
It tests whether splitting broad analytical work into narrow tasks improves
source fidelity and the writer's handoff. The same model roles and conceptual
sampler presets are retained where possible; the changed variable is task
compartmentalization and handoff structure. It writes to Kestrel_Model_Comparison
and the shared LocalAI_System_Engineering benchmark.

Do not replace the original Gemma control or Ornith pipeline. Run the new variant
separately with the same default Kestrel input and opt into the same comparison
dataset. This is an experiment, not a proven improvement.

PROMPT DECOMPOSITION DESIGN
---------------------------
Documentation\PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt describes
the general dynamic task-graph architecture. The new Kestrel pipeline is a fixed
proof of concept; it does not yet dynamically generate arbitrary task graphs.

FILES UPDATED / ADDED
---------------------
Replaces only:
- Launcher\Engine\PipelineOutputValidator.ps1
- Launcher\Engine\Diagnostics\Test-PipelineOutputContracts.ps1
Adds:
- Config\Pipelines\Kestrel_Shelf_Benchmark_Gemma_Specialist_Decomposition_v0131.json
- Documentation\PROMPT_DECOMPOSITION_AND_SPECIALIST_TASK_GRAPH_v0.1.txt

No pipeline engine, runner, model profile, sampler preset, GGUF, calculation plan,
RAG index or source library is changed. Existing Gemma and Ornith controls remain
unchanged. Replaced files are backed up and hash-verified.

VALIDATION LIMITS
-----------------
Archive integrity, hashes, JSON syntax, stage references, prompt placeholders,
contract configuration and static PowerShell checks are performed during build.
This environment has no Windows PowerShell 5.1 runtime; the diagnostic must be
run locally. Model behaviour, model switching, thermal load and actual benchmark
quality are not pre-certified by this package.
