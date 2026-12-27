# PM Initial Review — Engineering Architecture Package PR #18

**Document ID:** PM-REVIEW-2026-12-28-01  
**Date:** 2026-12-28  
**Owner:** Project Manager  
**Status:** Initial PM review; released for focused Design and independent QC challenge with Engineering corrections outstanding  
**Repository:** `ianbencher-hash/localai`

## 1. Review target and repository state

PM reviewed Engineering's documentation-only draft PR #18:

- PR: https://github.com/ianbencher-hash/localai/pull/18
- Title: Engineering architecture package: capability crosswalk, qualification routes, P6-A/P6-B
- State: open, draft, unmerged.
- Base: `main@3315fc1c6925b48257605dc89e6c93b48e67915c`.
- Head: `engineering-architecture-slate-2026-12-27@f0155615410534980c1d70ddd609df7511bfb6c6`.
- Main still points to the PR base SHA at review time.
- Exactly five changed files; all are Markdown architecture/continuity documents. No code, configuration, installer or test-harness files are changed.
- No PR review submissions or inline review threads existed at the review checkpoint.

Exact reviewed document blobs:

| Deliverable | Blob |
|---|---|
| `ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `e0a9df10096266450efb2942f20b19178bfb3d88` |
| `ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `82cb0da906178ae9e09566122d89a76d6b3a24e5` |
| `ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `e832fc6ee0f674d38c7b78d7e522538a7afce50c` |
| `ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `c23f6fbf9838c3fdf280560ffceab2654fd08387` |
| `ENGINEERING_ROLLING_SLATE.md` | `b82c47c1e7a47b59d00ac08a8f59aadfcb4a336c` |

The Engineering branch head and PR head matched at review.

## 2. PM verification of package coverage

The package materially addresses the Engineering deliverables required by PM Decisions 2026-12-27-03 and 2026-12-27-04.

### 2.1 Capability crosswalk and roadmap

The crosswalk preserves 46 unique Design capability IDs and maps 70 unique requirement IDs. Its normalized roadmap assigns one permitted status per capability; the current status counts are 29 First release, 6 Later release, 9 Deferred and 2 Future possibility. It keeps functional disposition and implementation, availability, permission, qualification and use-eligibility state separate.

The source/evidence register appropriately distinguishes exact repository source from target installation and qualification evidence. The crosswalk does not silently turn source existence into target availability.

**Required correction:** CAP-RPG-01 through CAP-RPG-04 are currently normalized as `Deferred`. The accepted Design v0.1 staged roadmap places the dedicated RPG in Stage 3, and the controlling PM goal-line decision describes full RPG capability as belonging to a later RPG stage. Engineering's earlier slate normalization also recommended `Later release`. For consistency with the accepted staged sequence, change these four rows to **Later release**, while retaining the explanation that they are outside R1. Do not change accepted Design v0.1. Update any summary or rationale that depends on the four values. If Engineering believes Stage 3 is no longer a committed stage, present that as a PM scope decision rather than silently resolving it through a status label.

The proposed “Tools” display label is not accepted by this review. “Other” remains the stable accepted workspace identity and current display name pending Design advice and an explicit PM decision.

### 2.2 Host generation / processor-policy ADR

The ADR is substantially aligned with PM Decision 04:

- It retains lock-before-final-baseline-read and durable journal-before-setting-write ordering.
- It correctly distinguishes host-level LocalAI arbitration from the current-user scope of Windows power-scheme APIs.
- It binds recovery to machine, owner SID, process identity, scheme GUID and per-side AC/DC state.
- It requires independent AC/DC compare-before-restore and preserves unresolved partial recovery.
- It acknowledges the external actor comparison/write race rather than promising atomic compare-and-swap.
- It makes ordinary generation participate in host admission while keeping benchmark-only processor writes exclusive to benchmark sessions.
- It does not authorize or claim target power-setting changes.

The Global named Mutex with explicit ACL is a proposed architecture choice, not a verified implementation. QC must challenge Windows PowerShell 5.1/.NET Framework availability, ACL provisioning, owner-thread lifetime, abandoned-owner recovery and Global namespace behavior against the supported target. The ProgramData file-lock and broker alternatives should remain documented until the preferred choice passes that review.

### 2.3 Qualification-route inventory

The route inventory contains 16 benchmark/formal-qualification route families, 6 ordinary interactive route families, 6 no-generation route families and 9 generation-capable transport IDs. It includes a 25-action Qwen35Inference menu map.

PM independently fetched the complete PR #16 candidate Git tree at `83e9dcbe8155a8b91d1af60bc308428c88c38c61`. The tree was not truncated, contained 727 blobs and contained exactly 58 files matching Engineering's stated bounded source extensions and selected `LocalAI/Launcher`, `LocalAI/Tools` and `LocalAI/Start_*` path scope. This verifies the inventory count and source-tree boundary, not that PM independently reproduced Engineering's review of every source file or proved the absence of dynamic dispatch.

Engineering appropriately limits the result: the scan is static, not target-local, not an AST/control-flow proof, does not cover arbitrary user scripts and does not inspect the external Open WebUI application.

One stale statement remains in Route Inventory §10.4: it says the Qwen35Inference action map still needs to be read, while §10.5 now contains the completed 25-action map. Update §10.4 to say this gap was closed by §10.5; retain the other stated limitations.

### 2.4 P6-A / P6-B specifications

The specification contains 24 P6-A and 29 P6-B proposed test IDs. The design makes the dependency explicit: P6-B cannot be accepted before P6-A has passed independent verification. The proposed contracts cover cross-root/process/session admission, owner SID, durable journal, AC/DC partial restoration, crash recovery, fail-before-inference, cancellation, retries, immutable plan identity and append-only attempt lineage.

**Required clarification for process-based benchmarks:** the route inventory identifies GT-08 and GT-09 as process-launched model-inference benchmark workloads (including llama-bench, RustingStrata CLI and PolyStrata paths). The P6-B interface currently foregrounds `DispatchGeneration(... exactRequest)`, which reads primarily as an HTTP/chat-completion dispatch. Make the process-based benchmark execution contract explicit as a first-class boundary operation or an equivalently clear typed adapter contract. P6-B tests must prove that failed/busy/mismatched policy yields zero benchmark process starts as well as zero HTTP generation dispatches. A benchmark process must be launched only after the appropriate P6-A BenchmarkSession lease and verified policy, with process identity, command/arguments, exit and output evidence linked to its origin and attempt. Do not allow direct process-launch helpers to bypass the boundary.

## 3. Hard integration gate: Open WebUI

The package correctly records Open WebUI as an external integration not covered by the bounded LocalAI source scan. Its live request path must either be brought through the shared Host Generation Coordinator or be prevented from acting as an unsupported LocalAI product route, with a concrete supported user-facing alternative.

This is a hard acceptance dependency, not a documentation footnote:

- ordinary Open WebUI generation must acquire InteractiveRequest admission and must never apply benchmark processor settings;
- it must be rejected/busy while a BenchmarkSession lease or unresolved blocker exists;
- it must not directly reach KoboldCpp/RustingStrata generation endpoints without equivalent admission;
- QC must verify the property at the actual request/transport boundary, not merely at a PowerShell wrapper;
- Design must assess the user-facing setup/busy/blocked behavior and any effect on the supported direct-chat experience.

P6-B cannot be finally accepted while this integration is unknown or bypassable.

## 4. Department review disposition

**PM disposition: ACCEPTED FOR FOCUSED DESIGN AND INDEPENDENT QC REVIEW, NOT ACCEPTED AS FINAL ARCHITECTURE.** The collection is sufficiently substantial and bounded for parallel review. The issues above remain open for correction/challenge. Any Engineering commit that changes the review target must be identified by exact new head and changed files; reviewers should record the exact revision they reviewed.

### Engineering

1. Change CAP-RPG-01 through CAP-RPG-04 from Deferred to Later release and reconcile the slate/crosswalk wording with the accepted Stage 3 destination.
2. Correct the stale Qwen35Inference statement in Route Inventory §10.4.
3. Make process-based benchmark workload dispatch and process-start fail-before-policy tests explicit for GT-08/GT-09.
4. Keep Open WebUI as a hard, unresolved integration gate; provide concrete supported HGC integration or safe exclusion options for Design/PM review.
5. Keep the PR draft and documentation-only. Do not begin implementation.

### Design

Review the exact PR #18 architecture package, using the accepted Design v0.1 baseline:

- five-workspace capability facade and user-purpose grouping;
- distinction among roadmap status, functional disposition, implementation, operational availability, permission, qualification and use eligibility;
- “Other” versus proposed “Tools” display label (recommend only; PM decides);
- user presentation of SetupRequired, Busy, Blocked, Unavailable/Deferred, ManualOnlyNotQualified and exact-scope Qualified states;
- Open WebUI's role as the current direct-chat surface and the user-visible consequences of HGC Busy/Blocked behavior;
- dead-end prevention, actionable safe next steps and truthful qualification claims.

Do not alter or resubmit accepted Design v0.1 as part of this review. Submit focused recommendations and identify any interaction requirement that needs a PM decision.

### Quality Control

Independently challenge, do not merely endorse, the Engineering package:

- all 46 capability IDs and 70 requirement mappings, roadmap normalization and proposed QC tests;
- complete route classification, including TaskScale/Drift, Qwen35Inference's 25 actions, Qwen4 one-token probe, no-generation cases and all nine GT transport/process paths;
- completeness limits of the 58-file static scan and any dynamic/unscanned route;
- Global Mutex / ACL / ProgramData journal design on the actual supported Windows PowerShell 5.1/.NET Framework environment;
- HGC interactive and benchmark lease exclusion, cross-root/process/session contention, foreign SID, abandoned ownership and crash recovery;
- GT-08/GT-09 process launch control and zero-process-start negative tests;
- Open WebUI/gateway or proxy integration at the actual request transport boundary;
- independent AC/DC restoration, residual external races, journal visibility and unresolved blockers;
- retries/resumes/cancellation preserving new AttemptIds and append-only evidence;
- P6-B acceptance gated on independently verified P6-A.

QC must state exact branch/head/blob identities and distinguish architecture plausibility from source, CI, package and target evidence. No implementation, target testing or power-setting changes are part of the QC review.

## 5. Unchanged authority and safety boundaries

- Design v0.1 remains the accepted product baseline; no R1 expansion is made.
- OPEN-01 remains unresolved; the existing 20–99 validation and 80% default remain; no 100% semantics are approved.
- The existing Prepared 72-job ExecutionCampaign remains untouched.
- No changes to `E:\RAG`, RAG data or indexes.
- Qwen4 remains unqualified pending its established gates.
- Engineering remains architecture/documentation-only until separate PM implementation orders.
- No Executioner implementation order, source/code/configuration change, installer/test-harness implementation, workstation or power-setting operation, runtime/model preparation, inference, qualification, queue/benchmark execution, target installation, merge or release is authorized by this assessment.

## 6. Next PM gate

Engineering supplies the narrow documentation corrections and a concrete process-workload contract. Design and QC complete their independent, scoped reviews. PM then reconciles the reviews, resolves any remaining scope/owner decisions, accepts or revises the architecture and only then considers separate bounded Executioner implementation orders. P6-A acceptance must precede P6-B acceptance.
