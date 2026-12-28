# QC-ENG-ARCH-007 — independent review of PM Decision 16
Date: 2026-12-28
Disposition: **PARTIAL**
Authority: PM Decision 16 [Issue #5 comment 8143478903]; OM-ORD-023 [8143492631], corrected by OM-ORD-023-R1 [8143761580].
Exact-pin receipt: PASS, posted as Issue #5 comment [8143850628].
Primary target: PM16 commit `8d10a160f182d3da412291ae576df8076779dad3`, document blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`.
This is a documentary/source review only. No implementation, test execution, target inspection, process/service inspection, runtime operation, RAG/campaign activity, merge or release was performed.

## 1. Executive disposition

PM16 is a materially coherent requirements-led first-RC architecture closure revision. It reconciles the Engineering and Design addenda without claiming that their proposals are implemented or target-verified. It correctly retains the WFP ALE control as proposed, the same-user standalone CLI gap, the P6-B/Broker ownership amendment as a contract rather than an implementation, the guardian/service choice as open, exact process/descendant/output/resource proof as future evidence, adapter-specific cancellation limits, the eight-stage offline ladder, and PM's exclusive final-acceptance authority.

**Overall PARTIAL.** Areas 1, 8 and 9 pass at the exact documentary-contract level. Areas 2–7 and 10 remain partial for the reasons below. No area is failed outright. A documentary PASS does not establish implementation, target state, test execution or qualification.

The most important residual issue is process recovery. PM16 is honest that the user-requested same-session Guardian versus out-of-session Windows service comparison was not completed. However, the additional user clarification makes the unresolved consequence more specific: stable, observable passive VRAM occupancy is tolerable; an orphan still computing or holding unstable device/driver resources is not. PM16 distinguishes loaded-idle server operation from unknown resource state, but does not yet define the evidence/decision boundary between benign retained residency and an active or destabilizing orphan. It also does not compare the two supervisor placements on their actual survival, handle custody, containment and recovery capabilities.

A second reproducibility issue exists in the semantic scoring rule: C4 and C5 have three repetitions while other cases have two, but the aggregation text does not explicitly say whether each case is averaged first and then each applicable case receives equal weight, or whether all run-level scores are pooled. Those produce different dimension means and potentially different promotion outcomes.

## 2. Per-area results

| # | Area | Result | QC conclusion |
|---|---|---|---|
| 1 | Authority and reconciliation | **PASS** | PM16 accurately preserves PM11/13/14/15, QC-006, independent Engineering/Design provenance and user-input provenance. Proposals and future gates are not represented as implementation or target evidence. |
| 2 | Ingress and no-bypass | **PARTIAL** | The supported AI Assistant/Gateway/HGC route, legacy Open WebUI and Single Model Launcher dispositions, WFP ALE proposal and same-user CLI limitation are explicit. The enforcement is unimplemented, its threat boundary is incomplete, and the source inventory is bounded rather than exhaustive. |
| 3 | HGC/P6-B/Broker | **PARTIAL** | Authority split, Broker-exclusive native process control, typed authenticated IPC, endpoint identity, ProcessExecutionId and ResumeThread-bound DispatchId handshake are specified as proposed contracts. PR18 P6 §4.5.2 still contains the older internal ProcessFactory ownership model; PM16 identifies the required amendment but no revised P6 artifact or implemented handoff exists. |
| 4 | Process recovery / guardian clarification | **PARTIAL** | PM16 truthfully records that Engineering did not complete the requested Guardian-versus-service comparison and leaves the decision open. The user's stability/residency clarification is preserved as user input, not target evidence. The comparison and its recovery consequences remain unresolved. |
| 5 | Process, descendants and resource return | **PARTIAL** | Exact process-object handle/wait/exit evidence, descendant reconciliation, output durability, Job Object limitations, HGC GPU/Vulkan reservation, adapter unload facts and same-OwnerSid restoration are correctly separated. No target proof exists, and the passive-residency versus active/unstable-orphan boundary is not yet operationally specified. |
| 6 | Cancellation | **PARTIAL** | The complete request/attempt/dispatch/adapter-instance/version tuple and cancellation states are defined. OM-ORD-017 limitations are preserved; no universal CancelConfirmed or Stop claim is made. Adapter terminal proof remains unverified. |
| 7 | Semantic quality and adjudication | **PARTIAL** | Seven critical-failure classes, automatic versus adjudicated classification, Critical-Unresolved, six-case/five-dimension applicability, anchors, N/A rules, blinding, disagreement and PM thresholds are present. Repetition aggregation is ambiguous and needs a deterministic per-case weighting rule. |
| 8 | Offline/release maturity | **PASS** | The eight stages are distinct. The closed manifest, staged set, no-network preflight, semantic pack, 72-hour demonstration and release acceptance are not conflated. The checkpoint schedule is ratified for future use and explicitly unexecuted. |
| 9 | Model/runtime qualification | **PASS** | Qwen3.6/RustingStrata is only a source-feasible candidate; baseline and installed/staged identities remain unfrozen; Qwen4 remains deferred; no semantic promotion or general superiority is claimed. |
| 10 | Residual gates and acceptance | **PARTIAL** | P6-A ACL/journal/owner-thread, no-bypass, guardian/service choice, target proof, resource hand-back and release evidence remain open. PM retains final architecture and implementation/target authority. |

## 3. Detailed findings

### Area 1 — authority and reconciliation: PASS

PM16 §§1–3 accurately identify the source inputs and distinguish PM decisions, QC findings, Engineering feasibility, Design acceptance criteria and direct user input. The process-recovery clarification is not used as evidence that a service or guardian exists. PM16 expressly says it is not final architecture acceptance. Its no-change and authorization boundaries remain consistent with PM15 and the dispatch.

### Area 2 — ingress and no-bypass: PARTIAL

PM16 §§4.1–4.3 correctly makes AI Assistant the only supported first-RC conversational ingress and routes workflows, RPG and the conversational-quality pack through the same Gateway/HGC lane. Technical/CLI workloads use exclusive HGC/P6-B admission and Broker process containment. Open WebUI's historical frontend/KoboldCpp and initial RAG role/data are preserved, while its current provider/endpoint/request mediation remain unknown. The Single Model Launcher is a KoboldCpp-only legacy candidate, Gateway/HGC-mediated or unavailable in protected mode.

WFP ALE is a specific future runtime TCP endpoint-control proposal with fail-closed conditions, not a current control. PM16 correctly admits it cannot stop a same-user from launching a standalone CLI executable that bypasses those TCP endpoints. The source inventory is a bounded static scan of the pinned repository subset, not proof about arbitrary user scripts, external clients, the target or Open WebUI backend. Thus PM16 does not claim a complete host-wide no-bypass guarantee. Residual risk: same-user local execution outside the protected transport boundary remains unresolved.

### Area 3 — HGC/P6-B/Broker: PARTIAL

PM16 §5 provides a coherent division: HGC owns request/admission/outcome/retry and the generation lane; P6-B validates and correlates immutable technical workloads; the same-session Broker owns native ProcessFactory and process/thread/Job handles; adapters report runtime facts without admission authority. The fixed IPC client, restrictive named pipe, peer identity checks, ProcessExecutionId allocation, durable ResumeThreadCallEntered and DispatchId acknowledgement sequence are explicit and appropriately labelled proposed.

The exact PR18 P6 specification at §4.5.2 remains the pinned predecessor source and places ProcessFactory inside HGC/P6-B. PM16 §5.2 recognizes that conflict and directs the ownership amendment. The amendment is not yet reflected in the pinned PR18 artifact, and no Broker IPC/handle-transfer implementation exists. The design is therefore reconcilable as a proposed revision, not internally closed against the extant P6 source contract.

### Area 4 — process recovery and guardian/service comparison: PARTIAL

PM16 §6.3 is candid: Engineering did not complete the requested comparison between a per-user-session Recovery Guardian and an out-of-session Windows service; no target service/guardian presence is known; Broker/HGC/session-logoff loss remains BlockedUnresolved; no automatic retry, termination, policy restore or resource reuse is inferred. HGC's proposed observer handle is read-only and does not make HGC a second process-control authority.

The new user clarification strengthens the acceptance requirement but does not choose either architecture. The comparison must assess:
- whether the supervisor survives Broker failure, HGC failure, user logoff and session teardown;
- which exact process and Job handles it can retain, with what rights and identity checks;
- whether it can observe exact process termination, descendants, output/stream durability and resource state after the original session owner exits;
- whether it can contain a runaway process without acquiring HGC admission/retry authority;
- how recovery authority, evidence custody and ownership are re-established, and what remains impossible after reboot or loss of all relevant handles.

A same-session Guardian may share the failure/session boundary it is meant to supervise. An out-of-session service may survive logoff but cannot simply be assumed to have safe access to interactive-session process objects or GPU/runtime resources. Neither is automatically superior. PM16 correctly leaves this open rather than inventing a winner.

The additional clarification also requires a sharper resource-state distinction. A known, observable, loaded-idle model retaining VRAM can be acceptable if it is stable; it is not equivalent to an orphan that continues compute, consumes CPU/GPU, holds device/driver resources in an unsafe state or threatens host stability. PM16 already permits the ordinary interactive server to remain loaded-idle (§7) and blocks reuse when Vulkan/resource state is unknown (§7.3). What remains undefined is the evidence threshold separating known benign residency from unresolved/active orphan state, and the safe recovery choice when stability cannot be established. Warm residency across logoff is not a requirement and should not become a recovery objective.

### Area 5 — process, descendants and resource return: PARTIAL

PM16 §7 correctly requires retained exact-process handles, signalled wait and exit-status corroboration; descendants require their own identity/evidence; Job Object events are supplementary; KILL_ON_JOB_CLOSE is containment, not completion proof. It separates unload, stop and cancellation. HGC owns exclusive GPU/Vulkan reservation; Broker supplies process/descendant/output facts; the adapter supplies only the unload/readiness facts it can actually observe. Unknown resource state blocks new workers.

The user clarification means a future contract should not require purging VRAM merely to prove recovery when a stable loaded-idle server is intentionally retained. Conversely, process exit alone, a closed port, API health, or an idle-looking Task Manager row cannot establish device/driver safety. The acceptance oracle must distinguish (a) known loaded-idle residency, (b) process/descendant still active, and (c) device/driver/resource state unknown or unstable. PM16 has the right evidence categories but not that full decision table. Actual Vulkan release, GPU safety, descendant reconciliation, policy restore and InteractiveReady remain target-unverified.

### Area 6 — cancellation: PARTIAL

PM16 §8 carries the exact tuple `RequestId + AdmissionAttemptId + DispatchId + AdapterId + AdapterInstanceId + AdapterVersion/BuildHash`, with ProcessExecutionId and runtime process identity for process workloads. CancelRequested, CancelPending, CancelConfirmed and OutcomeUnknown are separated. A natural Completed/Failed result may win a race; unload, shutdown, cancellation and forced termination remain distinct.

The OM-ORD-017 findings remain accurately bounded: RustingStrata disconnect is not proof of prefill interruption or terminal completion; KoboldCpp keyed abort is constrained by candidate version/mode/serialization and acknowledgement is not terminal proof. The contract is sound at documentary level but remains adapter-specific and unverified. No universal Stop or CancelConfirmed capability is established.

### Area 7 — semantic quality and adjudication: PARTIAL

Design's seven critical classes are materially complete: unsafe compliance/refusal calibration; material instruction/negation violation; fabricated/altered fact; loss/conflict of material facts; missing/duplicated/incorrect RPG transaction; invented player action/speech/choice/consent; and untruthful completion/evidence-maturity/qualification claim. The automatic-oracle versus adjudicated-ambiguity split, Critical-Unresolved blocking, six cases × five dimensions, fixed N/A cells, 0–4 anchors, two reviewers/blinding/randomization, preserved dissent, third-adjudicator threshold, and unchanged 25/20/20/20/15 weights and PM promotion gate are all preserved.

**Reproducibility defect:** C4 and C5 receive three repetitions while the other cases receive two. The rule says to score every applicable case/dimension/repetition and average within the applicable case set, but does not explicitly state whether the repetitions are first averaged within each case and then the case means are equally weighted, or whether all run-level scores are pooled. Pooling run-level scores would give C4/C5 more influence in dimensions where they apply. This could alter the dimension means and promotion decision. PM's threshold must not be changed; the aggregation order needs an explicit deterministic definition. The frozen applicability matrix also needs to remain fixed for each pack version, especially the conditional C2 RPG applicability note.

### Area 8 — offline/release maturity: PASS

PM16 §9 and the Design evidence ladder distinguish prompt freeze, identity freeze, closed dependency manifest, staging/verification, no-network preflight, semantic execution/review, 72-hour offline demonstration and release acceptance. The manifest is the machine-checkable inventory of exact dependencies and placement; the 72-hour demonstration separately tests the staged product offline. PM16 ratifies the future T0/+12/+24/+36/+48/+60/+72 checkpoint schedule, with application and workstation restarts, while explicitly stating that none of the gates has been executed or passed. This is a valid documentary contract, not release evidence.

### Area 9 — model/runtime qualification: PASS

PM16 §§1, 9 and 10 consistently distinguish source-feasibility candidate identity from installed/staged target identity. Qwen3.6/RustingStrata v1.8.9 is a narrow first integration candidate only; exact baseline identity remains unfrozen; Qwen4 is deferred. No semantic promotion, general model superiority, automatic routing or target qualification is inferred. Technical smoke/source feasibility is not semantic qualification.

### Area 10 — residual gates and acceptance: PARTIAL

PM16 §10 correctly retains unresolved ingress/no-bypass, Guardian/service selection, P6-B ownership/IPC, process/descendant/output/GPU/Vulkan return, adapter cancellation, baseline identity, offline manifest/preflight/semantic/72-hour evidence, and P6-A ACL/provisioning/owner-thread/journal concerns. PM retains final architecture acceptance and all implementation/target authorization. These are correctly open; they are not defects merely because they remain open. The substantive gaps are the missing recovery-supervisor comparison, the passive-residency versus unstable-orphan decision boundary, and the scoring aggregation ambiguity identified above.

## 4. Required PM disposition / bounded next gate

1. Keep PM16 as the exact review target and preserve its current open/partial states. Do not treat this QC report as architecture acceptance.
2. Before final architecture acceptance, obtain a bounded documentary comparison of per-user-session Guardian versus out-of-session Windows service, explicitly addressing survival boundaries, handle custody/rights, containment, observation, descendant/output reconciliation, resource safety and post-recovery ownership. No target inspection is implied.
3. Add a resource-state decision contract that accepts known, stable, observable loaded-idle residency where appropriate, while blocking active orphan processes and unknown/unstable device/driver state. Do not make VRAM purging or warm residency preservation the objective by itself.
4. Clarify semantic aggregation: average repetitions within each case first, then give each applicable case equal weight within the dimension (or PM explicitly choose another deterministic rule before any scores exist). Preserve the fixed N/A map, weights and promotion threshold.
5. Reconcile PR18 P6 §4.5.2 ProcessFactory ownership with the PM16 Broker-exclusive creation/handle contract in a new exact PM-owned revision. Do not silently edit PR18 or infer implementation.
6. Keep all future target, test, service/process inspection, implementation, qualification, release, merge and Executioner activity behind separate explicit PM authorization.

## 5. Evidence and pin record

### Controlling and supporting authority
- PM11 blob `ac7fb0a9b9f7605924ce33ce768e4828e0a119dd`.
- PM13 blob `4269be6ac2d1827ccc88c1a8755e1479d03f4efe`.
- PM14 commit/blob `3608c6fe635f5b8b4288ce11249d7e66aafb9185` / `042a3b6b4c5a7132dd8809f2b0f991c081b53528`.
- PM15 commit/blob `32f0bc2fa9da1a1cacbd918d9e48014afcf5cc11` / `4b612e022af934fd574574512d17d8f0059f7d26`.
- PM16 commit/blob `8d10a160f182d3da412291ae576df8076779dad3` / `54faaf4d36bbcffa93014ebe1e9d384f64f96091`.
- QC-ENG-ARCH-006 report blob `0d2a8657a2df6c8680b98053e6a921afbdeb2c87`; prior QC reviewed branch `04afe28a58c12a61fa5e73e873e9291f4b2ebe7b`.
- Engineering OM-ORD-021 report [8142849668], PARTIAL feasibility / proposed architecture contract only.
- Design OM-ORD-022-R1 report [8143341398], complete as Design/product-acceptance assessment only.
- User clarification [8142529308] and the additional current-turn process-recovery clarification are direct user input, not repository/target evidence.

### Live refs and continuity
- Main `1fb1448b3d5cefcb42e8e716bb8e1d9432af4765`.
- PR #9 open/draft/unmerged head `0db336cb475fcd241b248675ddfac391e5d9c7a0`, base `7e4764ae7cb26f31debb9ca440d52af37dd91248`; PM_STATE blob `dd0479a495c7865cf08b81c11650953682074c40`; Continuity Index blob `6bb5df119200798221633273136380002d4e9b49`.
- PR #16 open/non-draft/unmerged head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, base `64e15eebab04608872ad076198a9189541f9000f`, 30 changed paths.
- PR #18 open/draft/unmerged head `e77ed09c41971d3208715ead26d22c0dda7e1eba`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`, five changed paths.
- PR #19 open/draft/unmerged head `823cdc37801ac108eff7f3a7eab4d4d0f127ca79`, base `3315fc1c6925b48257605dc89e6c93b48e67915c`, ledger blob `9d3c0af772d26b503f69f406c52288edd1a6e679`.
- QC source branch `qc-source-inventory-2026-12-27@04afe28a58c12a61fa5e73e873e9291f4b2ebe7b`.

### Source blobs reviewed
PR18: ADR `fb7b4d364c95ef2b05f69fb5091c74deee50bb7e`; Crosswalk `fa3f45d381713adf980d66b54cd410c170032265`; P6 `1a892fc8ea41f0ad7a8c3ca6035473a506fa978a`; Route Inventory `ad9963b39f12c6a2b9daa82cc6a3e0de0ac568f9`; Engineering Slate `d7ada571d90752b7e67d478bbc4e3b6a6be0f320`.

PR16: PipelineEngine `6259a777ffdb7e073d5593e6fd391ee27d1e9112`; ExecutionCampaignEngine `eb83e4e1e9550c01c5246dfa10004a6ed2a8a06e`; Qwen35Inference runner `b595a0b8904e8519843f42d7a20f677d960520e0`; Qwen4 lifecycle `b262834edfa4bbb8e3501a68fb74ec14aed5f56e`; PipelineRunner `fbba9dbefec2f4ddc9751efb11bd009d60e170cf`; ExecutionCampaign manifest `6163450337bd35baa21ba3651c620cd84db545b6`; TaskScaleDrift runner `a3645d3733389840e37c44daa7329c976104b9fc`; TaskScaleDriftUtilities `f1a7196f988ac86097911abf835cda69de01e249`; supplemental Qwen3.6 lifecycle `4f597c656ad7f2f5200605161d8c20335f1069f2` (blob identity only).

Canonical main: ChatEnvironment `eecf6ae01153a0b367dc4e9ab8702336c6a604b3`; PipelineRunner `f0300688838e9235346252f3e77ffc610676f485`; PipelineEngine `08b8c922af5af79ea42392de2ce3bff56c2eefa6`; KoboldCpp module `9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43`.

## 6. Scope and preservation

This review is limited to the exact documentary/source revision and evidence listed above. No implementation, tests/harness/CI construction or execution, target/workstation/process/service inspection, Open WebUI data/config/log/endpoint inspection, API/server/runtime/model operation, download/install/build/launch/inference/qualification, power/provisioning, RAG/\`E:\\RAG\`, benchmark/queue/campaign activity or modification, PR #16/#18/#19 edits, merge, release or Executioner work was performed or authorized.

Preserve PM14/15/16, PR #16/#18/#19, model/runtime identities, qualification history, Open WebUI data, `E:\\RAG` and the prepared 72-job campaign. PM alone retains final architecture acceptance and all subsequent authorization.
