LOCALAI CONTEXT AND HANDOFF MANAGER v0.9.0
===========================================

PURPOSE
-------
This update adds exact prompt-token preflight, context-aware output budgeting,
per-stage handoff limits, truncation detection, and failed-request checkpointing.
It is designed for the existing KoboldCpp + LocalAI Pipeline Runner setup.

INSTALLATION
------------
1. Close the LocalAI main launcher. KoboldCpp/Open WebUI may remain running.
2. Extract the complete ZIP directly into C:\LocalAI, preserving directories.
3. Run Apply_ContextHandoffManager_v0.9.0.bat.
4. Restart Start_LocalAI.bat.

FIRST TEST
----------
1. Open Model-Specific Generation Presets and Pipelines.
2. Choose option 8: Check context and tokenizer.
3. Confirm it reports the active model, actual allocated context, and a small
   tokenizer test count. This sends no generation request.
4. Run "Reasoning to Literary Output and Integrity Check" with a short input.

WHAT CHANGED
------------
- Uses KoboldCpp POST /api/extra/tokencount with OpenAI-style messages to count
  the exact active-model prompt after chat-template construction.
- Reads allocated context from GET /api/extra/true_max_context_length, with
  /api/v1/config/max_context_length as fallback.
- Reserves a safety margin and clamps max_tokens to the available context.
- Applies explicit per-stage HandoffTokenLimits to named prior-stage output or
  reasoning placeholders. Handoffs are prefix-limited using the active model's
  tokenizer and token-ID detokenization where available. Original input is never
  silently shortened.
- Stops before sending a request if prompt + safety + minimum output cannot fit.
- Detects finish_reason=length and unclosed <think> output, records the stage as
  Truncated, saves the response, and stops before passing incomplete content on.
- Saves an attempted stage before generation. On HTTP failure, stores the exact
  attempted request, HTTP status and response body when KoboldCpp returns one.
- Adds prompt/context/output-budget data to every stage checkpoint.

PIPELINE CHANGES
----------------
Main reasoning-to-literary pipeline:
- DeepSeek is instructed to analyze the embedded request rather than execute it.
- DeepSeek's separate reasoning is forwarded to Ornith with an explicit token cap.
- Ornith's final review is kept concise and findings-first.
- Stheno receives the original input and capped key findings, not DeepSeek's full
  reasoning transcript.
- Phi receives capped findings and the Stheno result, then performs its final audit.
- Every stage has a separate maximum output budget.
- DeepSeek/Ornith/Phi instructions explicitly require independent recalculation
  of numerical claims. Model reasoning text is not treated as a calculator.

TOKEN/HANDOFF BEHAVIOUR
----------------------
HandoffTokenLimits limits only the named material before it is inserted into the
next stage prompt. Example:
  "HandoffTokenLimits": {
    "stage:deepseek_analysis": 450,
    "stage_reasoning:deepseek_analysis": 550
  }
The context manager preserves the beginning of each handoff and appends a marker
when clipped. Therefore upstream analytical stages must put their verdict and
most important findings first. The complete original stage output remains in the
run JSON/TXT logs.

The original user input is not truncated unless a pipeline explicitly adds an
"input" entry to HandoffTokenLimits. If the source itself is too large to fit,
the engine stops before generation and reports the required/available tokens.

OUTPUT/TRUNCATION
-----------------
If the model reports finish_reason=length, its stage is saved as Truncated and
is NOT passed to the next model. This prevents incomplete <think> blocks or
half-finished reviews from being treated as completed work.

RUN LOGS
--------
C:\LocalAI\Logs\Pipelines\<RunId>_<PipelineName>.json
Each stage records PromptTokens, ContextLimitTokens, SafetyMarginTokens,
RequestedMaxTokens, AppliedMaxTokens, FinishReason, Truncated, HandoffTokenLimits,
expanded prompt, request, response and any HTTP error body returned by the server.

LIMITATIONS
-----------
- Exact counting depends on the running KoboldCpp version supporting
  /api/extra/tokencount with OpenAI-style messages. This is documented by current
  KoboldCpp endpoint reference and should be confirmed with menu option 8.
- Token counts are exact for the current model/tokenizer, but the context safety
  margin is deliberately conservative to cover template/backend overhead.
- Handoff truncation preserves prefixes, not semantic summaries. Reviewers are
  instructed to put verdicts and key findings first. A dedicated model-generated
  distillation stage can be added later where a long handoff needs richer
  compression.
- The engine stops on truncated output; it does not automatically continue a
  model generation because a second request would not necessarily resume the
  same generation state.
- It does not repair incorrect arithmetic. It makes explicit independent
  recalculation a requirement for the critical-review and audit stages.
- No Windows PowerShell runtime was available in the build environment. Static
  validation was performed; Windows execution remains the practical test.

ROLLBACK
--------
The installer backs up the five replaced files under:
  C:\LocalAI\Backups\ContextHandoffManager_v0.9.0\<timestamp>
Restore those files if you need to revert.
