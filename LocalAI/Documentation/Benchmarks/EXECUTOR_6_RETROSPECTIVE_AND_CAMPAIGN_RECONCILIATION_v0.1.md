# Executor (6) retrospective and benchmark reconciliation v0.1
Date: 2026-12-25  
Repository: ianbencher-hash/localai  
Branch: uploaderworkaround  
Base head at start of this update: 3582a9f1550a9af3c79e1894905574f04e36ebcb

## Access limitation and retrospective
I reviewed the material available in this executor conversation, retained project context, and the latest repository authority: v0.5 execution campaign spec, v0.3 context capture, Qwen handoff v0.2.8, capability document v0.2, orchestrator reconciliation notes, task-graph foundation, campaign state, raw run archives, queue archives and 80-run assessment. I cannot truthfully claim verbatim access to every original message from chats (5) and (6), or to messages no longer surfaced by the platform. The earliest fully reconstructable requirements are therefore the dated repository specifications and retained visible/carry-over record, not a complete transcript.

The original goal was one integrated cumulative benchmark execution foundation: separate legacy standalone batches, independent Qwen runtime-version pilots and gated long queues, Qwen4's read-only PLE lifecycle, three-scenario matched pipeline assessment, strict per-scene context planning, independent lane/cell fallback, process ownership/unload/recovery, append-only provenance, resource sampling, a persistent completion/review screen, Windows BAT entry points, tests, reports and one authoritative handover. The v0.5 specification explicitly required those pieces together.

The previous executor update narrowed to a thermal-counter defect and visible-menu redesign. It committed that work to benchmark-campaign-v0.6, not uploaderworkaround, and left PR #3 open/unmerged. Its CI installation checks used disposable Windows workspaces and did not establish target installation. The previous final reply therefore overstated project completion relative to the original scope.

Root causes: urgent bug-fixing displaced the governing v0.5 scope; older handovers were followed without reconciling newer benchmark evidence; staged source and CI artifacts were conflated with installed target state; the 18-cell pipeline pilot was treated as an upcoming campaign even though it had already run; and source/package/install/runtime/semantic/qualification states were not kept distinct.

## Current authority
1. AutomatedUploads/NextBenchmarkBatch/EXECUTION_CAMPAIGN_SPEC_2026-12-25_v0.5.md: integrated implementation authority.
2. AutomatedUploads/Documentation/EXECUTOR_CONTEXT_CAPTURE_2026-12-25_0715_v0.3.md: latest compact operational capture.
3. AutomatedUploads/Documentation/QWEN35_EXECUTOR_DELTA_HANDOFF_2026-12-25_v0.2.8.md: current Qwen status.
4. AutomatedUploads/Documentation/QWEN35_CAPABILITY_AND_SPECULATIVE_PRESETS_2026-12-25_v0.2.md: sampler candidates.
5. AutomatedUploads/Documentation/ORCHESTRATOR_RECONCILIATION_NOTES_2026-12-24.md: orchestrator/cross-chat design authority.
6. LocalAI/Documentation/TASK_GRAPH_FOUNDATION_AND_ENGINEERING_BENCHMARK_v0.14.0.txt: declarative graph contract and deterministic validator, not a dynamic planner.
7. BENCHMARK_RESULTS_QUICK_SCORE_80RUN_2026-12-25_v0.1.md and BENCHMARK_RESULTS_RANKED_ASSESSMENT_2026-12-25_v0.1.md: evidence readouts, not semantic qualification.
8. SINGLE_MODEL_LAUNCHER_PRESET_REVIEW_2026-12-25_v0.1.md: current no-promotion decision.

Older context captures and Qwen handoffs v0.2.0-v0.2.7 are historical background, not current authority. The previous benchmark-campaign-v0.6 menu branch and PR #3 are also historical, not installed proof.

## Requirements-to-artifacts ledger
| Requirement / lane | Design | Source / manifest | Package | Target installed | Technical test | Benchmark run | Semantic review / role |
|---|---|---|---|---|---|---|---|
| Initial standalone 18 | Separate first-wave batch | Exact queue not recovered; InitialStandalone18_SourceRecovery_v0.1.json declares18, Jobs=[] | Not runnable | Unknown | N/A | Not run in this reconstruction | Unknown; do not substitute another batch |
| Targeted legacy core42 | v0.5 exact model/scene/temperature/repetition design | LegacyTargetedCore42_v0.5.1.json,42 jobs; 12 semantic cross-validation jobs defer winner selection | Staged source | Unknown | Target profile/tokenizer preflight pending | Not run here | Not qualified; outputs require review |
| Nemotron conditional+6 | One-factor chronology follow-up | NemotronConditionalOneFactor6_v0.5.1.json | Staged, held | Unknown | Pending | Not run | Held until N4 repeats and beats N0 |
| December 80-run campaign | Historical completed queue | 80-entry QualificationIndex and cleared queue archive | Existing records | Historical run evidence exists | 80 complete/warning records | Already run:54 Completed,26 CompletedWithWarnings | All80 UNQUALIFIED; task success NotScored; human review Pending; do not rerun |
| v0.16.0 pipeline pilot | 18 cells, 51 planned serial stage generations | Archived state, six source definitions recovered, exact RunIds | Historical definitions archived | Target version unknown | 12 complete,6 failed | Already run; do not repeat all18 | Causal P0 promising; Phi semantic helper weak; Kestrel no valid match |
| Causal P0 matched repeats | Three reps/control and three reps/candidate | PipelineP0CausalMatchedRepeats6_v0.1.json | Staged | Unknown | Model/runtime/strict-fit preflight pending | Not run | Prepared for Orchestrator approval |
| Phi semantic helper | Considered | PipelineSemanticPhiDisposition_v0.1.json | N/A | N/A | Existing route completed | Existing P0/P1/P2 reviewed | Do not repeat; no material final-quality improvement |
| Kestrel v0.16.1 repair | Same source, prompts, stage order, word contracts, MaxTokens; candidate context6144 | Two Pilot_Kestrel_*_v0161.json; original v0160 exact files and inputs archived | Staged | Unknown | New context-memory gate; no target approval yet | Not run | Held pending measured host/GPU approval |
| Qwen3.6 1.8.8 | Separate seven-request pilot and48 matrix | Qwen36_1.8.8 manifests | Qwen v0.2.9 source only | Not verified | Prior48-token smoke invalid; corrected96-token smoke required3/3 | Pilot not run | Not qualified |
| Qwen3.6 1.8.9 | Separate seven-request pilot and48 matrix | Qwen36_1.8.9 manifests | Qwen v0.2.9 source only | Not verified | 3/3 visible96-token smoke, exact model id, unload/owned-stop; CLI technical run | Pilot not run | Eligible for pilot entry only; no semantic role |
| Qwen3.6 full matrix | 48 per runtime,96 total | Two independent48-job manifests | Staged | No | Exact chat-template parity unresolved | Gated; not run | Orchestrator review required |
| Qwen4 runtime/PLE | Independent RustingStrata1.8.9 + external read-only PLE lifecycle | Qwen4_RuntimeEntry_v0.5.1.json | Requirements staged only | Unknown | No target load/API smoke/unload demonstrated | Pilot7 and matrix48 staged, gated | Not qualified |
| Resource sampling | Stage-boundary sampling | ResourceSampling.ps1 | Source | Not proven | Windows tests pending | New resource telemetry unavailable until target run | No temperature inference |
| Context override | Exact model/profile/machine/context approval then in-memory override | ContextMemoryGate.ps1 plus KoboldCpp/Runtime Manager patches | Source | Not proven | Windows tests pending | No Kestrel run | Safe only after matching target measurement |
| Persistent campaign review | Review Last Campaign and historical review packet | Execution Campaign Center and review JSON/MD | Source | Not proven | Windows tests pending | Historical review packet prepared | Human review states preserved |
| Task graph | Declarative schema and deterministic validator | v0.14.0 doc/source | Existing | Target unknown | Existing static tests | No live dynamic planner | Not implemented as dynamic planner |

## Historical v0.16.0 pipeline state
18 pipeline cells;12 Completed,6 Failed;51 planned model-stage generations; all generation serial. P0/P1/P2 are distinct sampler screening conditions, not independent replications.

### Kestrel: six failures
Control RunIds: 20261225_142201_500, 20261225_142300_420, 20261225_142424_762. The first DeepSeek stage inherited the active model; prompt2204 + output2100 + safety256 = 4560, so context4096 rejected before generation. The job label says Gemma control, but its first stage was the inherited active DeepSeek model, not Gemma.

Phi candidate RunIds: 20261225_142222_919, 20261225_142315_445, 20261225_142439_791.
- P0: Phi timeline output185 words against35-180 contract.
- P1: Gemma adjudication prompt2410 + max1450 + safety256 = 4116 >4096.
- P2: Gemma stage fit at4015; Stheno draft prompt2746 + max1500 + safety256 = 4502 >4096.
No valid matched comparison exists. Original v0.16.0 definitions, source scene and facts were recovered from the old campaign branch and preserved under LocalAI/Archive/BenchmarkCampaign_v0160. v0.16.1 definitions retain the prompts, output contracts and token allowances, add per-stage 6144 context candidates and one same-budget repair attempt for the Phi timeline contract. The context gate remains closed until exact target-memory approval. 6144 is a candidate, not a proven safe window.

### Causal evidence: six completed screening cells
Direct Gemma control RunIds: 20261225_142709_160 (P0), 20261225_143117_385 (P1), 20261225_143441_174 (P2). DeepSeek trace to Gemma candidate RunIds: 20261225_142834_739, 20261225_143212_530, 20261225_143536_469.

All three candidate records declare ReasoningSource = API message reasoning_content field, ReasoningHandoffOnly=true. I inspected the downstream Gemma requests: the user message contains the reasoning trace and excludes the normal DeepSeek assistant answer. In P0 the trace is 2780 characters, the Gemma user message 4242 characters, the trace substring is present and the ordinary answer substring is absent. The old StageRecord nevertheless stored ordinary assistant content (5406 chars) as EffectiveHandoffOutput. Active code is corrected to store the API reasoning trace and SHA; old records are not rewritten. P0 is the only route with a credible pilot signal to prepare three fresh matched repetitions per route (six cells) for Orchestrator approval. P1/P2 remain distinct conditions, not repetitions.

### Seeded semantic claims: six completed screening cells
Direct Gemma controls: 20261225_143754_059 (P0), 20261225_144045_980 (P1), 20261225_144336_818 (P2). Phi evidence map candidates: 20261225_143848_600, 20261225_144142_139, 20261225_144429_404. The Phi helper did not materially improve Gemma's final adjudication; P2 introduced unsupported actor attribution. The intermediate stage added cost without measured final-quality gain. Do not repeat the Phi helper route.

## Qwen identities and gates
Qwen3.6 model Qwen3.6-35B-A3B-UD-Q2_K_XL; SHA-256 96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7.
- RustingStrata1.8.8 runtime SHA 7f9540076886255edeb8fc82a15295bb688ce1fd23b2cc4015673e353f1d4e5a. Earlier48-token API smokes ended finish_reason=length with empty content and are invalid. Rerun corrected v0.2.9 96-token smoke3/3 with exact model id and unload/owned-stop.
- RustingStrata1.8.9 runtime SHA a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6; RunId 20261225_064253_897_debbbe0a, 3/3 visible QWEN36_RUNTIME_OK, finish_reason=stop, exact model id, unload/stop passed. CLI technical RunId 20261225_064539_363_be43aee3. Semantic quality not established.
- Each runtime has its own seven-request pilot and48-generation long lane:14 pilots,96 long jobs, never pooled. Baseline and compound values are from Qwen capability v0.2. Pilot reuse requires every model/runtime/API identity, scene/prompt/template/context/output/thinking/settings/request and runner field to match.
- RustingStrata docs show raw POST /tokenize, POST /v1/messages/count_tokens for Anthropic Messages and POST /v1/chat/completions. No exact chat-template apply/count endpoint was verified. Raw-tokenize is not the exact serialized OpenAI chat prompt count. Qwen cells remain held until chat-template parity is proven against usage.prompt_tokens or an equivalent exact path exists.

Qwen4 model Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS; first shard SHA f16bc2bd2fec98d1b9157920e7d02cd7aa7aa5f6d7fa950d97e5a02ca3ec1a8c. External PLE E:\RAG\Qwen4-35B-A3B-ngram-Q8_0.gguf_file,21,760,487,616 bytes,SHA 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e, strictly read-only. RustingStrata1.8.9 binary SHA is the Qwen3.6 1.8.9 binary SHA above. No target Qwen4 load, API smoke, unload or stop is evidenced. Pilot7 and matrix48 both remain gated.

## Resource and context work in this update
- ResourceSampling.ps1 samples process PID/name/path/start, working-set/private bytes, total/available physical RAM, commit/limit, CPU, GPU dedicated/shared counters/utilization when available. Missing values remain null. Temperature is NotMapped until a sensor is positively mapped.
- ContextMemoryGate.ps1 requires exact model SHA, launch-profile SHA, machine, context, at least2GiB minimum available RAM, at least1GiB minimum GPU dedicated free memory and commit no greater than85% in a target-measured approval record.
- KoboldCpp accepts temporary context only via exact Runtime Manager coordinator calls. It changes an in-memory launch-profile object, records actual context, and does not write permanent model profiles. Runtime Manager requires exact approval before stopping or switching.
- PipelineRunner captures boundary resource samples, and supports one same-MaxTokens contract repair. It preserves original prompt and full attempt evidence, then stops if the contract still fails.
- DeepSeek trace-only handoff records reasoning_content plus SHA rather than the ordinary answer.

## Target state and remaining work
Source code and CI are not target installation. The prior PR #3/v0.7 artifacts are not evidence that this uploaderworkaround work is installed on the OMEN. The target's v0.17 standalone runner/module pair was not overwritten. Target installation remains pending an exact file-hash preflight and actual install result.

1. Use Campaign Center for readiness and review only; do not start long queues.
2. Compare target file hashes against installer preflight. Unknown changes mean stop and reconcile, not force overwrite.
3. Verify the target v0.17 standalone runner/module remain byte-identical after any install.
4. Run the corrected 1.8.8 96-token smoke3/3; keep 1.8.9 technical results as pilot-entry only.
5. Resolve exact OpenAI chat-template token parity before any Qwen semantic generation. If unavailable, hold.
6. Calibrate Kestrel candidate context and produce exact host/GPU approval records before 6144 runs.
7. Orchestrator reviews the unresolved first-wave18 source recovery, legacy42 lane, Qwen7+7 pilots and causal P0 repeat proposal before execution.
8. Qwen48 x2 full matrix remains gated until the two pilots are semantically reviewed.
