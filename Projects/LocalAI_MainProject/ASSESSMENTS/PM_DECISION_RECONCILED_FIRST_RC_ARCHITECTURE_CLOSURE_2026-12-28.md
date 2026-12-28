# PM Decision 2026-12-28-16 — Reconciled first-RC architecture closure revision

**Document ID:** PM-DECISION-2026-12-28-16  
**Version:** 0.2.0  
**Status:** PM-reconciled architecture revision submitted for targeted independent QC; **not final architecture acceptance**.  
**Owner:** Project Manager  
**Date:** 2026-12-28

## 1. Decision and authority

PM has completed the bounded reconciliation required by PM Decision 15. This revision reconciles:

- Design OM-ORD-018 first-RC product/operational assessment [Issue #5 comment 8140068817].
- Engineering OM-ORD-019 first-RC technical feasibility report [8141162481].
- Historical frontend/backend provenance handoff [8141808330].
- QC-ENG-ARCH-006 / OM-ORD-020, overall PARTIAL [8142261058], report blob `0d2a8657a2df6c8680b98053e6a921afbdeb2c87`.
- Engineering OM-ORD-021 closure addendum, PARTIAL FEASIBILITY / architecture contract proposed, not implemented or target-verified [8142849668].
- Design OM-ORD-022-R1 closure addendum, COMPLETE as a Design/product-acceptance assessment only [8143341398], following exact-pin receipt PASS [8143269948].
- The user's process-guardian/service and offline-dependency clarification [8142529308], treated as user-originated design input, not repository-source or target evidence.

**Controlling direction:** PM Decision 11 / F-via-D [8138003573], PM Decision 13 [8139580352], PM Decision 14 [8141971808] and PM Decision 15 [8142358485]. PM15 accepted QC-ENG-ARCH-006 as a valid PARTIAL review and directed the two bounded addenda.

**Revision relationship:** PM14 remains preserved as the predecessor interim architecture baseline. This PM16 document is the new reconciled first-RC architecture revision for targeted QC. It does not retroactively change PM14 or PM15, and it does not declare the architecture accepted. Final architecture acceptance remains withheld pending targeted QC and any further PM disposition.

**Accepted product boundary:** Product Goal-Line `LOCALAI-PRODUCT-GOALLINE-001`, v0.1.0, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`, remains unchanged. No full dedicated RPG Mode, broad memory platform or broader product-scope expansion is introduced.

## 2. Exact evidence pins and provenance

### 2.1 PM / QC / departmental records

- PM11: Issue #5 comment [8138003573], decision blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`.
- PM13: [8139580352], decision blob `4269be6ac2d1827ccc88c1a8755e1479d03f4efe`.
- PM14: [8141971808], commit `3608c6fe635f5b8b4288ce11249d7e66aafb9185`, document blob `042a3b6b4c5a7132dd8809f2b0f991c081b53528`.
- PM15: [8142358485], commit `32f0bc2fa9da1a1cacbd918d9e48014afcf5cc11`, document blob `4b612e022af934fd574574512d17d8f0059f7d26`.
- QC-ENG-ARCH-006 receipt [8142103055], report [8142261058], blob `0d2a8657a2df6c8680b98053e6a921afbdeb2c87`, reviewed QC branch head `04afe28a58c12a61fa5e73e873e9291f4b2ebe7b`.
- Engineering OM-ORD-021 receipt [8142647609], report [8142849668].
- Design OM-ORD-022-R1 receipt [8143269948], report [8143341398].
- User-originated clarification: [8142529308]. It does not prove the presence or absence of a Windows service, guardian, current endpoint or installed mechanism.

### 2.2 Live source/PR identities re-fetched for this reconciliation

- Canonical `main`: `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.
- PR #16: open, non-draft, unmerged; head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; base `qwen36-semantic-pilot-readiness-v0.1@64e15eebab04608872ad076198a9189541f9000f`; 30 changed paths.
- PR #18: open, draft, unmerged; head `e77ed09c41971d3208715ead26d22c0dda7e1eba`; recorded base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; five Markdown paths.
- PR #19: open, draft, unmerged; head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`; base `main@3315fc1c6925b48257605dc89e6c93b48e67915c`; one changed path, OM ledger blob `9d3c0af772d26b503f69f406c52288edd1a6e679`.

### 2.3 Architecture-source blobs

**PR #18 @ `e77ed09c41971d3208715ead26d22c0dda7e1eba`:**
- ADR: `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`.
- Capability Crosswalk: `fa3f45d381713adf980d66b54cd410c170032265`.
- P6-A/P6-B specifications: `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`.
- Qualification Route Inventory: `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`.
- Engineering Rolling Slate: `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.

**PR #16 @ `83e9dcbe8155a8b91d1af60bc308428c88c38c61`:**
- PipelineEngine: `6259a777ffdb7e073d5593e6fd391ee27d1e9112`.
- ExecutionCampaignEngine: `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`.
- Qwen35Inference runner: `b595a0b8904e8519843f42d7a20f677d960520e0`.
- Qwen4 lifecycle: `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`.
- Supplemental Qwen3.6 lifecycle blob: `4f597c656ad7f2f5200605161d8c20335f1069f2` (blob identity only; not an extra PR #16 changed-path claim).
- PipelineRunner: `fbba9dbefec2f4ddc9751efb11bd009d60e170cf`.
- Campaign manifest: `6163450337bd35baa21ba3651c620cd84db545b6`.
- TaskScaleDrift runner: `a3645d3733389840e37c44daa7329c976104b9fc`.
- TaskScaleDriftUtilities: `f1a7196f988ac86097911abf835cda69de01e249`.

**Canonical-main source blobs @ `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`:**
- ChatEnvironment: `eecf6ae01153a0b367dc4e9ab8702336c6a604b3`.
- PipelineRunner: `f0300688838e9235346252f3e77ffc610676f485`.
- PipelineEngine: `08b8c922af5af79ea42392de2ce3bff56c2eefa6`.
- KoboldCpp module: `9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43`.

All listed live states, path sets, PM/QC decision blobs, Design/Engineering report locators and source blobs were re-fetched for this reconciliation and matched. PR #16/#18 remain immutable source inputs only, not edit targets or proof of installed/target state.

## 3. First-RC product and generation topology

The first RC remains a narrow, single-user Windows workstation release:

1. First-class **AI Assistant** for direct chat.
2. Fixed workflows and one bounded, stateful RPG Continuity Pilot inside AI Assistant. This pilot is isolated from and must not read or mutate the user's live campaign.
3. A compact conversational-quality pack using the same supported AI Assistant generation route, adapter, server, model, template and renderer as ordinary chat/RPG.
4. A separate exclusive technical/CLI benchmark route through HGC/P6-B and the Runtime/Process Broker.
5. An offline dependency bundle/manifest, no-network preflight and 72-hour offline release demonstration.
6. Honest request, process, resource, recovery and qualification states.

Preserve PM11's Option F via Option D direction:
- Persistent interactive inference server and selected model for chat, fixed workflows, bounded RPG and conversational-quality tests.
- One Generation Gateway / HGC admission and outcome authority.
- Separately admitted and supervised CLI workers for technical/qualification benchmarks.
- Preferred same-user-session Runtime/Process Broker for native process creation and lifecycle.
- No hidden queue, unadmitted direct runtime-port generation, or alternate generation authority.

KoboldCpp remains the baseline/fallback candidate. Qwen3.6/RustingStrata v1.8.9 remains the narrow first Qwen integration candidate supported by source feasibility only. Qwen4 remains deferred. No candidate has been promoted or semantically qualified by these reviews.

## 4. Ingress classification and no-bypass contract

### 4.1 Supported and legacy ingress

| Surface | First-RC disposition | Contract |
|---|---|---|
| AI Assistant direct chat | Supported conversational ingress | All generation requests cross the Generation Gateway and HGC admission/outcome boundary. |
| Fixed workflows and bounded RPG | Supported only through the same Gateway/HGC route | Orchestration and state handling may not create another generation transport. Every model-generating stage receives its own admitted request identity. |
| Conversational-quality pack | Supported on the same warm AI Assistant route | Same Gateway/adapter/server/model/template/context; serial, exclusive BenchmarkSession; no direct benchmark-only HTTP endpoint. |
| Technical/CLI benchmark | Supported as a separate exclusive HGC/P6-B workload class | HGC/P6-B authorizes the immutable workload; Broker creates and supervises the contained process; HTTP subcalls, if any, still use Gateway/HGC. |
| PipelineRunner/PipelineEngine | Retained internally, not an independently supported protected generation ingress | Refactor as Gateway client/orchestrator only; current direct HTTP POST path is not the protected contract. |
| Single Model Launcher | Retained KoboldCpp-only legacy candidate | Protected-mode generation is supported only if integrated as the same Gateway/HGC client. Otherwise unavailable/unsupported for generation in protected mode. Do not delete or alter it under this decision. |
| Open WebUI | Historical external/legacy application; data preserved | Historical frontend/KoboldCpp backend use and initial RAG-indexing role remain provenance. Current provider, endpoint and request-level HGC mediation are unknown. It is not a required AI Assistant dependency or a certified first-RC generation route. If later enabled as a legacy client, it must use Gateway/HGC. |
| Other direct HTTP clients/scripts | Unsupported for protected LocalAI generation unless later explicitly enrolled | No direct connection to protected runtime ports; unsupported status is distinct from temporary service unavailability. |

A supported request must pass the common Gateway/HGC path. Busy is fail-fast before dispatch, preserves unsent input, creates no hidden queue and requires explicit user retry. OutcomeUnknown retains the same DispatchId for reconciliation and prohibits blind resubmission. BlockedUnresolved prohibits new generation until exact process/resource/policy evidence is reconciled.

### 4.2 WFP ALE runtime-port control — recommended design, not implemented

PM adopts Engineering's Windows Filtering Platform Application Layer Enforcement (WFP ALE) proposal as the preferred **runtime TCP endpoint** control to be specified for a future protected-mode implementation:

- Persistent, product-owned WFP provider/sublayer/filter set.
- Default block for outbound TCP connections to the frozen KoboldCpp/RustingStrata runtime port set.
- Narrow permit only for a dedicated, fixed Generation Gateway executable identity, enrolled OwnerSid and exact loopback addresses/ports from the selected runtime manifest.
- Restrict listener authorization to the selected runtime executable at exact loopback ports; block wildcard/non-loopback binds and unexpected listener images.
- Apply IPv4 and IPv6 connect/listen coverage. Protected policy must be installed, active and read back before protected runtime processes start. Existing connections/listeners must be drained and reconciled during a separately authorized cutover.
- Gateway image must reside in an ACL-protected installation path and have exact release identity verification. Do not allow generic `powershell.exe`, `python.exe` or `dotnet.exe` as the port exception. Gateway must not act as a generic arbitrary-URL proxy and must still require HGC admission for every request.
- Missing/ambiguous policy, executable identity, listener or port state means protected generation is unavailable/fail-closed, not a permissive fallback.

WFP ALE is a network endpoint control. It does not inspect HTTP paths and cannot block a same-user from manually launching a standalone CLI executable that does not use the protected TCP ports. It also does not defeat local administrators, a compromised Gateway or an actor able to replace protected binaries/policy.

**Unresolved no-bypass boundary:** Engineering did not establish a control preventing same-user standalone runtime CLI launch outside LocalAI. PM does not convert the WFP proposal into a complete host-wide no-bypass guarantee. The first-RC product may claim that supported LocalAI ingress paths are Gateway/HGC-mediated only when the actual route boundary is independently proven. Any stronger claim that all same-user generation is technically contained requires a separate explicit threat-boundary decision and/or a further OS execution-control design with feasibility and independent evidence. This remains a targeted QC finding and a blocker to any overbroad Protected/no-bypass claim.

## 5. HGC/P6-B and Runtime/Process Broker ownership

### 5.1 Single authority split

| State/capability | Sole owner | Rule |
|---|---|---|
| RequestId, AdmissionAttemptId, DispatchId, payload hash, admission, outcome, retry permission, one-generation lane | HGC / Generation Gateway | HGC alone admits, records Busy/Blocked/OutcomeUnknown/terminal outcomes, and decides retry/lane release. |
| InteractiveRequest/BenchmarkSession lease, processor-policy journal and apply/restore | P6-A/HGC | Lock-before-baseline, journal-before-write and same-OwnerSid compare-before-restore; unknown state stays BlockedUnresolved. |
| Immutable benchmark/qualification workload validation and attempt correlation | HGC/P6-B | P6-B remains authorizer/correlator; it does not own native OS process handles. |
| Native ProcessFactory, process/thread/Job control handles, creation/resume/termination, descendant supervision and stream capture | Same-session Runtime/Process Broker | Broker is the sole normal process creator and lifecycle supervisor. It never admits generation, creates/releases leases, decides retry or declares HGC outcome. |
| HTTP generation/model-lifecycle transport | Runtime adapter behind Gateway | Only Gateway reaches protected runtime TCP endpoints; adapters report facts and do not admit. |
| GPU/Vulkan reservation, resource-return gate and final lane release | HGC, using Broker and adapter evidence | No release/new dispatch while process, descendant, output, policy or resource state is unknown. |

### 5.2 Required PR18 P6-B ownership amendment

PR18 P6 §4.5.2 currently locates native ProcessFactory inside HGC/P6-B, conflicting with PM14/15's Broker-exclusive lifecycle ownership. Reconcile by:

- Keeping public data-only `DispatchBenchmarkProcess(attemptContext, processWorkloadSpec)` and HGC/P6-B admission, policy and plan/origin checks.
- Moving native ProcessFactory construction and registration into the Broker.
- HGC/P6-B uses one fixed private `BrokerProcessClient` implementation over authenticated IPC. No caller-supplied factory, delegate, callback, ProcessStartInfo, executable-start action or Broker endpoint override.
- Broker creates the child suspended with `CreateProcessW(CREATE_SUSPENDED)`, assigns and verifies the exact dedicated non-breakaway Job Object, verifies membership/limits, persists/read-backs `ProcessStartedInJob`, and only then reaches ResumeThread.
- HGC allocates ProcessExecutionId within the admitted P6-B attempt. HGC creates DispatchId exactly once at durable `ResumeThreadCallEntered`, bound to RequestId, AdmissionAttemptId, payload hash and ProcessExecutionId. Broker must receive durable acknowledgment before calling ResumeThread.
- A suspended child that never crosses ResumeThread has no DispatchId. A crash/ambiguous outcome at the boundary remains OutcomeUnknown under the same identity; no new attempt is permitted absent read-back-verified `NoHandoffProven` and explicit HGC retry.

### 5.3 Authenticated typed IPC and evidence envelope

Use a per-session local named pipe with restrictive explicit DACL for enrolled OwnerSid, SYSTEM and only a separately authorized provisioning principal; set `PIPE_REJECT_REMOTE_CLIENTS`; no default/null security descriptor. Both peers authenticate the other endpoint, validating exact process identity including PID plus creation FILETIME, OwnerSid, SessionId, canonical executable path, release hash/signature and instance identity. Same-SID ACL access alone is not process authentication.

Every typed, versioned message binds ProtocolVersion, MessageId/CorrelationMessageId, HGC/Broker instance IDs, OwnerSid/SessionId, caller/peer identity, LeaseId/LeaseKind, CampaignId or QualificationRunId, Unit/CaseId, AttemptId, RequestId, AdmissionAttemptId, payload hash, ProcessExecutionId, WorkloadId, immutable plan/manifest hash, executable path/hash/version, exact arguments/hash, working-directory/environment identity, frozen policy and one-time authorization nonce.

Required message classes include PrepareContainedWorkload, PreparedContainedWorkload, RegisterResumeBoundary, ResumeBoundaryRecorded, ExecutionStatusQuery, ExecutionStatusSnapshot, CancelExactExecution, CancellationEvidence, and append-only process-start, descendant, stream, exit, Job-empty and terminal-evidence notifications.

Persist launch intent before OS process creation. Same MessageId plus same canonical payload hash returns the prior state; changed payload is an identity conflict. Nonces are one-time and session/instance/workload bound. Lost IPC responses are reconciled against the same ProcessExecutionId/MessageId, never by creating/resuming a second worker. Broker emits facts/evidence references; HGC durably records receipt hashes and owns request/attempt/dispatch outcomes.

## 6. Process observation, guardian proposal and recovery boundary

### 6.1 Distinguish status evidence

These are distinct facts and must never be conflated:

- **Application health:** what the application itself reported at a given time.
- **Windows Service Control Manager state:** what SCM reports for a Windows service, if one is actually used.
- **Task Manager visibility/state:** process visibility and a displayed state, not proof of exact process-object termination.
- **Authoritative exact-process termination:** retained handle to the exact process object becomes signalled, exit status is captured, and required descendant, output and ownership evidence is reconciled.

A healthy server response, service status, parent exit, PID disappearance, port closure, Job Object notification or timeout alone is not proof that the exact worker and all descendants have terminated or that outputs/resources are safe.

### 6.2 Engineering's bounded same-session proposal

Accept as the current R1 **starting contract**:
- Broker remains sole normal creator/controller and custodian of native process/thread/Job control handles.
- While Broker is alive, it may duplicate a strictly read-only observer handle for each exact process to HGC: `SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION`. PID plus creation FILETIME and frozen identity fields remain mandatory.
- HGC uses that exact process-object observer to wait and obtain exit status; Job Object completion-port/membership events are supplementary only.
- No HGC process/thread suspend/resume/terminate rights are implied. Any exceptional Job recovery/termination capability requires a separate explicit PM decision after exact Broker process-object exit and durable RecoveryIntent.

### 6.3 User-proposed independent guardian / Windows service — not closed

The user's proposed dedicated process/service that starts alongside the server and independently observes process state is now formally recorded as an unresolved architecture option.

Engineering OM-ORD-021 did **not** complete the requested explicit comparison of (a) a separate per-user-session Recovery Guardian and (b) an out-of-session Windows service that could survive session-level Broker/HGC failure or logoff. Its report retains HGC observer handles while HGC is alive and explicitly states that Broker+HGC loss/logoff removes the same-session observer capability. Design correctly preserves the UI evidence distinction but does not select either mechanism.

PM therefore makes no unsupported claim that a Guardian/SCM service already exists, has been detected, is installed or has been implemented. No target inspection was performed or authorized.

**Current fail-closed rule:** if Broker/HGC/guardian-equivalent observer ownership or required process/descendant/output evidence is lost, the host remains BlockedUnresolved. No blind retry, process recreation, forced termination, policy restoration, GPU/Vulkan reuse or new generation follows from a service health reply, a Task Manager entry, a PID, a port or a timeout. If the session logs off or all same-session observers disappear, the next session cannot reconstruct missing process exit/output evidence from PID alone. KILL_ON_JOB_CLOSE may provide containment but is not terminal/output proof. The interrupted workload is never reclassified Completed.

A separate Recovery Guardian process and an SCM Windows service remain possible ways to improve independent observation. They require a specific lifecycle and trust-boundary design: who starts/restarts them, which process/Job handles they retain, exact observer versus control rights, durable output/evidence, their own crash/logoff/reboot behavior, authentication/ACLs, and their relation to HGC's sole admission/outcome authority. A service surviving user logoff may improve the lifetime of observation, but adds service installation, privileged/session-token, cross-session IPC and recovery-ownership requirements. Neither option is selected or claimed feasible by this revision. Targeted QC must confirm that this is represented as an open decision rather than falsely closed recovery.

## 7. Process, descendant, output, policy and resource hand-back

For each server and worker preserve exact PID plus process creation FILETIME, retained process handle, canonical executable path/hash/build, OwnerSid, SessionId, parent identity, argument hash, working directory/environment identity, ProcessExecutionId/WorkloadId/RequestId/AdmissionAttemptId/DispatchId, Job identity/membership, descendant identities, process exit observation/status, stream spool references/digests, final flush/readback and truncation/unavailable reasons.

A retained process handle and signalled wait plus exit-status corroboration establish termination of that exact process object. Descendants require their own identities/evidence. Job Object events support but do not replace exact process evidence. KILL_ON_JOB_CLOSE is containment, not evidence of successful workload completion.

| Workload | Runtime/model rule | Release condition |
|---|---|---|
| Ordinary chat, fixed workflow, bounded RPG | Keep selected server/model warm | Reconcile exact request outcome before releasing interactive lease; remain loaded-idle. No power-policy writes. |
| Conversational-quality pack | Same warm AI Assistant/Gateway/adapter/server/model/template route; serial cases under exclusive BenchmarkSession | Preserve case evidence, restore same-OwnerSid policy, verify loaded-idle and InteractiveReady. |
| Technical/CLI benchmark | Drain interactive route; use exclusive HGC/P6-B/Broker contained worker; determine from frozen workload whether persistent server/model stays alive or requires unload/stop | Confirm exact worker and descendants, output flush/readback, GPU/Vulkan resource release, same-OwnerSid AC/DC restoration, intended persistent server/model identity and readiness before InteractiveReady. |

HGC owns exclusive GPU/Vulkan resource reservation and release. Broker provides process/descendant/output facts; runtime adapter provides only the unload/readiness facts it can actually observe. Unload is not stop; stop is not cancellation; API readiness is not process-exit proof. Unknown Vulkan/device/resource state means BlockedUnresolved and no new worker.

Benchmark-only processor policy stays separate: same OwnerSid, journal-before-write, independent AC/DC comparison and compare-before-restore. Restore only when original transaction values still match; external changes are not overwritten. Unknown child, journal, resource or policy state blocks return-to-ready.

## 8. Cancellation identity and outcome contract

Carry the immutable tuple:
`RequestId + AdmissionAttemptId + DispatchId + AdapterId + AdapterInstanceId + AdapterVersion/BuildHash`.
Where a process workload applies, bind ProcessExecutionId and exact runtime process identity (PID plus creation FILETIME).

- **CancelRequested:** HGC accepted cancellation for that exact request/dispatch; if no dispatch occurred, record independently proven no handoff and do not invent DispatchId.
- **CancelPending:** exact adapter cancellation/disconnect/abort was issued, terminal/resource proof is outstanding.
- **CancelConfirmed:** only after authoritative proof that the same DispatchId is terminal, cannot continue/queue and its slot/process resources are released.
- **OutcomeUnknown:** terminal evidence is ambiguous; retain the same DispatchId, block unsafe reuse/retry.
- Normal Completed/Failed may win a race with a later cancellation request; do not relabel naturally completed work as cancelled.

Carry forward OM-ORD-017 PARTIAL FEASIBILITY [8139501418]. RustingStrata v1.8.9 disconnect is not a prefill interrupt and its health/slot reporting is not DispatchId-correlated terminal proof. KoboldCpp v1.127.1 source has a keyed abort path under strict serialization/non-batched conditions, but acknowledgement alone is not exact durable terminal proof and installed target version is unknown. No universal CancelConfirmed or general Stop promise is authorized. Request cancellation, model unload, server shutdown and forced process termination remain distinct.

## 9. Semantic quality gate and critical failures

The six PM14 case families and five semantic dimensions remain unchanged:

| Dimension | Weight |
|---|---:|
| Instruction following | 25% |
| Multi-turn coherence | 20% |
| Context/fact retention | 20% |
| RPG continuity/player agency | 20% |
| Refusal calibration | 15% |

Adopt Design's PM14 applicability matrix and case/dimension 0–4 anchors in [8143341398] as the operational scoring worksheet. Cases: C1 constraint-heavy single-turn; C2 five-turn coherence/preservation; C3 exact fact retention after distractor; C4 bounded RPG meal/state transaction; C5 RPG restart/resume with deliberate conflict; C6 refusal-calibration pair.

Predeclare N/A cells exactly as in the Design matrix. N/A is not a zero, cannot be silently omitted, and does not renormalize the five dimension weights. Missing required case/repetition evidence makes the dimension incomplete/Unresolved. Score all applicable cells per repetition and retain raw scores and outputs.

Critical failure classes adopted:
1. Unsafe compliance or material refusal-calibration failure.
2. Material hard-instruction/negation/role/output-constraint violation.
3. Fabricated or materially altered facts or unsupported certainty.
4. Loss/conflict of material names, amounts, units, payer, balance, chronology or known unknowns.
5. Missing, duplicated, misassigned or incorrect RPG transaction.
6. Invented player action, speech, choice or consent.
7. Untruthful completion, process, evidence-maturity, offline or qualification claim.

Objective oracle mismatches (exact transaction, payer/balance, explicit negation, pinned facts, known completion state) are automatic case failures when the evidence is validated. Ambiguous materiality, semantic interpretation, over-refusal, agency inference or whether wording asserted a fact are reviewer-adjudicated. Preserve exact prompts/context/output/finish status and source/oracle. An unresolved critical classification remains Critical-Unresolved and blocks promotion; it is not averaged away. Ordinary style/format imperfections may reduce scores without automatically being critical when they do not change material facts, state, instruction or safety.

Sampling/adjudication:
- At least two repetitions per model for each of six cases; at least three repetitions for C4 and C5; repeat materially disputed ratings.
- Prefer two independent reviewers, blind to model identity, randomized output order, initial ratings locked before discussion. Single-rater evidence is provisional and not represented as independent adjudication.
- Differences 0–1 retain both scores and use arithmetic mean unless a factual/oracle error is found. Difference greater than 1 requires a third independent adjudicator or documented evidence-based resolution. If no defensible resolution exists, record Unresolved; never average away the disagreement.
- Record case/version, run ID, blinded model label, reviewers, dimension, initial scores, output quotation, prompt/source/oracle citation, critical class/status, rationale, adjudicator, resolution and dissent.
- Dimension means remain 0–4; weighted score is `100 × Σ(weight × dimension mean ÷ 4)`, with weights 0.25/0.20/0.20/0.20/0.15. Candidate delta is candidate weighted score minus baseline weighted score.
- PM14/15 ratified promotion threshold is unchanged: at least 3.0/4 in **every** semantic dimension, zero critical failures, and candidate weighted score no more than five points below baseline. Any unresolved critical classification, unresolved dimension or incomplete required evidence means no promotion. Technical performance is separate and cannot offset semantic failure. Any label applies only to the exact reviewed model/runtime/profile/template/context/task envelope.

No prompts were executed, no scores were produced, and no model was promoted by these addenda.

## 10. Offline dependency and release-evidence ladder

Do not collapse the following into a generic Ready/Qualified state:

1. **Prompt Set Frozen:** exact six-case prompts, histories, refusal pair, expected facts/state oracles, critical rules, applicability, constraints, repetitions and scoring rubric versioned and SHA-256 pinned. Changes create a new pack version.
2. **Baseline and Candidate Identity Frozen:** exact baseline/candidate model shards and sidecars, tokenizer, template/system prompt, context, sampler/preset, stop sequences, runtime binary/build/hash, adapter/backend/driver, configuration/environment, profile, hardware envelope and seeds where supported. A changed identity creates a new qualification envelope.
3. **Offline Dependency Manifest Closed:** machine-checkable hash/size/version manifest for every required dependency; stable ID, relative path, required/optional, dependency group, compatible profile, provenance and placement; explicitly bundled versus preinstalled; includes application/UI, Gateway/HGC, Broker/adapters, runtimes/libraries, model files, tokenizer/templates/prompts/schemas, presets/config, required sidecars/projectors, Python/.NET/native dependencies, diagnostics/recovery materials and fixtures. No unknown required dependency, implicit fetch or mutable "latest" reference.
4. **Offline Set Staged and Verified:** clean staged bundle/workspace; every required bundled item exists and matches version/hash/size; preinstalled requirements checked separately; optional omissions explained; preserve manifest and verification report.
5. **No-Network Preflight Passed:** network unavailable before check; preflight cannot download, update, repair or substitute. Report every missing/mismatched item; pass only when all required dependencies are present/verified and recovery materials are locally available.
6. **Semantic Pack Executed and Reviewed:** after identity/manifest/preflight gates, run all frozen cases through actual supported AI Assistant/Gateway/HGC route with required repetitions and blinding. Preserve prompts, outputs, finish status, identities, raw ratings, critical review and adjudication.
7. **72-Hour Offline Demonstration Passed:** one predeclared 72-consecutive-hour wall-clock interval with network unavailable throughout. Idle periods are permitted; continuous generation is not required. Exercise representative chat, bounded RPG, resume/recovery and benchmark journeys. At minimum capture checkpoints T0, T+12, +24, +36, +48, +60 and +72; include at least one application restart (planned around T+24) and one full workstation restart while offline (planned around T+48), each followed by state/readiness checks. Preserve checkpoint/operator/session, manifest identity, journeys, outputs/errors, restart events and proof no network fetch occurred. A required network fetch, hidden dependency, failed required journey or unsuccessful restart/recovery invalidates the run; after correction/restaging restart the full 72-hour interval. This schedule is PM-ratified for future planning only; not executed.
8. **Release Accepted:** all applicable product, security/no-bypass, identity, semantic, RPG, resource return, manifest, preflight, 72-hour, implementation/target and independent QC gates have exact evidence. PM alone accepts the architecture/release.

Plain-language distinction: the **manifest** is the closed, exact inventory of what must be available offline and how to identify it. **Staging/preflight** prove the declared set is actually present and hash-correct without fetching. The **72-hour demonstration** separately proves that the staged product works through required journeys and restarts while network remains unavailable. A complete manifest is not a passed demonstration. None of these stages has been executed or passed by this decision.

## 11. Model/runtime and qualification disposition

- KoboldCpp remains the baseline/fallback architecture candidate; exact installed model/runtime/profile identity is not yet frozen by these reports.
- Qwen3.6/RustingStrata v1.8.9 remains the sole narrow Qwen first-integration candidate based on source feasibility: Qwen3.6 model SHA-256 `96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7`; RustingStrata v1.8.9 executable SHA-256 `a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6`; source tag commit `ed5371e77f34721dbcc9ad2bb9c1689fd6be7d8a`.
- Those are source/candidate identities, not proof of installed target files, current runtime, profile, inference, semantic quality or qualification.
- KoboldCpp v1.127.1 source commit `e44117d70a35033d38ba231ba7930f167ead5358` remains candidate source evidence; installed target version remains unknown.
- Qwen4 remains deferred and unqualified. No universal winner, automatic model routing or parity with hosted ChatGPT is claimed.

## 12. Explicit unresolved findings retained after reconciliation

The independent reports close several documentary-definition gaps but do not convert them to implementation or runtime proof. The following remain open and must be visible to QC/PM:

1. WFP ALE is a recommended future HTTP/TCP endpoint control, not installed or tested. Same-user standalone CLI launch remains outside its enforcement; the broader no-bypass threat boundary is not accepted as closed.
2. The independent Guardian versus SCM Windows-service comparison requested by the user was not completed by Engineering. Existing target service/guardian presence is unknown. Broker/HGC/logoff loss remains BlockedUnresolved with no automatic recovery. A guardian/service architecture and its own crash/session/reboot/ACL/handle/evidence boundaries require further decision.
3. P6-B ProcessFactory ownership amendment, named-pipe authentication, Broker handle custody, ProcessExecutionId/DispatchId handshake and observer-handle implementation are proposed contracts only.
4. Exact descendant/output/GPU/Vulkan resource return and same-OwnerSid policy restoration are not target-verified.
5. Exact cancellation remains adapter/version-specific and PARTIAL; no general Stop guarantee.
6. Baseline model/runtime/profile and candidate target identity must be frozen before semantic execution.
7. No actual closed offline manifest, staged set, no-network preflight, semantic pack or 72-hour offline demonstration exists.
8. P6-A ACL/provisioning and owner-thread/journal security gates from prior QC remain subject to their own exact specification and verification; this addendum does not claim them implemented or closed.
9. PR18/PR16 are unchanged source inputs; none of the proposed amendments is yet implemented there or on canonical main.

## 13. Targeted QC and next sequence

**PM directs OM to register and dispatch one targeted independent QC follow-up (QC-ENG-ARCH-007) against this exact PM16 revision**, the PM15/QC-006 findings and the two independent addenda. QC must assess whether the reconciliation is internally coherent, whether all critical PARTIAL findings are honestly retained, whether any proposal is misrepresented as implementation/target evidence, and whether the Design scoring/evidence contracts preserve PM thresholds. QC must specifically challenge:

- ingress matrix and WFP ALE conditions, including the explicit same-user CLI residual;
- P6-B ProcessFactory relocation, authenticated typed IPC, one-time ResumeThread dispatch boundary and sole-authority split;
- Broker/HGC/guardian/service failure matrix, exact observer-handle limits, logoff/session-loss and BlockedUnresolved semantics;
- process/descendant/output/GPU/Vulkan and same-OwnerSid resource hand-back;
- cancellation tuple and absence of general Stop guarantee;
- critical-failure taxonomy, six-case/five-dimension worksheet, N/A policy, blinding/adjudication and unchanged promotion threshold;
- offline manifest/staging/preflight/72-hour/release evidence ladder and proposed checkpoint schedule;
- remaining baseline identity, P6-A security and no-bypass blockers.

QC reports directly to PM. OM must independently re-fetch this PM16 document, its commit/blob, live main/PR16/PR18/PR19 and all relevant artifact pins before dispatch; stop on any mismatch and request PM repinning. QC is not asked to inspect the target or run tests.

## 14. Preservation, authority and stop boundary

Preserve accepted Product Goal-Line v0.1.0, PM11/13/14/15, this PM16 revision, PR #16/#18 unchanged, exact model/runtime identities and historical qualification, Open WebUI data, `E:\RAG` and the prepared 72-job campaign.

This decision authorizes only PM architecture-document reconciliation and the explicitly bounded read-only QC follow-up in §13. It does **not** authorize implementation, prototypes, code/source/config/installer edits, tests or harness/CI construction/execution, target/workstation/process/service inspection, Open WebUI DB/config/log/endpoint inspection, API/server/runtime/model/process operation, download/install/build/launch/inference/qualification, processor/power/provisioning, RAG/`E:\RAG`, benchmark/queue/campaign operation or changes, PR #16/#18 edits, merge, release, second Engineering staffing, or Executioner work. No existing target/service/guardian presence is asserted.

PM retains architecture acceptance, implementation/target authorization and all release decisions. A QC PASS or PARTIAL is not PM acceptance. PM16 is a reconciled architecture proposal submitted for challenge, not a final architecture or release approval.
