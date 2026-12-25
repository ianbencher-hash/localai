# LocalAI Executor Context Capture v0.3

Date: 2026-12-25  
Repository: `ianbencher-hash/localai`  
Branch: `uploaderworkaround`  
Supersedes as current operational snapshot: `EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0700_v0.2.md`

## Current authority

Read in this order:

1. `AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md` — complete programme/implementation authority.
2. `AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md` — current target Qwen status and immediate implementation.
3. `AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md` — cross-chat design history and orchestrator authority.
4. `AutomatedUploads/Documentation/TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt` — task-graph contract.
5. `AutomatedUploads/Documentation/QWEN35_INFERENCE_RUNTIME_BENCHMARKS_v0.1.0.txt` — append-only Qwen target runtime evidence.
6. `AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md` — capability and sampler evidence.
7. `AutomatedUploads/Documentation/PIPELINE_BENCHMARK_REVIEW_v0.15.0.txt` and `BENCHMARK_PIPELINE_DISPOSITION_v0.14.0.txt` — pipeline baseline/candidate decisions.
8. `AutomatedUploads/Documentation/LOCALAI_STANDALONE_BENCHMARK_WORKBENCH_v0.16.4.txt` — current standalone queue behaviour.
9. `AutomatedUploads/Documentation/STANDALONE_WORKBENCH_IMPLEMENTATION_GAP_REVIEW_v0.1.md` — inspected source-level gaps and integrated implementation constraints.
10. `AutomatedUploads/Documentation/SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md` — 80-run QualificationIndex readout and current no-promotion decision.

The v0.2 context capture and Qwen handoff v0.2.6/v0.2.7 are historical background. Never allow them to override the current Qwen API smoke pass or the v0.5 fallback-lane/legacy/pipeline plan.

## Qwen3.6 target technical state

Model: `Qwen3.6-35B-A3B-UD-Q2_K_XL`  
Model SHA-256: `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`

Runtime: RustingStrata1.8.9 Windows x64 / Vulkan  
Runtime SHA-256: `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`  
API: `http://127.0.0.1:8081`

Passed target API smoke:
- RunId `20261225_064253_897_debbbe0a`
- 3/3 exact visible assistant text `QWEN36_RUNTIME_OK`, all `finish_reason=stop`
- expected API model identity matched.

Passed unload/stop:
- POST /api/unload: success=true, unloaded=true, waiting=0.
- exact PID1224 ownership revalidated and process stopped.
- StopPhase=Completed, UnloadStatus=Confirmed.

Passed separate technical CLI run:
- RunId `20261225_064539_363_be43aee3`, exit0, 116.83s.
- Context4096, prompt512/2048, generation128, 2 reps, threads4, Vulkan.
- Prefill44.4/71.0 tok/s; decode38.6/45.6 tok/s.
- Uncalibrated. CPU temp and dedicated GPU memory telemetry not measured.
This enables semantic pilot entry only. It establishes no semantic quality or model role.

Browser page did not auto-open. User manually opened it after unload and again after benchmark auto-unload. Future UI needs explicit owner-aware Open Chat Window, not browser auto-launch during unattended runs.

## Benchmark programme v0.5

One coherent integrated release must include:
- Qwen seven-request viability pilot, exact per-scene context planner, human approval and strict pilot reuse;
- full Qwen 48-job matrix;
- lane/cell queue structure and fallback path (core baseline lane, independent compound preset lanes, per-scene/context cells, conditional lanes);
- legacy model targeted 42 core + up to6 conditional requests;
- three-scenario matched support-model pipeline pilot;
- single-model launcher per-profile preset review and evidence-gated versioned promotion;
- BAT UI, logs, checkpoints, recovery, tests and one optimization attempt.

**Fallback behaviour:** a failed preset pilot holds only that preset; a failed scene/context cell holds only that cell; shared model/runtime/API identity failure blocks all dependent lanes. The unattended queue continues with remaining approved lanes. A weak semantic sample is HeldForReview, not automatically rejected; deterministic failures can hold immediately. Repairs create new versioned batches, not overwritten runs. No hotfix should be needed to run unaffected work.

### Qwen

Pilot four unchanged scenes (BM-CHRON, BM-SYNTH, BM-WRITE, BM-SEMANTIC), one thinking baseline each, plus one sample for compound presets A/B/C on SYNTH/WRITE/SEMANTIC respectively. Full 48 remains four scenes × baseline+three presets × three repetitions. Strict exact matching allows pilot samples to serve as Rep1; if all seven match, 41 additional requests.

Context is independently selected for each scene; hold same scene context/output cap constant across sampler presets. Never reduce MaxTokens silently. If a scene does not fit any feasible context, hold that scene only. Qwen4 is independently gated by exact Swift GGUF + read-only PLE lifecycle before its own pilot.

### Legacy model batch

42 core, up to48 conditional:
- Gemma26B: 18 requests for evidence synthesis (temperature ladder on BM-SYNTH and validation on BM-SEMANTIC).
- Phi4: 15 requests for bounded claim audit (temperatures0.0/0.2/0.4 on BM-AUDIT, validate on BM-SEMANTIC).
- Nemotron4B: 6 chronology requests (official1.0/1.0 reasoning baseline vs N4 observed compound); optional +6 one-factor only if N4 repeats and wins.
- DeepSeek8B: 3 trace-only BM-TRACE-001 repetitions, score API `reasoning_content` only.

Do not repeat old 60-job all-active pack wholesale. Stheno, Ornith, Qwen3-VL and Gemma12B excluded from this immediate batch for evidence/role reasons in campaign v0.5.

**Scene status:** BM-TRACE-001 exists at `AutomatedUploads/NextBenchmarkBatch/LocalAI/Config/Benchmarks/Standalone/Scenes/BM-TRACE-001.json`, SHA-256 `3a8c446d36d94f86f2a334a6e5ab1adc88230d55`. It is staged only and is not in the active LocalAI standalone registry. The integrated patch must explicitly include/register it with hash/provenance validation and the DeepSeek trace-only profile/queue; no active registry assumption.

### Three pipeline scenario pilots

A. Kestrel closed-world RPG:
- five-stage validated Gemma control vs six-stage Phi/Phi → Gemma v0.15 candidate.
- preserve original input/calculation/source/settings; stage score each handoff and final quality.
- Stheno downstream stages remain unqualified; incomplete end-to-end if they fail.
- optional Nemotron chronology + Phi NPC mixed candidate only if both specific standalone roles pass. Do not assume all-Nemotron v0.15.1 is suitable.

B. Causal case:
- Gemma direct BM-CAUSAL vs DeepSeek reasoning_content trace → Gemma.
- trace only; ordinary assistant final excluded; trace must be complete/useful/non-looping.

C. Seeded semantic claims:
- Gemma direct BM-SEMANTIC vs Phi bounded audit → Gemma.
- candidate only if Phi audit independently useful and evidence-bounded.

One matched control/candidate pilot per scenario first. Expand only promising routes to three independent matched outputs. First screening costs 16–17 model completions total, depending on exact DeepSeek trace reuse.

## Single-model launcher profile audit

After the standalone batch, review all current generation profiles by exact role/task. Possible dispositions: KEEP_AS_IS, ADD_VERSIONED_ROLE_PRESET, PROMOTE_VERSIONED_DEFAULT, NO_EVIDENCE. Existing preset IDs/numeric values must never be edited in place because active pipelines reference them. Add a new versioned ID and update launcher default only with three independent runs, manual semantic review and repeatable improvement without critical violations. No speed-only promotions.

Expected current controls:
- Gemma26B official1.0/0.95/64 retained until role-specific findings.
- Phi4 current0.0 retained; test .2/.4; thinking/template state unverified.
- Nemotron reasoning1.0/1.0 retained, N4 chronology-only candidate; tool calls separate.
- DeepSeek trace test does not justify sampler changes.
- Stheno/Ornith no promotion.
- Qwen no KoboldCpp profile promotion; RustingStrata presets require semantic evidence.

## Orchestrator-chat plan that remains in force

The task-graph foundation is one cumulative benchmark, not a separate replacement programme. Preserve:
- exact original prompt and complete obligation ledger (questions, remarks, constraints, prohibitions and deliverables);
- bounded tasks with one role/objective, explicit dependencies, typed source/provenance handoffs and model/tool assignments;
- at most one plan and one repair pass;
- deterministic calculation/validation gates remain authoritative;
- Accepted/Disputed/Unverified/Rejected/Incomplete outputs; unknowns remain explicit;
- stage-level and end-to-end scoring, obligation coverage, source fidelity, handoff loss, resource and model-switch costs;
- only one model generation at a time; runtime changes at stage boundaries only;
- stream monitor can observe/checkpoint/flag but cannot alter active generation or hot-swap;
- every existing pipeline gets Keep/Regression Control/Archive from Menu/Remove With Approval disposition; retain history;
- current task graph is a validator/declarative contract, not yet a dynamic live planner.

## Implementation constraints

- Windows-first BAT launchers, numbered choices, no hand-editing PowerShell.
- Existing KoboldCpp and Runtime Manager unchanged.
- Serial inference, exact owner-aware PID/process identity and unload.
- Preserve append-only records, hashes, applied flags, raw requests/responses, checkpoints, failures and telemetry source/unknowns.
- Long batches: recovery-safe temporary 80% Windows processor maximum-performance ceiling, exact AC/DC restoration, four CPU threads, BelowNormal priority.
- Consider thermal cycling as well as peak; no arbitrary long cooldown replacing workload-aware pacing.
- Do not modify OMEN Gaming Hub, drivers, PATH, global power plan, unrelated services or E:\RAG.

