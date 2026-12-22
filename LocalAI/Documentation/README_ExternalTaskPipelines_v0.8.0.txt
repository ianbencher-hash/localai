LOCALAI EXTERNAL TASK PIPELINES v0.8.0
====================================

PURPOSE
-------
Adds three reusable non-RPG pipelines:
1. Reasoning to Literary Output and Integrity Check
2. Mean Publisher: Editorial Diagnosis
3. Question, Assumption and Decision Stress Test

The update also adds separate reasoning-field capture/hand-off and model-profile-ID
resolution for Phi-4-mini and Gemma 4 12B.

INSTALLATION
------------
1. Close the LocalAI main launcher. KoboldCpp and Open WebUI may remain running.
2. Extract the complete ZIP directly into C:\LocalAI, preserving its folders.
3. Run Apply_ExternalPipelines_v0.8.0.bat.
4. Restart Start_LocalAI.bat.
5. Open "Model-Specific Generation Presets and Pipelines".
6. Choose option 2 to list and run the available pipeline definitions.

The installer backs up every replaced file under:
  Backups\ExternalPipelines_v0.8.0\<timestamp>

REQUIRED EXISTING COMPONENTS
----------------------------
- Pipeline Engine / Runner v0.5.1, including the Count hotfix.
- Runtime Manager v0.5.3, including verified descendant recovery.
- Existing model-specific generation profiles and KoboldCpp launch profiles.

FIRST-TIME MODEL REGISTRATION
-----------------------------
Phi-4-mini is resolved from its model profile pattern. The exact GGUF must exist
under the configured Models\GGUF directory, and exactly one file must match.
If the Runtime Manager reports that Phi has no KoboldCpp launch profile, load Phi
once through LocalAI > KoboldCpp. This registers its exact launch profile. Then
exit that model and run the pipeline again.

The Gemma pipeline additionally requires the Gemma 4 12B GGUF and its launch
profile to be registered. It can be tested after that model is downloaded.

PIPELINE 1: REASONING TO LITERARY OUTPUT AND INTEGRITY CHECK
-----------------------------------------------------------
DeepSeek R1 -> Ornith -> Stheno -> Phi-4-mini

DeepSeek performs the initial critical analysis. The next stage receives both
DeepSeek's ordinary final answer and any separate reasoning text the API actually
returns. Ornith independently checks the argument, agrees or disagrees with reasons,
and identifies unsupported claims, weak inferences, contradictions and omissions.

Stheno receives the original input plus the two analytical conclusions/reviews. It
produces the requested literary or prose output. Raw reasoning traces are not
needlessly repeated into this stage, which limits context growth.

Phi receives the original input, both analytical results and Stheno's output. It
checks fidelity, contradictions, unsupported additions and lost qualifications.
Phi audits; it does not rewrite.

PIPELINE 2: MEAN PUBLISHER - EDITORIAL DIAGNOSIS
-----------------------------------------------
DeepSeek R1 -> Ornith -> Phi-4-mini

DeepSeek diagnoses structure, logic, causality, character or argument consistency,
and the main weaknesses. Ornith independently challenges that diagnosis and
identifies overlooked problems or strengths. Phi produces a prioritized editorial
report with consensus, disagreements, major issues, optional stylistic choices and
strengths worth preserving. It does not rewrite the user's text.

PIPELINE 3: QUESTION, ASSUMPTION AND DECISION STRESS TEST
---------------------------------------------------------
Phi-4-mini -> DeepSeek R1 -> Ornith -> Gemma 4 12B

Phi decomposes the question or proposal into objectives, constraints, knowns,
unknowns, assumptions and success criteria. DeepSeek performs the main reasoning
pass. Ornith red-teams the conclusions. Gemma produces a balanced decision brief,
preserving unresolved disagreements and stating what evidence would change the
conclusion.

This is not an external fact-check. Until source retrieval is connected to the
pipeline, current, niche or disputed factual claims are not independently verified.

MODEL RESOLUTION
----------------
DeepSeek, Ornith and Stheno use fixed ModelFile paths already registered in the
LocalAI workspace. Phi and Gemma use ModelProfileId values:
  Phi-4-mini-instruct
  Gemma-4-12B

For a ModelProfileId stage, the runner reads that model's generation profile. If
ModelFile is populated, it uses that exact path. If ModelFile is blank, it scans
the configured GGUF ModelRoot and applies ModelFilePatterns. Exactly one matching
GGUF must be found. Zero or multiple matches stop preflight before any model is
stopped or started. If multiple quantizations are present, set the exact ModelFile
in that model's generation profile.

The Runtime Manager also requires a matching KoboldCpp launch profile for the
exact GGUF. If missing, load the model once through LocalAI > KoboldCpp, then
retry the pipeline.

MODEL PRESETS AND STAGE BUDGETS
-------------------------------
Every stage uses the preset belonging to its own model profile. There is no shared
global sampler set.

Pipeline 1:
  DeepSeek R1     Analytical - conservative   1,900 max generation tokens
  Ornith          Analytical - conservative   1,200
  Stheno          Creative - exploratory      1,800
  Phi-4-mini      Analytical - conservative   1,000

Pipeline 2:
  DeepSeek R1     Analytical - conservative   1,800 max generation tokens
  Ornith          Analytical - conservative   1,200
  Phi-4-mini      Analytical - conservative   1,200

Pipeline 3:
  Phi-4-mini      Analytical - conservative     850 max generation tokens
  DeepSeek R1     Analytical - conservative   2,200
  Ornith          Analytical - conservative   1,200
  Gemma 4 12B     Analytical - conservative   1,500

These are per-stage maximum generation budgets, not promises that every model
will produce that much. For reasoning models, generated reasoning tokens may use
part of the same budget before the final answer. These values are not context-window
sizes. Start with short excerpts or moderate inputs. The runner does not yet count
input tokens or automatically summarize/trim oversized prompts. The later context
manager should estimate each stage's full input, prompt overhead and output budget
against that model's configured context size.

REASONING HAND-OFF
------------------
The Pipeline Engine checks the response message for separate fields named
reasoning_content, reasoning or thinking. If none is present, it can extract one
literal <think>...</think> block from message.content and remove that block from
the content-only output.

New prompt placeholders:
  {{stage_reasoning:stage_id}}  Separate reasoning text from a prior stage
  {{previous_reasoning}}        Separate reasoning text from the previous stage

Existing placeholders remain:
  {{input}}
  {{previous_output}}
  {{stage:stage_id}}

The pipeline can only pass reasoning text actually returned by the model/API or
included as a visible think block. It cannot access hidden internal reasoning that
the backend does not expose. If no separate reasoning field is available, that
placeholder is empty. The full raw API response is retained in the run JSON log.

PHI-4-MINI PROFILE
------------------
Phi's profile is enabled provisionally. Its four conceptual presets currently use
temperature 0.0 and are all marked Experimental. The value is taken from an
inference example in Microsoft's model card; it is not claimed to be a universal
recommended sampler baseline or a proven KoboldCpp optimum. Benchmark it locally
before treating it as established.

LOGGING AND CHECKPOINTS
-----------------------
Every completed stage is checkpointed under Logs\Pipelines. Run JSON and text
logs retain the stage request, visible output, separate reasoning field (if any),
reasoning source, model identity, preset, provenance and the full raw API response
in JSON. If a later stage fails, completed stages remain saved.

FIRST TEST
----------
1. Start with Pipeline 1 and a short paragraph or a few hundred words, not a full
   chapter.
2. Confirm the runtime switches DeepSeek -> Ornith -> Stheno -> Phi.
3. Inspect the run JSON/TXT. Check whether DeepSeek's reasoning was captured as a
   separate field or as an extracted <think> block. Do not assume it will be exposed.
4. Confirm Ornith's input contains DeepSeek's returned reasoning field when present.
5. Confirm Stheno receives both analytical conclusions, and Phi receives both
   conclusions plus the literary output.
6. Test Pipeline 3 after Gemma 4 12B has been installed and registered.

VALIDATION
----------
JSON structure, stage references, model-profile identifiers, preset identifiers,
GGUF filename patterns, token budgets and package contents were statically checked.
The build environment cannot execute Windows PowerShell or the user's KoboldCpp
runtime. The first local model-switch and generation test remains necessary.
