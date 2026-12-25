# Qwen3.6 / RustingStrata 1.8.9 Semantic Pilot
## Design decision and executioner implementation handoff v0.1

**Status:** DESIGN COMPLETE / DOCUMENTATION ONLY  
**Date:** 2026-12-25  
**Audience:** Current Executioner chat; Project Manager review  
**Scope:** Resolve the four blockers in the Qwen3.6 seven-request semantic pilot readiness review. This document is not code, does not authorize target actions, and does not alter the accepted PR #7.

---

## 1. Authority, provenance and boundaries

The controlling assignment is the PM's prepare-only instruction on [Issue #5, comment 8076238228](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8076238228). PR #7 was accepted for integration at head `8d164b4fb2d58fef83e7d5c836360f0c6932871d`, but remains unmerged. Do not reopen PR #7, add this design to PR #7, or treat PR acceptance as target-install or inference authorization.

This review rechecked the current accepted candidate, not just the older PR #4 snapshot:

| File | Blob SHA at PR #7 accepted head |
|---|---|
| `LocalAI/Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json` | `feb1f668f3f07290a6dd48766245f1b488fd288f` |
| `LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1` | `1a728e1dff5860b158c40236f6b1d8120e1792c7` |
| `LocalAI/Launcher/Engine/Diagnostics/Test-ExecutionCampaignV05.ps1` | `6f1982ce815f4494799716f18376d3ea04479b1e` |
| `LocalAI/Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1` | `f95ee3a25f3dd0425089b633f88f7d7423c13cd3` |

The design is limited to the Qwen3.6 / RustingStrata 1.8.9 lane. Do not change Qwen4, Qwen D, the 42-request legacy core, the 48-cell matrix definition, other pipeline lanes, installed profiles, user target files, or E:\\RAG. Do not change the approved PR #7.

No runtime start, model load, inference, pilot dispatch, queue release, target installation, or preset promotion is authorized by this document.

## 2. Decisions at a glance

1. **Preflight:** Replace the Qwen `/tokenize` approximation with RustingStrata 1.8.9 `POST /v1/messages/count_tokens`. Its implementation uses the same `generation_prompt(...)` renderer as `/v1/chat/completions`. Submit the same system/user content and explicit thinking-on setting through the Messages API shape. Use the returned `input_tokens` as the rendered-prompt count.
2. **Request fields:** Translate canonical manifest settings to the exact documented API field names at serialization time. `enable_thinking` becomes `chat_template_kwargs.enable_thinking`; `repetition_penalty` becomes `repeat_penalty`. Do not mutate the canonical manifest values.
3. **Reuse evidence:** Do not invent a literal rendered-prompt hash. RustingStrata 1.8.9's count endpoint returns a count, not rendered prompt bytes. Use a correctly named deterministic render-contract fingerprint, backed by exact runtime/model/template identity, exact normalized messages and controls, and verified template determinism. Reuse is denied whenever any part of that proof is absent or mismatched. A literal `RenderedPromptSHA256` remains null/unavailable; it must never be populated with a hash of unrendered source text.
4. **Queue release:** Replace the global seven-output release gate with independent lane release. Each baseline scene requires its own baseline approval. Each compound family A/B/C requires approval of its own probe. A failure in one compound family must not block other approved families. Shared runtime identity, ownership or context-application failure continues to hold all Qwen3.6 jobs.

These decisions preserve the seven requests, the four scene budgets, the 4096 context tier, the 384-token template reserve, the 192-token safety margin and the 48-cell matrix definition.

---

## 3. Seven-request pilot: immutable plan

The pilot is seven distinct requests in this exact order. It is not seven repetitions.

| Order | Scene | Condition | Output budget | Pilot disposition |
|---:|---|---|---:|---|
| 1 | BM-CHRON-001 | Thinking-enabled baseline | 1,400 | Baseline candidate |
| 2 | BM-SYNTH-001 | Thinking-enabled baseline | 1,100 | Baseline candidate |
| 3 | BM-WRITE-001 | Thinking-enabled baseline | 1,500 | Baseline candidate |
| 4 | BM-SEMANTIC-001 | Thinking-enabled baseline | 1,200 | Baseline candidate |
| 5 | BM-SYNTH-001 | Preset A, reasoning | 1,100 | Pilot-only probe |
| 6 | BM-WRITE-001 | Preset B, writing | 1,500 | Pilot-only probe |
| 7 | BM-SEMANTIC-001 | Preset C, focused | 1,200 | Pilot-only probe |

The four baseline jobs are the only records eligible for consideration as matrix repetition-one candidates. A/B/C are never repetitions and are never reused as matrix cells.

### 3.1 Context arithmetic

The sole qualified Qwen3.6 context remains 4096. The planner must preserve:

- Template reserve: 384 tokens.
- Safety margin: 192 tokens.
- Full per-scene output budget: unchanged.
- No output clamping and no fallback to an unqualified context tier.

The maximum rendered-prompt counts are:

| Scene | Output budget | Maximum rendered-prompt tokens |
|---|---:|---:|
| BM-CHRON-001 | 1,400 | 2,120 |
| BM-SYNTH-001 | 1,100 | 2,420 |
| BM-WRITE-001 | 1,500 | 2,020 |
| BM-SEMANTIC-001 | 1,200 | 2,320 |

Formula: `rendered_prompt_tokens + 384 + scene_max_tokens + 192 <= 4096`.

These are fit thresholds, not measured token counts. The release sheet must report the actual `input_tokens` returned by the runtime for each scene.

All seven requests use thinking enabled, and the three compound presets change samplers, not prompt content. Therefore four scene preflights cover the four unique scene prompts. The preflight must nevertheless use the same effective thinking control as the subsequent seven requests.

---

## 4. Exact rendered-prompt preflight

### 4.1 Why `/tokenize` is not acceptable

The current engine joins system and user text with blank lines and sends that single string to `POST /tokenize`. The generation path sends two separate OpenAI chat messages. Plain content tokenization does not include RustingStrata's effective chat-template rendering. The current 384-token allowance is not proof that the real template overhead is bounded by 384 tokens.

### 4.2 Use the runtime's own count endpoint

RustingStrata v1.8.9 documents `POST /v1/messages/count_tokens`. The version-pinned source shows that this route:

1. Converts the Messages API body using `messages_body(...)`.
2. Parses the result with the same `chat_request(...)` parser used for chat completions.
3. Applies the same server default reasoning-effort policy.
4. Selects the same effective template and thinking mode with `tpl.with_effort(...)`.
5. Calls `tpl.generation_prompt(...)`.
6. Encodes that rendered prompt with the loaded model tokenizer and returns `{"input_tokens": n}`.

The normal `/v1/chat/completions` route also calls `tpl.with_effort(...)` and `tpl.generation_prompt(...)` on its parsed messages. This is the required source-level reason that the count endpoint is suitable for preflight.

Version-pinned references:

- [RustingStrata v1.8.9 count-token route](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/main.rs#L7307-L7344)
- [RustingStrata v1.8.9 chat-completions route and prompt rendering](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/main.rs#L7346-L7433)
- [RustingStrata v1.8.9 Messages API normalization](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/serve.rs#L1604-L1695)
- [RustingStrata v1.8.9 request field parsing](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/serve.rs#L905-L1005)
- [RustingStrata v1.8.9 API documentation](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/docs/USAGE.md#server-api)

For the current plain-text scenes, an Anthropic system string plus one user text message is normalized to the same internal ordered system/user content as the OpenAI system and user message strings. There are no tools or images in these scene payloads. The executioner must add a regression fixture proving exact normalized role/content equality rather than relying only on this prose statement.

### 4.3 Counting request contract

For each of the four scenes, post to `/v1/messages/count_tokens` while the exact Qwen3.6 model is loaded. Use a Messages body equivalent to:

```json
{
  "model": "<exact current API model ID>",
  "system": "<exact scene SystemPrompt>",
  "messages": [
    {
      "role": "user",
      "content": "<exact scene UserPrompt>"
    }
  ],
  "max_tokens": 1400,
  "thinking": {
    "type": "enabled"
  }
}
```

Replace `max_tokens` with that scene's unchanged budget. The `model` field must identify the already loaded, verified model; it is not permission to switch models during preflight. Do not insert explanatory text, quote wrappers, summaries, separators, or altered whitespace into either prompt field.

The count request must omit any unapproved reasoning-effort or preserve-thinking override. It must use the same server defaults as the subsequent generation. The generation request must explicitly set `chat_template_kwargs.enable_thinking=true`. RustingStrata v1.8.9 maps Messages API `thinking.type=enabled` to that same nested value.

Read `input_tokens` from the count response. Missing, invalid or zero values are a hard preflight failure. Do not fall back to `/tokenize`, characters, estimates, or the 384-token reserve as a substitute.

### 4.4 Fit decision and post-generation parity

Calculate:

```text
RequiredContextTokens =
    RenderedPromptTokens
  + 384
  + RequestedMaxTokens
  + 192

Fit = RequiredContextTokens <= 4096
```

Because `input_tokens` already counts the rendered prompt including its template, retain the configured 384 tokens as an **additional fixed headroom reserve** for this campaign, not as an estimate of unknown template overhead. This deliberately conservative treatment preserves the manifest's original 384/192 reserves and all four supplied fit thresholds. Do not subtract template tokens from the reserve or lower it in this increment.

If not fit: hold that scene's pilot jobs. Do not dispatch that scene with a smaller output limit or another context tier.

For every generated request, compare `usage.prompt_tokens` with that scene's preflight `input_tokens`. They must match exactly. Missing usage or a mismatch marks the run as a preflight-parity failure, makes it ineligible for reuse, and holds the affected scene's remaining jobs pending review. Do not silently accept the old provisional-fit warning as a pass.

Record at minimum:

- Count endpoint route and response.
- Exact scene SHA and exact source prompt SHA.
- Exact normalized role/content fingerprint used for the count request.
- Count timestamp, API model ID, runtime build and runtime/model hashes.
- Thinking controls and server defaults used by both routes.
- Measured `input_tokens`, unchanged `max_tokens`, reserves, computed requirement and fit result.
- Post-generation `usage.prompt_tokens` and parity outcome.

---

## 5. Request parameter translation

The manifest remains the canonical definition. Keep the sampler keys and values in the manifest unchanged. Add a translation layer to the request serializer.

| Canonical manifest property | RustingStrata 1.8.9 request property | Required treatment |
|---|---|---|
| `enable_thinking` | `chat_template_kwargs.enable_thinking` | Explicit nested boolean; true for all seven pilot requests |
| `repetition_penalty` | `repeat_penalty` | Rename only during serialization |
| `temperature` | `temperature` | Pass through |
| `top_p` | `top_p` | Pass through |
| `top_k` | `top_k` | Pass through |
| `min_p` | `min_p` | Pass through |
| `presence_penalty` | `presence_penalty` | Pass through |

The v1.8.9 server parser reads thinking from `chat_template_kwargs.enable_thinking` and repetition control from `repeat_penalty`. The previous root-level `enable_thinking` and `repetition_penalty` fields are not valid substitutes.

Requirements:

1. Preserve the exact manifest parameters as `RequestedPresetParameters`.
2. Record the exact serialized request fields separately as `SerializedRequestParameters`.
3. Fail closed on unknown canonical parameter names; do not silently serialize unsupported names.
4. Do not emit both old and corrected aliases.
5. Preserve the full original request JSON and its SHA-256.
6. Record `PresetSerializationStatus=DOCUMENTED_API_FIELDS_SERIALIZED`.
7. Record `PresetRuntimeEffectStatus=NOT_ECHOED_BY_RUNTIME` unless the runtime supplies authoritative effective sampler readback. Do not claim server readback where none exists.

A request passing JSON serialization is not proof that the sampler was applied. The v1.8.9 parser source verifies that the corrected fields are read by the server; the runtime does not echo all effective sampler values through `/props`.

---

## 6. Identity and exact baseline reuse

### 6.1 Do not fabricate a rendered-prompt hash

RustingStrata v1.8.9's documented count endpoint returns an integer token count, not rendered prompt bytes. The `/props` response exposes context and build information, not the active rendered template body. Therefore this implementation cannot truthfully record a literal `RenderedPromptSHA256` from those endpoints.

Do not store the source-text prompt hash under that name. Do not claim the scene source hash is a hash of the rendered prompt. Keep:

- `RenderedPromptSHA256 = null`
- `RenderedPromptHashAvailable = false`

### 6.2 Deterministic render-contract fingerprint

Use a separate exact-match contract with distinct fields:

**Template/renderer identity**

- Exact RustingStrata executable SHA-256.
- Exact Qwen3.6 GGUF SHA-256.
- Exact API model ID, compared by full ordinal equality, not substring match.
- Exact server `build_info` from `/props`.
- Exact server launch argument vector and relevant environment-variable fingerprint.
- Effective renderer mode and source descriptor, including whether `--jinja` or `--chat-template` was supplied.
- Effective reasoning-effort, thinking and preserve-thinking controls.
- Applied context `n_ctx=4096`, confirmed after every start/restart.
- Exact runner SHA-256 and manifest SHA-256.

For the present lifecycle launch, the server arguments are recorded in `RustingStrataLifecycle.ps1`; `--jinja` and `--chat-template` are not supplied. The v1.8.9 documentation says Jinja mode is off by default. The effective template selection is therefore pinned by the exact runtime/model pair and the recorded launch configuration. If the executioner discovers a different target launch configuration, the identity changes and reuse fails.

**Prompt input identity**

Create a canonical UTF-8 fingerprint of the exact ordered internal messages after normalization:

- system role + exact system content;
- user role + exact user content;
- no added separator, trimming, line-ending normalization or whitespace rewrite;
- exact thinking/preserve-thinking/reasoning-effort controls that influence rendering;
- exact template/renderer identity above.

Record this as `PromptInputFingerprintSHA256`. Combine it with the renderer identity to create `RenderContractSHA256`.

This is a hash of the exact inputs and renderer contract, **not** a hash of rendered prompt bytes. Name it accurately.

### 6.3 Determinism gate and reuse rule

A pilot baseline may be reused as matrix repetition one only if every condition below passes:

1. Exact API model ID equality.
2. Exact model GGUF and runtime executable hashes.
3. Exact runtime build and launch/environment identity.
4. Exact renderer/template identity and explicit effective thinking controls.
5. Template determinism is verified for these prompts. If the active template can introduce variable time, random, request-specific or other external content, or if that behaviour cannot be ruled out, reuse is denied.
6. Exact prompt input fingerprint and render-contract fingerprint.
7. Exact scene file and scene prompt hashes.
8. Same qualified context, 4096, and same measured rendered-prompt token count.
9. Exact requested output budget.
10. Exact preset ID and canonical parameter values.
11. Exact serialized request fields and request-contract hash.
12. Exact manifest and runner identity.
13. Generation returned `finish_reason=stop`, no warnings, non-empty visible output, and `usage.prompt_tokens` exactly equalled the preflight count.
14. Individual semantic review status is `APPROVE`.

If any field is missing, different, unverified or ambiguous, set `ReuseEligible=false` and generate a fresh matrix repetition one when that lane is released. Do not let missing data default to equality.

This deterministic render-contract is the accepted alternative to a literal rendered-prompt hash for this RustingStrata version. It is valid only because the same immutable renderer, model/template source, normalized messages and render controls deterministically produce the same prompt. If the executioner cannot verify that determinism, the conservative outcome is **zero pilot reuse**, not a weaker equivalence test.

Only the four baseline pilot records can pass this process. A/B/C probes always remain pilot-only, even if their scene and preset otherwise match a matrix condition.

---

## 7. Independent lane and cell release

### 7.1 Why the current gate is wrong

The current `Release-ECQwenFullQueue` function requires all seven pilot jobs to complete cleanly and all seven to be marked APPROVE before creating the 48-job matrix. That directly conflicts with `ContinueApprovedLanes` and makes one failed A/B/C probe block all unrelated approved lanes.

Replace the global release condition with a lane-specific release operation. Do not create a hidden global approval flag that still blocks all lanes.

### 7.2 Release units

The 48-cell matrix remains exactly:

- Baseline family: 4 scenes × 1 baseline condition × 3 repetitions = 12 cells.
- Compound A family: 4 scenes × 1 preset × 3 repetitions = 12 cells.
- Compound B family: 4 scenes × 1 preset × 3 repetitions = 12 cells.
- Compound C family: 4 scenes × 1 preset × 3 repetitions = 12 cells.
- Total: 48 cells.

Release is partitioned as follows:

| Release unit | Pilot approval required | Cells it may release |
|---|---|---:|
| Baseline / BM-CHRON-001 | Order 1 baseline APPROVE | 3 |
| Baseline / BM-SYNTH-001 | Order 2 baseline APPROVE | 3 |
| Baseline / BM-WRITE-001 | Order 3 baseline APPROVE | 3 |
| Baseline / BM-SEMANTIC-001 | Order 4 baseline APPROVE | 3 |
| Preset A / reasoning | Order 5 A probe APPROVE | 12 |
| Preset B / writing | Order 6 B probe APPROVE | 12 |
| Preset C / focused | Order 7 C probe APPROVE | 12 |

The baseline unit is scene-specific. A compound probe approval releases that preset's four-scene family, not the other two compound families.

### 7.3 Review and release states

Each pilot job retains its individual technical status and individual human review. Required review outcomes:

- `APPROVE`: technically complete, no warning, prompt-count parity passes, semantic review passes.
- `REJECT`: output fails the stated task/constraints; only its release unit is rejected unless it exposes a scene-wide or runtime-wide defect.
- `HOLD`: evidence incomplete, ambiguous, warning-bearing, or requires repair/review.

A `CompletedWithWarnings` run is not eligible for APPROVE or reuse. A release action must re-check all corresponding run records at release time; stale cached approval alone is insufficient.

The release command/API should accept an explicit release-unit identifier and build only its cells. It must not create cells from unapproved units. It must display the exact unit, pilot RunId(s), scene/preset identity, reuse decision and number of fresh generations before requiring an explicit operator confirmation.

### 7.4 Failure isolation

- **Shared runtime failure:** wrong API model identity, runtime hash/build mismatch, PID/port ownership conflict, unexpected applied context, failed unload/stop ownership check or changed shared runtime identity. Hold every queued Qwen3.6 pilot/matrix lane for that model.
- **Scene/preflight failure:** token-count endpoint unavailable, prompt count not fitting 4096 with full output and reserves, or post-generation prompt-token mismatch. Hold all four preset conditions for that scene, because the prompt and thinking mode are shared across its baseline/A/B/C requests. Other scenes remain independently eligible.
- **Compound semantic failure:** A/B/C output fails its task or review. Hold that compound family only. Approved baseline scene units and the other approved compound families remain releasable.
- **Baseline semantic failure:** hold that scene's baseline unit. Do not automatically reject A/B/C for all scenes; however, any scene-wide hard provenance/constraint defect found in the baseline review must be assessed against the corresponding compound probe before its family is released.
- **Process/recovery uncertainty:** if unload, stop or ownership cannot be confirmed, no additional Qwen lane may start. Preserve state for recovery; do not terminate by process name.

No one failed probe may block an unrelated approved lane. No lane-level failure may override a shared-runtime hold.

---

## 8. Required implementation and diagnostics

This is the complete bounded implementation scope for the Executioner. It is not permission to revise unrelated campaign work.

### A. Preflight and records

- Replace Qwen use of `/tokenize` with `/v1/messages/count_tokens`.
- Build the Messages count payload from the same canonical scene fields used for the OpenAI completion request.
- Add a fixture proving the normalized system/user roles and contents are byte-for-byte equivalent across the count and generation request constructions.
- Record returned `input_tokens`, renderer identity, prompt input fingerprint, render-contract fingerprint and computed fit plan.
- After generation, assert exact equality between preflight `input_tokens` and `usage.prompt_tokens`.
- Preserve all current 4096/384/192/full-output rules and scene-local holds.

### B. Request serializer

- Add an explicit canonical-to-RustingStrata field map.
- Nest thinking under `chat_template_kwargs.enable_thinking`.
- Map `repetition_penalty` to `repeat_penalty`.
- Assert no old root-level aliases are emitted.
- Retain canonical manifest settings and serialized request settings separately.
- Do not falsely claim runtime readback for sampler values.

### C. Identity and reuse

- Extend runtime verification to require exact API model ID equality against the qualified identity.
- Record `/props` build info and exact launch/environment identity.
- Record `TemplateIdentitySHA256`, `PromptInputFingerprintSHA256`, `RenderContractSHA256`, and an explicit determinism result.
- Keep literal rendered prompt hash null/unavailable.
- Implement fail-closed baseline reuse using every condition in §6.3.
- Add negative tests for missing/different API ID, runtime/model hash, launch arguments, template identity, prompt fingerprint, context, output cap, preset, request fields, runner/manifest, finish reason, warning, semantic review and prompt-count parity.
- Add positive fixtures only for complete exact-match records with verified deterministic rendering.
- Verify that all A/B/C records are categorically ineligible for matrix reuse.

### D. Lane release

- Replace the all-seven approval gate with explicit baseline-scene and compound-family release units in §7.2.
- A release operation must create only cells for its approved unit.
- Store approval per unit with reviewer, timestamp and exact source RunId(s).
- Revalidate underlying pilot evidence each time a release is attempted.
- Do not add a bypass or "approve all seven" shortcut.
- Preserve shared-runtime and scene-level failure scopes in §7.4.

### E. Regression diagnostics

At minimum, add tests for:

1. Exact count endpoint path, request shape and `input_tokens` response parsing.
2. Count request and completion request normalize to identical system/user messages.
3. Thinking enabled is explicit and equivalent in both routes.
4. `repetition_penalty` is serialized as `repeat_penalty`.
5. Old invalid root aliases are absent.
6. Exact API model ID matching rejects suffix/prefix lookalikes.
7. Exact context formula and unchanged output cap for all four scenes.
8. No generation is dispatched for a scene whose count does not fit.
9. Post-generation `usage.prompt_tokens` parity mismatch makes the record non-reusable and holds that scene.
10. A complete deterministic render contract can qualify an otherwise exact baseline candidate.
11. Missing or ambiguous template determinism forces zero reuse.
12. All four baseline records alone are reuse candidates; A/B/C are categorically pilot-only.
13. One rejected A probe does not block approved B, C or baseline scene units.
14. One rejected B probe does not block approved A, C or baseline scene units.
15. One rejected C probe does not block approved A, B or baseline scene units.
16. A scene fit failure holds all four conditions for that scene but not the other three scenes.
17. A shared runtime/API/ownership/context identity failure holds every Qwen3.6 lane.
18. Unload/stop uncertainty prevents the next runtime start.

Update existing diagnostics that currently assert the use of `/tokenize` or the global `Release-ECQwenFullQueue` gate. Static text-presence checks are not sufficient on their own; include functional fixtures against the helper logic and queue-state transitions.

---

## 9. Acceptance checklist and return format

The Executioner should return an implementation checkpoint with:

- New branch and exact head SHA; do not add this work to accepted PR #7.
- Changed file list and before/after blob SHA.
- Count-endpoint parity fixtures and their results.
- Exact serialized request examples for baseline and A/B/C, with requested and serialized settings shown separately.
- A per-scene preflight table showing actual `input_tokens`, reserve, output cap, total required context and fit result.
- Runtime/build/model/API identity fields and exactness outcomes.
- A reuse eligibility table for the four baselines, stating each failed condition and why. Do not imply reuse before an actual record exists.
- Lane release test matrix proving independent approvals/holds.
- All diagnostic totals and package/installer results relevant to the changed files.
- Explicit statement that no user target action, inference or queue release occurred during implementation verification.

The pilot release sheet must still end with one of: **READY FOR USER AUTHORIZATION**, **HELD**, or **BLOCKED**, and stop for approval.

---

## 10. Source references

### Current LocalAI accepted implementation candidate

- [PR #7 accepted head](https://github.com/ianbencher-hash/localai/tree/8d164b4fb2d58fef83e7d5c836360f0c6932871d)
- [Current Qwen count/prompt generation and reuse code](https://github.com/ianbencher-hash/localai/blob/8d164b4fb2d58fef83e7d5c836360f0c6932871d/LocalAI/Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1)
- [Current campaign manifest](https://github.com/ianbencher-hash/localai/blob/8d164b4fb2d58fef83e7d5c836360f0c6932871d/LocalAI/Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json)
- [Current Qwen lifecycle launch arguments](https://github.com/ianbencher-hash/localai/blob/8d164b4fb2d58fef83e7d5c836360f0c6932871d/LocalAI/Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1)
- [Current execution-campaign diagnostics](https://github.com/ianbencher-hash/localai/blob/8d164b4fb2d58fef83e7d5c836360f0c6932871d/LocalAI/Launcher/Engine/Diagnostics/Test-ExecutionCampaignV05.ps1)

### RustingStrata v1.8.9 source and documentation

- [Count endpoint implementation](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/main.rs#L7307-L7344)
- [Chat completion renderer](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/main.rs#L7346-L7433)
- [Messages-to-chat request translation](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/serve.rs#L1604-L1695)
- [OpenAI request parser and sampler/thinking names](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/serve.rs#L905-L1005)
- [Message content normalization](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/src/chat.rs#L157-L215)
- [API request field documentation](https://github.com/RustingStudio/RustingStrata/blob/v1.8.9/docs/USAGE.md#server-api)

---

**Final design disposition:** The four readiness defects are resolved at design level. Implementation remains outstanding. The seven-request pilot remains held pending implementation, diagnostics, updated measured preflight results, and the PM/user authorization explicitly required by Issue #5.
