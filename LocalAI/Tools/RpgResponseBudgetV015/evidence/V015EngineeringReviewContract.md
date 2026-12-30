# v0.1.5 Engineering / Architecture review contract

**Status:** submitted for independent review; not yet reviewed or approved.

## Interaction state machine
- Active Dalen input: exact `/menu` opens controls; exact `/back` or `0` returns to RPG parent; whitespace ignored; everything else passed verbatim as player text. Case-sensitive, no trimming or prefix parsing, so `0 `, `/BACK`, `/back please` remain action text.
- Campaign controls: `1` resumes; `2` reviews proposals; `3` rebuilds projection; `4` appears only for OutcomeUnknown and requires exact no-retry acknowledgement; exact `0` or `/back` returns to RPG parent.
- Successful turn returns immediately to Dalen input, with no Enter pause or intermediate menu.
- OutcomeUnknown blocks dispatch/replay until explicit RequestId-bound acknowledgement.
- Chat: exact `/back` and `0` aliases; no prefix parsing.

## Telemetry
Display completion cap effective/requested separately from actual `usage.completion_tokens`, or “actual completion tokens not reported”; thinking budget, visible-response allowance, template reserve, safety margin, context and timings distinct. Never infer actual use from cap or render missing usage as zero. Preserve V014-REG-01 sampler provenance and V014-SSE-01 finish_reason=stop plus [DONE].

## Kestrel evaluation
Keep raw single-model, separate preset/launch variants and end-to-end controller results distinct. Use fact ledger and claim-level rubric, preserve unknowns, chronology, nominal measurements, NPC boundaries and player agency. Keyword scans are triage only. Quality primary, resources descriptive.
Exact owner capture `b1873b4f25db4176835b06c98f5abcf8` pending; the 19 December multi-model PipelineRunner run is not a substitute.

## Required Engineering response
Review state transitions/command precedence, text collision/preservation, unknown-outcome ack/no-replay, telemetry/missing values, evaluation lanes/rubric and fixture provenance. Return findings, risks, adjustments and explicit pass/changes-requested verdict. Implementation is incomplete until this review is recorded.
