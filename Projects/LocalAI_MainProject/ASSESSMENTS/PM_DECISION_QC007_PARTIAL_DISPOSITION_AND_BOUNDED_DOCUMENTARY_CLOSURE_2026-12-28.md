# PM Decision 2026-12-28-17 — QC-ENG-ARCH-007 PARTIAL disposition and bounded documentary closure

**Date:** 2026-12-28  
**Authority:** Project Manager  
**Status:** QC-ENG-ARCH-007 accepted as an independent **PARTIAL** review. PM16 remains the current reconciled first-RC proposal; final architecture acceptance remains withheld.

## 1. Controlling evidence and exact review target

- PM Decision 16: Issue #5 comment [8143478903](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143478903); commit `8d10a160f182d3da412291ae576df8076779dad3`; exact document blob `54faaf4d36bbcffa93014ebe1e9d384f64f96091`.
- Original OM-ORD-023: [8143492631](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143492631).
- Corrected OM-ORD-023-R1: [8143761580](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143761580).
- QC-ENG-ARCH-007 renewed receipt: [8143850628](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143850628), PASS.
- QC-ENG-ARCH-007 report: [8143885621](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143885621); report commit `ab2bd07e213b19ba2673530c2161e0f7a560dc60`; exact report blob `f394ca1933f634c9bf2a761652bf3f00bdc0090d`.

QC independently passed the corrected exact-pin receipt and completed the ten-area documentary/source review. Its overall disposition is PARTIAL: Areas 1, 8 and 9 PASS; Areas 2–7 and 10 PARTIAL; no area FAIL. PM accepts this as a valid independent QC report, not architecture acceptance, implementation evidence, target evidence or qualification.

## 2. PM disposition

PM retains PM16 as the current reconciled first-RC proposal and does not rewrite or retroactively amend the exact QC-reviewed PM16 artifact. The PARTIAL findings are accepted with the following distinctions:

1. **Recovery and resource-state contract:** material documentary gaps require bounded technical closure. The comparison between a same-user-session Recovery Guardian and an out-of-session Windows service was not completed. The evidence threshold distinguishing expected/benign loaded-idle residency from an active or unstable orphan also needs definition.
2. **P6-B / Broker ownership:** PM16's intended split is reaffirmed: HGC/P6-B retains admission, immutable workload validation, policy and correlation authority; the Runtime/Process Broker owns native ProcessFactory construction and all exact process/thread/Job lifecycle handles. Pinned PR18 P6 §4.5.2 still states the prior HGC-owned ProcessFactory arrangement. This is a controlled-document contradiction that must be reconciled in a later PM-owned revision. PR18 is not to be edited by the follow-up department.
3. **Semantic scoring aggregation:** PM resolves the ambiguity with the deterministic rule in §4 below. The Design scoring worksheet must state and implement this formula. The five dimension weights and promotion threshold do not change.
4. **Ingress/no-bypass, cancellation and target proof:** these remain explicit open release/qualification gates, not gaps that prose can close. WFP ALE remains proposed/unimplemented and does not block same-user standalone CLI launch. Same-dispatch terminal cancellation, installed identities, exact process/descendant/output/resource return, target service/guardian presence, and offline/semantic evidence remain unverified. No target operation or test is authorized by this decision.
5. **Offline/release and model identity maturity:** QC's PASS findings are accepted at documentary-contract level only. None of the manifest, staging, no-network preflight, semantic pack, 72-hour demonstration, baseline identity freeze or release acceptance is thereby executed or passed.

## 3. Recovery priority and required resource-state distinctions

The user's direct clarification is adopted as a product acceptance priority, not as repository or target evidence:

- System stability is the overriding concern.
- Observable, passive loaded-idle VRAM residency may remain until a controlled reboot if it is known to be stable.
- Releasing/purging RAM and VRAM is acceptable; preserving warm model/runtime residency across logoff is not a requirement.
- Passive residency must not be conflated with a process/descendant that continues computation, consumes CPU/GPU, holds unsafe device/driver resources or threatens host stability.

The bounded Engineering addendum must turn this priority into an evidence-led decision table. At minimum, distinguish:

- **ExpectedWarmIdle:** the selected persistent server/model is intentionally retained; exact process/runtime/model identity matches the selected profile; there is no active request/dispatch or technical worker; available adapter/runtime evidence supports idle state and records its limits; device/driver state is stable. Expected VRAM occupancy is allowed. InteractiveReady still requires HGC ownership, request/lane, descendant, output, policy and resource invariants to be reconciled.
- **ObservedPassiveResidency:** after a supervisor/session failure, a known process/model allocation remains resident, with evidence supporting no active work and no stability warning. It may remain visibly resident until reboot; do not purge it solely to satisfy a warm-resume objective. This status alone does **not** prove outcome, ownership or descendant reconciliation and does not release a lease, restore policy or permit new generation while those facts remain unknown.
- **ActiveOrphanOrWork:** an unresolved dispatch, active computation, live technical worker/descendant, or resource owner that cannot be safely reconciled. Remain BlockedUnresolved; no new workload, blind retry, policy restore or resource reuse. Any containment or termination authority must be explicit and separately authorized.
- **UnknownOrUnstable:** available evidence cannot establish benign idle residency or stable device/driver state, or indicates instability. Remain BlockedUnresolved and do not admit work, restore policy or reuse resources. The report must state what is observable, what is not, and the safest supported manual recovery boundary.
- **ExitedButResourceStateUnknown:** exact process exit is proven but GPU/Vulkan/device/driver release or stability is not. Do not infer InteractiveReady from process exit alone; remain blocked until the resource-state condition is independently resolved.

Engineering must identify candidate observable signals, their source/owner, failure modes and limitations. Do not invent arbitrary CPU/GPU thresholds or treat API health, Task Manager visibility, a closed port, PID disappearance, VRAM amount alone, or process exit alone as proof of resource safety.

## 4. PM decision: deterministic semantic-score aggregation

For each model and each semantic dimension:

1. Preserve the frozen case-to-dimension applicability matrix. Every case's applicability, including whether C2 is a general-conversation or explicitly RPG variant, must be fixed in the versioned pack before execution. It cannot be selected after seeing outputs.
2. Obtain each repetition's final case/dimension score using the existing reviewer rules: retain both initial reviewer ratings; differences of 0 or 1 use their arithmetic mean unless a factual/oracle error is found; differences greater than 1 require a third independent adjudicator or documented evidence-based resolution; unresolved disagreements remain Unresolved.
3. **First average the final repetition scores within each applicable case.** Repetitions are samples within a case, not extra case weight.
4. **Then average the applicable case means equally to produce the dimension mean.** C4/C5 having an additional repetition must not give those cases greater influence over a dimension than another applicable case.
5. Freeze the exact repetition count per case in the pack version before execution. The existing minimum remains at least two repetitions for every case and at least three for C4/C5. Any additional execution intended to contribute to the primary score must be predeclared in that version; post-hoc diagnostic reruns are separately labelled and do not silently change the primary sample.
6. Missing required repetitions, a missing applicable case, or unresolved required adjudication makes the dimension incomplete/Unresolved and blocks promotion. Do not impute, omit or silently renormalize.
7. Keep dimension weights at 25/20/20/20/15, weighted-score calculation unchanged, and PM promotion threshold unchanged: at least 3.0/4 in every dimension, zero critical failures, and candidate weighted score no more than five points below baseline.

In symbols, for model (m), dimension (d), applicable case (c), and frozen repetitions (r=1,ldots,n_c):

`CaseMean(m,d,c) = arithmetic_mean(FinalRunScore(m,d,c,r))`

`DimensionMean(m,d) = arithmetic_mean(CaseMean(m,d,c))` over the fixed applicable case set.

No dimension mean is calculated when required evidence or adjudication is unresolved. This is a clarification of aggregation only, not a change to the rubric, weights, case set, N/A rules or promotion threshold.

## 5. Bounded documentary follow-up authorized

PM authorizes OM to register and dispatch two independent documentation-only addenda:

### 5.1 OM-ORD-024 — Engineering technical contract closure

Engineering must deliver one bounded addendum that:

- Compares a same-user-session Recovery Guardian with an out-of-session SCM Windows service across Broker failure, HGC failure, user logoff/session teardown, supervisor failure/restart and system reboot. Compare survival boundaries, startup/ownership, exact process and Job handle custody/rights, OwnerSid/SessionId identity, containment authority, descendant/output evidence, resource observation, failure of the supervisor itself, security/privilege/IPC boundaries and post-recovery ownership. Explain what each option cannot prove. Do not assume the service is superior because it survives logoff or that a Guardian is useless because it shares a session.
- Applies the §3 resource-state categories and defines evidence sources, ownership, confidence/limitations and fail-closed consequences. Show separately whether the host is stable, whether a workload outcome is known, whether resources may be reused and whether InteractiveReady is justified. These are distinct decisions.
- Reaffirms the §2 HGC/P6-B versus Broker ownership split and supplies exact proposed replacement wording for PR18 P6 §4.5.2 plus all directly dependent text/sequence references. Explain how HGC's ProcessExecutionId and ResumeThread-bound DispatchId handshake remain authoritative while the Broker owns native ProcessFactory and process/thread/Job handles. Do not edit PR18; identify it as the predecessor document requiring a later controlled PM-owned reconciliation.
- Reports source/document evidence and any genuinely unresolved technical question. A negative or inconclusive recommendation is acceptable; do not force a winner.

This is a documentary/source-architecture addendum only. No implementation, prototype, tests/harness/CI, target/workstation/process/service inspection, Open WebUI inspection, API/runtime/model operation, download/install/build/launch/inference, power/provisioning, RAG/campaign activity, PR edit, merge, release or Executioner work is authorized. Engineering reports directly to PM and stops.

### 5.2 OM-ORD-025 — Design scoring worksheet clarification

Design must deliver a short, exact correction to the operational scoring worksheet that implements §4: final run scores, per-case repetition means, equal weighting of applicable case means, frozen C2 applicability and repetition count, diagnostic reruns, incomplete/unresolved handling, unchanged dimension weights and unchanged promotion threshold. Preserve the seven critical classes, the fixed N/A map and all existing reviewer/adjudication rules. Do not change product scope or model qualification claims.

This is a documentary/product-acceptance correction only. No prompts are executed, no scores are generated and no target/model/runtime is inspected or operated. Design reports directly to PM and stops.

## 6. PM reconciliation and authorization sequence

- OM re-fetches all controlling decisions, QC receipt/report, live main/PR refs and changed-path sets, continuity files and relevant PR16/PR18/PR19 source blobs before dispatch. Stop and request PM repinning if any pin differs.
- Engineering and Design receive separate orders and work independently. Neither may inspect or edit the other's work or alter the pinned source PRs.
- Both departments report directly to PM and stop. OM coordinates only.
- PM reconciles the two addenda into a new exact PM-owned decision revision. PM16 remains unchanged as the exact QC-reviewed source revision and predecessor.
- PM may then authorize a further targeted documentary QC review against the new exact revision. No further QC or implementation work is implied by this decision.

## 7. Authority, preservation and stop boundary

PM alone retains final architecture acceptance, implementation/target authorization and release decisions. QC-ENG-ARCH-007 PARTIAL does not grant acceptance.

Preserve PM14/15/16, PR #16/#18/#19 unchanged, exact model/runtime identities and qualification history, Open WebUI data, `E:\RAG` and the prepared 72-job campaign. PR #9 remains the PM continuity-document branch and may receive PM-owned continuity/assessment updates only.

No implementation, prototypes, source/config/installer edits, tests/harness/CI construction or execution, target/workstation/process/service/Open WebUI inspection, API/server/runtime/model operation, download/install/build/launch/inference/qualification, power/provisioning, RAG/benchmark/queue/campaign activity or modification, PR #16/#18/#19 edits, merge, release, second Engineering staffing or Executioner work is authorized.

**Decision:** Accept QC-ENG-ARCH-007 as PARTIAL; keep PM16 as the current proposed architecture; authorize only OM-ORD-024 and OM-ORD-025 documentary corrections; withhold final architecture acceptance and all implementation/target activity.