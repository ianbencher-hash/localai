LOCALAI DEEPSEEK ANALYSIS BUDGET HOTFIX v0.9.2
================================================

PURPOSE
-------
The v0.9.1 pipeline gave DeepSeek 1,500 output tokens. In the supplied run,
DeepSeek used all 1,500 tokens in an unfinished reasoning block and never
produced its final analysis. This hotfix raises the requested ceiling to 2,000
and sets a 1,700-token minimum. The context manager can still reduce the actual
budget when the prompt is longer, but it will refuse before generation if fewer
than 1,700 output tokens fit after the safety margin.

For the uploaded run:
  prompt = 1,828 tokens
  context = 4,096 tokens
  safety margin = 192 tokens
  available output = 4,096 - 1,828 - 192 = 2,076 tokens
  requested output = 2,000 tokens
  expected applied output = 2,000 tokens

This is not a context-window increase. It uses available space within the
existing 4,096-token context. If future input is too large to leave 1,700
output tokens, the stage will stop in preflight instead of knowingly launching
with a severely undersized generation budget.

INSTALLATION
------------
1. Close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI.
3. Run Apply_DeepSeekAnalysisBudget_v0.9.2.bat.
4. Restart Start_LocalAI.bat.
5. Retry the Reasoning to Literary Output and Integrity Check pipeline.

The installer replaces exactly one file:
  Config\Pipelines\Reasoning_To_Literary_Output_And_Integrity_Check.json

It backs up the existing file under Backups\DeepSeekAnalysisBudget_v0.9.2.
No model launch profile, model file, generation profile, other pipeline or
runtime script is changed.

IMPORTANT
---------
DeepSeek's visible/reasoning output can still be verbose or arithmetically
wrong. The larger budget gives it room to finish; it does not make its maths
reliable. Ornith and Phi still independently check numerical claims. A future
native calculation-verification stage should perform deterministic arithmetic
outside the LLM rather than trusting any model's mental calculation.

This package was validated structurally and against the supplied checkpoint's
recorded token counts. Windows PowerShell execution remains to be tested on the
user's machine.
