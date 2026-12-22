LOCALAI v0.15.1 - DETERMINISTIC FAILURE CLASSIFIER + NEMOTRON SPECIALIST EXPERIMENTS
=====================================================================================

PURPOSE
-------
This combined update repairs the two diagnostic defects reported after v0.15.0, adds an evidence-based deterministic failure classifier to recovery-case creation, and introduces two controlled Nemotron 3 Nano 4B Q8_0 Kestrel variants.

DIAGNOSTIC FIXES
----------------
- Reliability test 05 now checks the actual Recovery Council FinalOutputStageId: phi_failure_diagnosis.
- Reliability test 12 now searches for the exact ordinary handoff placeholder {{stage:phi_timeline_specialist}}, not an accidental four-brace string.
- Output Contracts' Recovery Council test reads optional ReasoningHandoffOnly safely. Absence means false, not a StrictMode property exception.
- Reliability adds classifier fixtures and Nemotron-variant structural checks. Output Contracts validates both Nemotron variants.

DETERMINISTIC FAILURE CLASSIFIER
--------------------------------
The engine now distinguishes confirmed output-budget exhaustion from context pressure using actual response usage, applied max tokens, prompt count, context limit and safety margin. HIGH-confidence deterministic classes skip automatic model-council generation. The recovery case and source run preserve all evidence; operator menu option 9 can still request Phi's second opinion manually. Ambiguous failures still offer the council.

NEMOTRON BENCHMARKS
-------------------
Two additional active, selectable pipelines are added:
1. Kestrel Shelf Benchmark: Gemma + Nemotron timeline / Phi NPC specialists.
2. Kestrel Shelf Benchmark: Gemma + Nemotron dual narrow specialists.
Both use the same source, calculation plan, reference, dataset, Gemma adjudicator and downstream literary chain as the existing Phi/Phi candidate. Only the specialist model assignment changes. No model profile, GGUF or launch profile is overwritten or created.

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI launcher.
2. Extract the ZIP into C:\LocalAI, preserving folders.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.1.ps1 -PreflightOnly
4. Run Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.1.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10. Reliability and Output Contracts should have 0 FAIL.

BENCHMARK ORDER
---------------
The existing Phi/Phi pipeline is the control candidate. Run it if it has not yet completed successfully, then run Nemotron timeline/Phi NPC, then Nemotron dual specialists. Use the same Kestrel_Model_Comparison dataset and original source. Do not rerun old DeepSeek or broad Gemma controls. Do not change sampler values during these comparisons.

Nemotron stage preflight requires a ready unique generation profile Id Nemotron-3-Nano-4B and a unique GGUF match. If that profile is not present or cannot resolve, the pipeline must stop before model switching. The package deliberately does not create a duplicate model profile.

TESTING LIMITS
--------------
Static tests cover JSON, task equivalence, references, profile identifiers, failure-classifier fixtures, exact allowlist, hashes and archive integrity. This build host cannot run Windows PowerShell 5.1, KoboldCpp, live model switching, or thermal/resource tests. Target-PC diagnostics and a first local preflight remain necessary.
