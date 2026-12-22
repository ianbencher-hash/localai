LOCALAI PIPELINE RELIABILITY v0.10.0
====================================

PURPOSE
-------
This update extends the current v0.9.3 UTF-8/tokenizer-aware Pipeline Engine and
v0.9.1 context-handoff pipeline definitions. It adds:

- explicit pipeline purpose and per-stage role/output contracts;
- chain-aware system instructions identifying previous stages, current role,
  next consumer, internal-vs-final output purpose and configured output ceiling;
- a reusable, unit-testable token-budget planner while retaining exact active-
  model tokenizer preflight;
- automatic creation of a recovery case for pipeline execution/preflight errors;
- a separate DeepSeek -> Ornith -> Phi Error Review Council;
- local diagnostics that create a distinct TXT report for each test;
- complete original input in run records and recovery JSON, plus SHA-256 identity;
- larger configured output ceilings for selected reasoning/editorial stages;
- removal of redundant separate-reasoning-field handoffs in the existing
  non-RPG pipelines. Full model responses/reasoning remain in the run archive.

INSTALLATION
------------
1. Stop any running pipeline and close the LocalAI main launcher.
2. Extract the complete ZIP directly into C:\LocalAI, preserving folders.
3. Run Apply_LocalAI_PipelineReliability_v0.10.0.bat.
4. Restart Start_LocalAI.bat and open Model-Specific Generation Presets and
   Pipelines.
5. Choose option 10 to run the local reliability diagnostics.

The installer validates an exact allowlist of seven files and backs up each
replaced destination under:
  Backups\PipelineReliability_v0.10.0\<timestamp>\
It replaces the Pipeline Engine, Pipeline Runner, three existing external
pipeline definitions, and adds the Error Review Council definition and local
diagnostics script.

ERROR REVIEW FALLBACK
--------------------
When a pipeline fails after the input has been accepted, the runner:
1. preserves the original run JSON/TXT checkpoint;
2. creates a recovery case under Logs\Pipelines\RecoveryQueue;
3. records failure classification, stage identity/role, token measurements,
   error/status details, original-input SHA-256 and source-run path;
4. stores a council-ready diagnostic prompt in the recovery case;
5. asks whether to send the case to the separate Recovery Council now.

The Recovery Council consists of:
- DeepSeek: failure diagnosis and probable cause classification;
- Ornith: independent challenge and alternative explanations;
- Phi-4-mini: final prioritized, low-risk recovery plan.

It is a diagnosis/recommendation fallback, not an automatic retry. It does not
modify profiles, delete files, kill processes or rerun the failed stage. The
runner menu also exposes option 9 to review the latest saved recovery case later.
The council itself may be unavailable if KoboldCpp, the Runtime Manager or the
required model files cannot be loaded. In that event, the recovery case and
original run logs remain available for manual diagnosis.

The full original input is preserved in RecoveryCase JSON. To protect the
council model context, input longer than 4,500 characters is not duplicated
into its prompt. The council instead receives the character count, bounded
failed-stage prompt and HTTP-body excerpts (when available), stage/token
metadata and source-run path. The case JSON and source run JSON retain the full
input and full captured request/response records.

CHAIN-AWARE STAGE INSTRUCTIONS
-----------------------------
Every pipeline stage receives a generated header identifying:
- overall pipeline purpose;
- previous stages, current stage position and assigned role;
- next stage/consumer and whether the response is an internal handoff or final output;
- configured output token ceiling;
- requirement to perform only its own role and make a useful handoff;
- requirement to place key findings first and state missing evidence.

The pipeline's configured MaxTokens value is an upper ceiling. Exact prompt
preflight may lower the actual allowed output based on the current model's
context. The runner records requested and applied budgets separately.

The existing reasoning-to-literary, editorial and decision pipelines have
larger configured output ceilings. These are not forced output lengths. The
active model's tokenizer still determines the actual available space.

Separate reasoning fields are no longer forwarded wholesale to the next reviewer
in the three external pipelines. They remain stored in the source run response
for audit. Downstream models receive the preceding stage's normal conclusions
and the original source material, reducing redundant context consumption.

DIAGNOSTICS
-----------
Run either:
- Pipeline Runner menu option 10; or
- Run_Pipeline_Reliability_Diagnostics_v0.10.0.bat from C:\LocalAI.

A timestamped directory is created under:
  Logs\Diagnostics\PipelineReliability_v0.10.0\

It contains separate reports:
00_Summary.txt
01_Engine_Load_And_Core_Functions.txt
02_Token_Budget_Unit_Tests.txt
03_UTF8_Encoding_Unit_Test.txt
04_Pipeline_Definition_Validation.txt
05_Recovery_Council_Integration.txt
06_Recovery_Case_Storage_Roundtrip.txt
07_Existing_Compute_And_Calculator_Compatibility.txt
08_Chain_Awareness_And_Handoff_Validation.txt
09_Stage_Model_Preflight_Inventory.txt

The suite does not load models, contact KoboldCpp, embed documents, perform OCR,
run reranking or perform generation. It verifies model files and generation-profile
definitions on disk but does not test VRAM fit. It tests local code, JSON definitions,
UTF-8 byte round-tripping, deterministic budget planning and recovery-case
storage. It includes an explicit note for each live behaviour that it cannot
verify offline.

The live KoboldCpp Unicode/tokenizer check remains Pipeline Runner option 8,
with a model loaded. Model switching, GPU fit, generation quality and actual
thermal behaviour still require Windows runtime testing.

TOKEN AND FAILURE SAFETY
------------------------
- Exact KoboldCpp token counting remains mandatory. If the tokenizer endpoint
  fails, the stage does not silently switch to an approximate token estimate.
- Context preflight still refuses a prompt that cannot preserve its minimum
  output allowance and safety margin.
- Truncated output is never passed to the next stage as complete.
- No automatic retry is attempted after model/runtime/API errors.
- A recovery council response is not itself proof of root cause; it must label
  confirmed evidence separately from hypotheses.

COMPATIBILITY / NON-CHANGES
---------------------------
The package does not replace or modify:
- GGUF model files or KoboldCpp launch profiles;
- model-specific generation profiles;
- Config\Compute\ResourcePolicy.json;
- CalculationVerifier.py or calculation input plans;
- RAG indexes, BGE-M3 model files, source libraries or library preparation data;
- Open WebUI configuration.

It preserves the v0.9.3 explicit UTF-8 byte-array request serialization and
exact-tokenizer preflight. It is Windows PowerShell 5.1 targeted. Static checks
were performed in the build environment, but Windows PowerShell execution and
live KoboldCpp API calls must still be verified on the target PC.

NOT INCLUDED YET
----------------
The following remain separate implementation tasks rather than half-finished
features in this release:
- incremental interactive sessions with verbatim result archives and one-time
  condensed continuity records;
- universal shared BGE-M3/lexical retrieval calls from applicable pipelines;
- automatic prose-to-structured calculation claim extraction and verifier
  integration;
- the new-setting RPG research pipeline and specialist RPG state agents with
  final literary accumulation;
- Prompt Engineer pipeline;
- Qwen3-Reranker runtime integration;
- E: library relocation and full reindex.

These are deliberately not simulated by documentation or placeholder UI.
