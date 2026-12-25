# LocalAI Executor Handoff v0.2.8

Date: 2026-12-25  
Repository: `ianbencher-hash/localai`  
Branch: `uploaderworkaround`  
Supersedes current programme pointers in Qwen handoff v0.2.7.

## Start here

**Current authority:** `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md`

Supporting files:
- Qwen technical target history: `AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt`
- Capability/preset research: `AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md`
- Current programme snapshot: `AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0715_v0.3.md`
- Orchestrator reconciliation: `AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md`
- Legacy workbench notes: `AutomatedUploads/Documentation/LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.4.txt`
- Task-graph foundation: `AutomatedUploads/Documentation/TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt`
- Pipeline evidence/disposition: `AutomatedUploads/Documentation/BENCHMARK_PIPELINE_DISPOSITION_v0.14.0.txt`, `PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt`
- Source-level installed-workbench gap review: `AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md`
- Current launcher preset review: `AutomatedUploads/Documentation/SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md`

This handoff integrates the new rules from this chat with the existing orchestrator-chat plan. Do not read the Qwen chat notes as a replacement for the task-graph architecture.

## 1. Qwen3.6 technical status: target-qualified for semantic pilot only

Exact model: `Qwen3.6-35B-A3B-UD-Q2_K_XL`  
Model SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

Runtime: RustingStrata 1.8.9 Windows x64 / Vulkan  
Runtime SHA-256: `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`  
API: `http://127.0.0.1:8081`

**API smoke passed:** RunId `20261225_064253_897_debbbe0a`. Three consecutive repetitions each returned exact visible `QWEN36_RUNTIME_OK`, each with `finish_reason=stop`, and the API model ID matched.

**Unload/stop passed:** POST `/api/unload` returned `success=true`, `unloaded=true`, `waiting=0`. Exact PID1224/process ownership was revalidated and PID1224 stopped. StopPhase=Completed; UnloadStatus=Confirmed.

**Separate technical CLI benchmark passed:** RunId `20261225_064539_363_be43aee3`, exit0, 116.83 sec. Context4096, prompt sizes512/2048, generation128, two repetitions, four threads, Vulkan. Results:
- prompt512: prefill44.4 tok/s; decode38.6 tok/s (31.5–45.8)
- prompt2048: prefill71.0 tok/s; decode45.6 tok/s (43.4–47.8)

Runtime defaults were used; no calibration. This is one short throughput sample only. CPU temperature and dedicated GPU memory telemetry were not measured. Do not promote semantic quality, role fit, thermal safety or peak VRAM from this evidence.

**Next Qwen3.6 semantic work:** seven-request viability pilot (four existing scene baseline generations plus one sample from each compound preset family), per-scene context fit, then human review. Do not launch the 48-request queue directly.

## 2. Qwen pilot and long queue

Four unchanged common comparison scenes:
- `BM-CHRON-001`
- `BM-SYNTH-001`
- `BM-WRITE-001`
- `BM-SEMANTIC-001`

Seven-request pilot:
1. One thinking-enabled baseline on each of the four scenes.
2. Compound preset A probe on BM-SYNTH-001.
3. Compound preset B probe on BM-WRITE-001.
4. Compound preset C probe on BM-SEMANTIC-001.

Each scene's context is chosen independently. Use exact rendered prompt/template/tokenizer, unchanged MaxTokens/output allowance and runtime reserve. Hold that scene's context and output cap constant across sampler-only presets. If the exact tokenizer is unavailable, mark estimates provisional and do not release the long queue until actual pilot evidence confirms fit/no truncation. Never silently lower output allowance.

The full matrix remains 48 requests per model: four scenes × four profiles (baseline plus three compound presets) × three fresh repetitions. If all seven pilot samples qualify as exact full-queue cell repetition1, 41 more requests finish the matrix. Any nonmatching pilot stays pilot-only and the missing full-queue work remains due.

Pilot review is a human approval gate. A single weak semantic output should normally be HeldForReview, not automatically rejected; deterministic failure can hold the affected lane immediately. Use targeted repeat where a one-sample decision would discard a substantial lane.

Qwen4 remains a distinct unqualified model + PLE + runtime track. Its Q8_0 PLE at `E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file` stays strictly read-only. Implement its independent RustingStrata 1.8.9 PLE-disk lifecycle, exact model/PLE checks, memory/paging checks, API smoke, unload, owner-aware stop and recovery before any Qwen4 semantic pilot.

## 3. Long-queue resilience: independent lanes and fallback

The long queue must not be a single all-or-nothing batch. The same integrated implementation patch must include independent core, exploratory, scene/context and conditional lanes.

A failed preset probe should hold only that preset family. A failed scene/context cell holds only its dependent repetitions. A shared model/runtime/API identity failure stops all dependent lanes. Other approved lanes must remain runnable without hotfixing.

Persist lane statuses and RunIds. The unattended default is to continue remaining approved lanes after recording a failure; no repeated Y/N prompt in a long overnight queue. Offer an initial choice to run all approved lanes or only remaining viable ones. Held/repaired configurations become new versioned lanes/batches; never overwrite the failed pilot or edit the original queue history.

This fallback, the pilots, context planner, full queue, BAT interface, regression tests and recovery logic must ship together in one implementation patch. No pilot-only mini-release.

## 4. Targeted legacy-model batch: 42 core, up to 48

Do not repeat the old 60-job all-active-pack registry batch wholesale. Retain existing per-model scene assignments and evidence. Test only roles with a real remaining qualification question:

| Model | Role/scene question | Core requests |
|---|---|---:|
| Gemma 4 26B A4B | Evidence synthesis: four-temperature BM-SYNTH ladder, then baseline vs selected condition on BM-SEMANTIC | 18 |
| Phi-4-mini-instruct | Bounded claim audit: temperatures0.0/0.2/0.4 on BM-AUDIT, then baseline vs selected on BM-SEMANTIC | 15 |
| Nemotron 3 Nano 4B | Chronology only: official reasoning baseline vs observed compound N4 on BM-CHRON | 6 |
| DeepSeek R1 Distill Llama 8B | Extracted API `reasoning_content` trace only on BM-TRACE-001 | 3 |
| **Total** |  | **42** |

Nemotron may add six one-factor follow-up requests only if N4 replicates and beats baseline. Do not infer NPC knowledge, audit or planning capability from chronology.

Excluded from this batch:
- Stheno: prior strict writing/integration/revision evidence is not sufficient for a broad requalification. A dialogue-length signal alone is not enough.
- Ornith: remains quarantined due looping/truncation and unsupported attribution.
- Qwen3-VL: no text-only scene.
- Gemma 4 12B: no credible role-specific question currently justifies it.
- Qwen models: separate RustingStrata track, not silently added to KoboldCpp.

The requested 40–70 range is served by 42 core requests, up to48 conditionally. Do not pad it.

## 5. First three-scenario multi-model pipeline pilot

Retain the orchestrator's cumulative engineering benchmark and benchmark fixed pipelines against direct controls. Start with one matched control/candidate pair per scenario; only expand routes that show measurable final-value improvement and pass hard constraints. Planned 16–17 model completions total for first screening.

**A. Closed-world RPG chronology/knowledge/player agency**
- Control: existing validated five-stage Gemma Kestrel control, unchanged.
- Candidate: existing v0.15.0 six-stage Phi/Phi specialist Kestrel, unchanged.
- Phi hypothesis: concise chronology extraction and NPC-knowledge/player-agency handoffs improve Gemma adjudication compared with broad analysis.
- Preserve original Kestrel input, calculation plan, authoritative facts, token budgets, prompts and output gates.
- Score every stage and the end-to-end result. Stheno writer/final integration remains unqualified; if it fails, pipeline is incomplete even if Phi/Gemma stages succeeded. Do not misattribute downstream failures.
- Conditional challenger: only if Nemotron chronology qualifies and Phi knowledge extraction qualifies, create a mixed Nemotron chronology + Phi NPC knowledge version. Do not select v0.15.1 all-Nemotron dual specialist without separate knowledge evidence.

**B. Causal evidence analysis**
- Control: Gemma direct on BM-CAUSAL-001.
- Candidate: DeepSeek extracted `reasoning_content` from BM-TRACE-001, passed explicitly as untrusted evidence to Gemma, which independently checks the original source.
- Run only if the standalone trace is complete/useful/non-looping. Never pass DeepSeek ordinary assistant final content.
- Reuse a standalone trace only if complete request identity is identical.

**C. Seeded claim/semantic verification**
- Control: Gemma direct on BM-SEMANTIC-001.
- Candidate: Phi bounded claim/evidence audit, then Gemma receives original prompt/source plus clearly untrusted Phi handoff and produces the same final contract.
- Run only if Phi standalone audit output is useful and evidence-bounded.

Each candidate is worthwhile only if matched final output improves without unsupported claims or unacceptable failure risk. Expand credible pilots to three fresh independent matched results. Do not add Ornith; do not add a Stheno writer to these short micro-pipelines; do not manufacture extra stages.

## 6. Single-model launcher preset review

After the new standalone runs, audit each current `GenerationProfiles` and launcher default by exact model/runtime/role/task envelope. Decide `KEEP_AS_IS`, `ADD_VERSIONED_ROLE_PRESET`, `PROMOTE_VERSIONED_DEFAULT` or `NO_EVIDENCE`.

Do not change values behind existing preset IDs because active pipelines refer to them. Add new versioned preset IDs and preserve old IDs/values. Promote launcher defaults only after three fresh independent repetitions, manual semantic review, repeatable role-specific improvement and no critical source/agency/contract violation. Token rate, completion status or valid JSON alone do not justify promotion.

Current evidence-driven dispositions:
- Gemma26B: retain official1.0/0.95/64 control pending synthesis/semantic testing.
- Phi4: retain 0.0 current baseline; test .2/.4; thinking/template state remains unverified unless runtime proves it.
- Nemotron: retain official1.0/1.0 reasoning control; N4 is chronology-only candidate. Keep tool-calling settings separate.
- DeepSeek: trace-only evidence cannot justify sampler default changes.
- Stheno and Ornith: no preset promotion in this campaign.
- Qwen3.6/Qwen4: no KoboldCpp defaults; separate RustingStrata profiles only after semantic results.

If evidence supports a launcher update, include versioned profiles, UI exposure, installer backup/rollback, regression tests and a promotion report in the same coherent package. Otherwise explicitly record NO_EVIDENCE and leave launcher unchanged.

## 7. Orchestrator design that must be preserved

The orchestrator-chat plan is not superseded by this Qwen/benchmark campaign. Preserve:
- one cumulative engineering benchmark across standalone models, pipelines, retrieval, engineering, quality gates, diagnostics and failures;
- immutable original user prompt and explicit obligation ledger, including questions, remarks, caveats, prohibitions and requested deliverables;
- bounded tasks with one role/objective, explicit dependencies and typed/provenance-bearing handoffs;
- at most one plan and one repair pass;
- deterministic validators and calculator gates remain authoritative;
- result status can be Accepted, Disputed, Unverified, Rejected or Incomplete; unknowns remain explicit;
- stage-level and final-output scoring, handoff fidelity, full obligation coverage and resource/switch costs;
- only one model generation active at a time; switch runtime/model only at safe stage boundaries;
- streaming monitor can observe/record/checkpoint and flag likely failure, but cannot mutate an active generation or hot-swap its model/preset;
- review every existing pipeline and assign Keep, Regression Control, Archive from Menu or Remove With Approval; preserve definitions and logs;
- current task-graph validator is declarative, not a dynamic live prompt planner yet.

## 8. Integrated patch requirement

The next implementation patch must include, together:
- Qwen per-scene context planner and seven-request pilot;
- explicit human pilot review and strict reusable-sample logic;
- lane/cell queue manifests and fallback path;
- core baseline plus compound preset full queues;
- legacy42–48 batch manifests and lane-specific failure handling;
- three-scenario pipeline pilot definitions/runners and matched controls;
- per-profile single-model preset audit and evidence-gated promotion path;
- queue recovery/checkpointing and append-only raw evidence;
- model/runtime identity, serialized request and parameter-applied evidence;
- BAT entry points with numbered choices;
- baseline benchmark and at least one optimization attempt;
- regression tests for pilot, context differences, lane isolation, fallback, reuse, recovery, pipeline stage gates and profile rollback;
- explicit pipeline lifecycle disposition review.

Do not split the pilot, fallback and full queue into separate releases. Do not silently change the existing task-graph architecture, current KoboldCpp Runtime Manager, or current launcher preset IDs.

## 9. Known platform limits

- Windows11 / PowerShell5.1; use BAT entry points for the user.
- Serial inference; one runtime/model at a time.
- Qwen3.6 RustingStrata1.8.9 fixed API path passed target smoke/unload/stop and one uncalibrated CLI benchmark.
- Qwen4 PLE track not yet implemented/qualified.
- KoboldCpp remains general-purpose runtime; do not replace it.
- Do not alter OMEN Gaming Hub, drivers, PATH, global power plan, unrelated services or `E:\RAG`.
- Long batches use temporary recovery-safe80% processor maximum-performance ceiling, restore exact prior AC/DC values, four threads, BelowNormal priority. Measure thermal cycling; avoid arbitrary long cooldown.
