LOCALAI DEEPSEEK REASONING-ONLY HANDOFF v0.10.1
================================================

PURPOSE
-------
Corrects the DeepSeek handoff in all three external task pipelines and the
Recovery Council. The downstream auditor now receives DeepSeek's model-exposed
reasoning trace, not its ordinary assistant final answer.

WHY THIS CHANGE EXISTS
----------------------
The archived pipeline runs showed cases where DeepSeek's separate reasoning
trace identified relevant problems while its ordinary final answer then
misapplied that analysis or performed the wrong user-facing task. The normal
assistant answer must therefore not be treated as the analytical handoff.

NEW HANDOFF
-----------
DeepSeek model-exposed reasoning field (reasoning_content / reasoning / thinking,
or a closed <think> block extracted by the existing engine)
    -> Ornith independently audits it against the original source
    -> Ornith's corrected findings go to the next normal stage

DeepSeek's ordinary assistant final answer remains in the full run JSON/TXT
archive for diagnosis, but is not inserted into any downstream stage prompt.

RELIABILITY GUARD
-----------------
DeepSeek stages in these chains now declare ReasoningRequired=true and
ReasoningHandoffOnly=true. If KoboldCpp returns no separate reasoning field and
no extractable <think> block, the pipeline stops safely. It does not substitute
the ordinary final answer. The stage response and failure are preserved in the
run checkpoint, and the normal recovery-case workflow is triggered.

The existing engine already detects finish_reason=length and stops truncated
stages. This update preserves that behaviour. The exact active-model tokenizer
continues to measure prompts; there is no approximate-token fallback.

MODEL/RESOURCE SCOPE
--------------------
- No model is added or downloaded.
- No model launch profiles or sampler presets are overwritten.
- DeepSeek remains the first reasoning stage.
- Ornith becomes the explicit reasoning auditor before the next normal stage.
- Gemma 4 26B A4B remains available in the decision pipeline. It is not added to
the default Recovery Council in this small correction; a separate escalated
Gemma review can be added later without making every failure load the large model.
- Qwen3-Reranker integration is not included.

INSTALLATION
------------
1. Stop any running pipeline and close the LocalAI launcher.
2. Extract this ZIP directly into C:\LocalAI, preserving folder structure.
3. Run Apply_LocalAI_DeepSeekReasoningHandoff_v0.10.1.bat.
4. Restart Start_LocalAI.bat.
5. Open Model-Specific Generation Presets and Pipelines.
6. Run option 10. Inspect 10_DeepSeek_Reasoning_Only_Handoff.txt.

The installer backs up exactly seven files under:
Backups\DeepSeekReasoningHandoff_v0.10.1\<timestamp>\

TEST EXPECTATIONS
-----------------
- All four DeepSeek stages require a model-exposed reasoning trace.
- Each next auditor references stage_reasoning:<DeepSeekStageId>.
- No next-stage template references stage:<DeepSeekStageId> as a substitute.
- Later synthesis stages receive the auditor's findings, not DeepSeek's raw final.
- A missing required reasoning trace is rejected before it can be handed downstream.

TESTING STATUS
--------------
The package ZIP, JSON syntax, exact file allowlist, placeholder references and
static PowerShell source markers were checked in the build environment. The
PowerShell scripts were not executed under Windows PowerShell 5.1 here. The
installed option-10 diagnostics and a short live DeepSeek -> Ornith test on the
user's machine are required to confirm actual KoboldCpp reasoning-field output.
