
# LocalAI Standalone Workbench Implementation Gap Review v0.1

Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Branch: uploaderworkaround  
Purpose: source-level review before implementing the integrated campaign v0.5 patch. This records inspected code behaviour, not target-side execution results.

## Source files inspected

- LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1
- LocalAI/Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1
- LocalAI/Launcher/Engine/PipelineEngine.ps1
- LocalAI/Launcher/Modules/RuntimeManager/run.ps1
- LocalAI/Config/Benchmarks/Standalone/Registry.json
- LocalAI/Config/GenerationProfiles/KoboldCpp/*.json
- Existing Kestrel Gemma control, Phi/Phi specialist candidate and Nemotron dual-specialist candidate definitions.

## Findings that change the implementation plan

### 1. Registry validation is hard-coded to 14 scenes and four assignments per model

The active standalone runner checks:
- exactly 14 uniquely identified registered benchmark scenes;
- exactly four assignments per active model pack;
- every pack assignment must exist in the scene registry.

The current registry has 14 active scenes and each active model pack has four assignments. BM-TRACE-001 exists only at:

AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACE-001.json

Its SHA-256 is:
3a8c446d36d94f86f2a334a6e5ab1adc88230d55

It is staged, not active. DeepSeek's current four role assignments must not be overwritten or replaced to make room for the trace scene.

**Required change:** make registry validation schema-driven rather than hard-coded to 14/four. Add an explicit supplemental role-assignment or campaign-scene mechanism so BM-TRACE-001 can be linked to DeepSeek trace-only without changing the old four-scene pack. Include exact scene hash, source/provenance and output-role contract. Preserve all historical assignments.

### 2. Existing queue records have no independent campaign/lane/cell state

Current queue jobs primarily store JobId, ModelId, BenchmarkId, PresetId, dates, attempts, outcome and post-run idle state. They do not encode CampaignId/CampaignVersion, LaneId and independent lane status, CellId for model+scene+context+preset, pilot RunIds and approval decision, exact context choice and context-plan hash, request/prompt/source hashes, dependency or hold reason, or eligible-versus-held queue disposition.

The current queue runner does iterate selected jobs serially and continues after an individual failed job. That is not enough for campaign fallback: it does not know a failure should hold only one preset lane while unrelated approved lanes remain eligible, and it cannot exclude held jobs when a queue is resumed.

**Required change:** add a versioned campaign manifest and queue-job extension with explicit lane/cell state, status transitions and dependency rules. Preserve migration of old queue entries. Run only Approved/Queued cells. A failure updates only its lane/cell unless it is a shared model/runtime/API identity failure. The unattended default continues remaining approved cells. Provide initial selection for all approved lanes versus remaining viable lanes. Do not delete or rewrite held jobs.

### 3. The current tokenizer is usable, but the benchmark path can silently change the output condition

The shared PipelineEngine.ps1 contains:
- Get-LocalAIKoboldContextLimit, which queries the active KoboldCpp context;
- Get-LocalAIKoboldMessageTokenCount, which sends the exact constructed message list to /api/extra/tokencount;
- Invoke-LocalAIChatCompletion, which builds messages according to SystemPromptPolicy, token-counts them and computes the output budget.

Crucial issue: Invoke-LocalAIChatCompletion can automatically reduce applied max_tokens when the full requested cap does not fit the available context. It logs the reduction, but still sends a different request. This is useful for ordinary chat; it is not valid for a controlled benchmark where the scene's output allowance must remain unchanged.

**Required change:** add a benchmark strict-budget mode. It must build the exact same rendered messages, query the exact tokenizer/context, record tokenizer/runtime identity and prompt token count, then refuse dispatch when:

prompt tokens + unchanged requested output cap + safety reserve > effective context.

Do not reduce MaxTokens, truncate prompt content or use a shorter response allowance to force the request through. Existing ordinary chat/pipeline behaviour must remain backward compatible unless explicitly opted into strict mode. Save a failed preflight record with no generation request sent.

The tokenizer count is model/runtime-dependent. Do not use character estimates as an exact token count. If exact tokenizer is unavailable, mark any estimate provisional and block long-queue approval until actual pilot evidence confirms fit.

### 4. Per-scene context requires a controlled runtime launch override

The standalone runner records the active model launch profile's ContextSize. Runtime Manager's Start-OrSwitchModel currently resolves launch profiles by exact GGUF ModelFile; Get-OrCreateKoboldLaunchProfile creates defaults at context4096 and refuses duplicate exact-model profiles. It does not expose a context override parameter.

The runner currently cannot select context independently by scene without a separately implemented launch path. Editing the permanent model profile in place would risk changing existing single-model and pipeline behaviour.

**Required change:** implement a temporary, journaled context override for benchmark jobs. It must derive a validated effective launch profile from the original; change only the intended temporary context field; keep exact GGUF, backend, layers, port, host, threads, projector and all other model settings unchanged; preserve the original profile byte-for-byte; stop/unload and reload only at a safe job boundary when context differs; verify exact active model identity and applied context before generation; restore original runtime/profile state after completion or failure; and never leave a temporary override active after crash/recovery.

The exact mechanism must reuse Runtime Manager's owner-aware process lifecycle rather than starting unmanaged duplicate servers.

### 5. Current runner already has useful evidence and recovery mechanisms

The standalone runner already captures model/profile/scene/registry hashes, model path/size/mtime, runtime process PID/details, active API model ID, serialized request/response, prompt/completion token counts, output, finish reason, truncation, status, timing and schema validation. It stores JSON/TXT run evidence append-only and refuses filename collisions. It checkpoints each queue job and attempt history. The Windows processor ceiling uses the existing recovery-safe temporary transaction and finally restoration.

Keep these facilities. Extend records rather than replacing them. Add prompt hash, rendered message hash, request hash, applied context, strict budget decision, actual versus requested parameters, CampaignId/LaneId/CellId and pilot-review provenance.

The current standalone request path is non-streaming. Live output-loop detection/stream checkpoints must be a distinct later capability if not safely available in the current request API; do not claim this runner already supports it.

### 6. Qwen RustingStrata is a separate runtime adapter

The current standalone runner binds to the existing KoboldCpp Runtime Manager and /v1 API. Do not route RustingStrata through that code path or change the manager to assume every engine has the same lifecycle.

Qwen needs a distinct RustingStrata adapter that captures exact runtime/model hashes, API identity, context, request JSON, finish reason, response fields, health, explicit unload, exact process ownership and recovery. Context groups must start/unload/restart the Qwen server only at stage boundaries. Technical API smoke has passed for Qwen3.6; semantic pilot and long queue are still unimplemented.

Qwen4 uses its separate exact GGUF + read-only PLE path and requires its own context/memory/lifecycle qualification. Do not assume Qwen3.6 success qualifies Qwen4.

### 7. Pipeline pilot must reuse current definitions and preserve orchestrator constraints

Current configurations include:
- five-stage validated Gemma Kestrel control;
- six-stage Phi/Phi specialist Kestrel candidate;
- six-stage all-Nemotron dual-specialist candidate.

The first matched pilot should use control and Phi/Phi candidate unchanged. Do not select the all-Nemotron variant for both chronology and knowledge based on chronology evidence alone. Record stage-level and end-to-end completion. Stheno writer/final stages are currently not fully qualified; an incomplete final route remains Incomplete even when specialist stages pass.

The causal DeepSeek→Gemma pilot may consume only API message.reasoning_content; ordinary assistant final content must be archived for diagnosis but never handed downstream or scored. The semantic-claim support pilot compares direct Gemma against Phi audit → Gemma. A candidate advances only after the support-model standalone role sample is useful and evidence-bounded.

Preserve the current task-graph contract: exact original prompt obligation ledger, source bindings, bounded single-role tasks, typed handoffs/dependencies, deterministic gates, one plan plus one repair, serial execution, and complete final obligation coverage. The current task-graph code is a declarative validator, not yet a live dynamic planner.

### 8. No launcher preset change is currently supported

Current profile values have plausible model-card/setup provenance but are not yet supported by the new repeated semantic results:
- Gemma26B official1.0/0.95/64 remains a control.
- Phi4 current0.0 remains a baseline; test0.2/0.4, thinking/template still unverified.
- Nemotron reasoning1.0/1.0 remains baseline; N4 is chronology-only challenger; tool-calling remains separate.
- DeepSeek0.6/0.95 remains control for trace-only evaluation.
- Stheno/Ornith no immediate promotion.

Qwen3.6 API smoke and uncalibrated CLI throughput are technical evidence only. They do not justify a sampler change.

**Required promotion mechanism:** after campaign scoring, compare each active generation profile by exact model/runtime/role/task envelope. Use KEEP_AS_IS, ADD_VERSIONED_ROLE_PRESET, PROMOTE_VERSIONED_DEFAULT or NO_EVIDENCE. Preserve every existing preset ID/value because pipeline JSON files refer to them. Only add versioned IDs after three independent task-successful outputs and manual semantic review. Keep no-change profiles unchanged.

## Integrated delivery boundary

The next substantive release should contain all the following together:
- Qwen seven-request pilot, per-scene context planner, strict token/output fit, manual review and strict pilot reuse;
- full Qwen48 queue split into eligible core/preset/scene-context/conditional lanes;
- legacy42–48 batch, BM-TRACE supplemental role assignment and lane fallback;
- three-scenario matched support-model pipeline pilot and stage-level evidence;
- launcher preset audit/promotion mechanism with immutable existing IDs;
- temporary context override and process recovery;
- BAT menus, regression tests, rollback, baseline benchmark and at least one optimization attempt.

A pilot-only mini-release followed by queue/fallback hotfixes is explicitly not acceptable.


## 9. Existing 80-run qualification index and current launcher decision

The active QualificationIndex.json was parsed directly. It contains 80 records from the 2026-12-24 broad standalone campaign: 20 each for Gemma 4 26B A4B, Stheno v3.2, Nemotron 3 Nano 4B and Phi-4-mini-instruct, across each model's four original assigned scenes and five experiment conditions.

Across all 80 indexed records:
- FinishReason=stop: 80/80.
- WasTruncated=false: 80/80.
- HumanSemanticReview=Pending: 80/80.
- TaskSuccess=NotScored: 80/80.
- QualificationStatus=UNQUALIFIED: 80/80.
- Confidence=INSUFFICIENT_SINGLE_RUN.
- TelemetryStatus=Unavailable_TimerFallback; temperature, CPU/GPU utilization and VRAM values are null.

The recorded context sizes were 3072, 4096 and 6144, but those were experiment-level launch settings, not a validated per-scene prompt/output fit plan. No run has enough repeated semantic evidence to promote a profile preset.

Current installed single-model profile controls:
- Gemma 4 26B: Balanced=temperature1.0/top_p0.95/top_k64.
- Phi-4-mini: Balanced=temperature0.0; the profile explicitly says this is an official model-card example, not a universal vendor rule. Thinking/template control has not been verified.
- Nemotron 3 Nano reasoning profile: Balanced=temperature1.0/top_p1.0; tool calling is a distinct setting. Exact KoboldCpp thinking/template control is not yet verified.
- DeepSeek R1: all four modes intentionally remain temperature0.6/top_p0.95 with UserMessageOnly policy.
- Stheno: Balanced=temperature1.12/top_k50/min_p0.075/repetition1.1; Analytical-Conservative0.8 is marked Experimental, not promoted.

Therefore current evidence supports **NO_EVIDENCE / KEEP_AS_IS** for launcher-default promotion. The planned Gemma, Phi and Nemotron role-specific repeats are needed before deciding on a new versioned role preset. DeepSeek's trace-only evaluation does not by itself justify a sampler change. Qwen3.6 technical API/throughput evidence does not justify any single-model or KoboldCpp default change.

The 80 runs are useful completed-generation and technical-reliability evidence, but they must not be mistaken for 80 semantic passes, nor for a repeated preset comparison. Their raw outputs remain available for subsequent human review if the required input/rubric/version details still match; do not retroactively score them against a changed rubric without marking the rubric version.
