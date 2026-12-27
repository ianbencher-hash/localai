# PM Decision — Formal Qualification Classification and Processor-Policy Concurrency

**Document ID:** PM-DECISION-2026-12-27-04  
**Date:** 2026-12-27  
**Owner:** Project Manager  
**Status:** Controlling PM architecture decision and cross-department consultation assignment  
**Programme stage:** Architecture only; no implementation order  
**Supersedes:** Nothing in accepted Design v0.1 or PM Decision 2026-12-27-03. This decision resolves two PM-classification questions raised by Engineering and adds dependencies to the candidate benchmark package.

## 1. Decision summary

1. Formal model-generation runs whose outputs are collected as model, task, drift, refusal or capability qualification evidence are **benchmark-class executions**, regardless of the module or workspace that launches them. They must pass through the one Mandatory Benchmark Execution Boundary and receive verified benchmark processor policy before generation.
2. Ordinary interactive AI Assistant and RPG turns are **not** benchmark-class and must not acquire or change benchmark processor policy.
3. Deterministic synthetic tests that make no model-generation call are **not** benchmark-class and must not acquire or change processor policy.
4. The supported concurrency contract is **one LocalAI inference/generation operation and at most one active benchmark processor-policy lease per physical Windows host**, across LocalAI roots, processes and interactive sessions. A normal interactive generation cannot begin while a benchmark policy lease is active; otherwise it could unintentionally run under benchmark-only power settings.
5. The current same-workspace transaction ordering is retained: acquire the exclusive coordination lease before final active-scheme and AC/DC baseline reads; durably write and verify the recovery journal before any power-setting write. The lock/journal's current per-workspace location is insufficient for the new cross-root concurrency contract.
6. A distinct **Processor Policy Coordinator / Transaction Hardening** package is a prerequisite to, or a separately verified dependency of, the **Mandatory Benchmark Execution Boundary** package. Engineering must specify both boundaries and their dependency contract. This is not an instruction to Executioner to replace the current helper now.

## 2. Governing authority and exact evidence reviewed

- Accepted product goal-line: `LOCALAI-PRODUCT-GOALLINE-001`, Design v0.1.0, exact accepted Library SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`.
- Controlling Engineering architecture order: `PM-DECISION-2026-12-27-03`, blob `993247c0b459ace0da12f5ef7235c27a2040b95e`, on `project-continuity-context-2026-12-26`.
- Adaptive Context Memory architecture input: `PM-ARCH-INPUT-2026-12-27-01`, blob `69683cfe4a6a5e36aec1b2eefd3b4887d5b04306`, same branch.
- Engineering rolling slate: `LOCALAI-ENG-SLATE-001`, blob `f1fa271365180a4b2fcf562f9eedc5029fb38f68`, on branch `engineering-architecture-slate-2026-12-27`, observed head `610f964efe50ce44ea3724d50ac9c24a18b84523`.
- Processor helper reviewed: `LocalAI/Launcher/Engine/Compute/TemporaryProcessorCeiling.ps1`, blob `351415dc2074b4e32caf4adae11b3fb8fc0c48c2` on `main`; same blob was fetched from PR #16 validation branch. The helper derives both lock and journal paths from `WorkspaceRoot`.
- PR #16 was live-verified open, non-draft and unmerged at head `83e9dcbe8155a8b91d1af60bc308428c88c38c61`, based on `qwen36-semantic-pilot-readiness-v0.1` at `64e15eebab04608872ad076198a9189541f9000f`. Its validation-package scope is not an accepted product architecture or target-install authorization.

Repository source and CI establish repository facts only. Nothing in this decision establishes target installation, current target power values, runtime behaviour or a completed benchmark.

## 3. Qualification classification

Classification is determined by the execution's **purpose and evidence contract**, not by its module name, menu location or scenario genre.

### 3.1 Mandatory benchmark-class routes

A run is benchmark-class when it intentionally invokes model generation to produce structured evidence used to assess or qualify a model, runtime, configuration, task capability, drift resistance, refusal behaviour, or a comparable capability claim.

This includes formal:
- TaskScale task-size ladder runs;
- Sequential RPG Drift runs;
- refusal-calibration runs;
- other formal model/capability qualification runs that generate outputs and record them as qualification evidence;
- benchmark or semantic-qualification generations, regardless of whether they are launched from StandaloneBenchmarks, ExecutionCampaign, TaskScaleDrift or another supported surface.

Every such route must enter the Mandatory Benchmark Execution Boundary. Policy acquisition, application and readback verification must succeed **before the first model-generation call**. Failure or uncertainty fails closed before inference.

The boundary must not require an artificial `CampaignId` for a non-campaign qualification run. Its common identity contract must support a campaign or formal qualification as the origin, with stable origin-run, job/scene/case, attempt and stage identities as applicable. Exact schema names remain for Engineering to specify; identity lineage and append-only history are mandatory.

### 3.2 Excluded from benchmark-class policy

- Ordinary interactive direct chat and user-directed RPG turns.
- A one-off exploratory conversation that is not being executed as a formal qualification run and is not being recorded as qualification evidence.
- Deterministic synthetic controller, orchestration or recovery fixtures that use mocks/stubs and make zero model-generation calls.
- Pure static checks, schema tests and other no-inference tests.

These activities must not acquire or modify benchmark-only processor policy. They may not run concurrently with a held benchmark policy lease, because that would expose ordinary generation to a temporary benchmark setting.

When a smoke or pilot produces model output that is used to satisfy a formal technical or semantic qualification gate, it is benchmark-class for purposes of this policy, even if the request count is small.

## 4. Supported processor-policy concurrency domain

### 4.1 PM ruling

The LocalAI supported model is a single host-level execution lane:

- One LocalAI model-generation operation at a time across all LocalAI workspace roots and processes on the physical Windows host.
- At most one active processor-policy transaction/lease across those roots and processes.
- The exclusivity must cover interactive sessions on that host, not merely one PowerShell process or one workspace-local lock file.
- No non-benchmark LocalAI generation may begin while a benchmark policy lease is active.
- A second root/process/session must fail closed or wait before it reads a competing baseline, changes power settings, or begins inference.
- No supported concurrent multi-account LocalAI generation is assumed. Cross-account behavior must fail closed unless the shared coordinator and recovery model can prove safe serialization and ownership.

This is a conservative LocalAI coordination contract for a shared physical machine. It is not a claim that Windows stores one universal power scheme for all users.

### 4.2 Windows API scope and transaction owner

Microsoft documents `PowerSetActiveScheme` as setting the active power scheme **for the current user**. `PowerGetActiveScheme` retrieves the active scheme and documents its `UserRootPowerKey` argument as reserved and required to be NULL:

- [PowerSetActiveScheme](https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powersetactivescheme)
- [PowerGetActiveScheme](https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powergetactivescheme)

Accordingly:
- The transaction journal must bind the lease to the originating machine identity, Windows user SID, active scheme GUID, workspace/origin and exact original/applied AC/DC values.
- Only the originating Windows principal may perform restoration of that principal's recorded power settings.
- A process or user from another SID must never adopt, overwrite or attempt to restore the originating user's transaction.
- If another SID discovers a stale/unresolved host-level lease or recovery record, the new benchmark lease must remain blocked. Recovery must be performed by the recorded owner SID, or by a separately specified and authorized recovery procedure. Do not invent cross-account restoration authority.
- The host-level coordinator must be safely accessible to LocalAI roots that are allowed to contend for it, while retaining appropriate ACLs and owner identity. Engineering must recommend the concrete Windows synchronization and journal-location mechanism and document its failure modes.

A machine-wide arbitration lock is required by this PM concurrency contract even though the Windows API's active-scheme operation is documented as current-user scoped. The coordination scope and the OS API scope must not be conflated.

## 5. Processor transaction invariants

The architecture and all later implementation packages must preserve these invariants:

1. Acquire the shared exclusive processor-policy lease before the final active-scheme and AC/DC baseline reads. Do not follow a baseline-read-then-lock sequence.
2. Resolve and validate the requested percentage against the unchanged current range. Preserve the existing 20–99 validation.
3. Compute each applied side independently as no higher than both the requested maximum and that side's original value. Never relax a stricter pre-existing AC or DC ceiling.
4. Write the recovery journal durably and verify its readback before the first power-setting write.
5. Compare each side against its recorded baseline immediately before applying it. Do not overwrite changes made by another actor.
6. Verify the applied AC and DC values before any benchmark-class model generation begins.
7. Restore AC and DC independently. If one side has been externally changed, do not overwrite that side; still attempt to restore the other side if its current value still equals LocalAI's recorded applied value.
8. Preserve a journal that records per-side outcomes and any unresolved conflict. Never delete the journal or report successful restoration while either side remains unresolved.
9. Compare current values with the recorded LocalAI-applied values before restoring; never overwrite an external change.
10. Any unresolved processor-policy transaction blocks every subsequent benchmark/qualification lease from every LocalAI root. The host-level coordinator must make this discoverable cross-root.
11. Release the host-level lease only after the transaction has reached a verified restored state, or after recording a durable unresolved state that continues to block new LocalAI generation under the policy described above.
12. Cancellation, retry, resume, process exit and crash recovery must preserve these invariants and original attempt evidence.

The current helper's ordinary same-workspace sequence is sound: it acquires its lock before reading the power baseline, records the transaction before setting writes and verifies the applied values. The architectural gap is that its lock and recovery journal are located under each `WorkspaceRoot`, so separate roots do not share contention or recovery discovery. The current restoration path also aborts before attempting the unaffected side if it detects an external change on the other side. These should be addressed as explicit, tested design requirements, not treated as proof that the whole helper is defective.

## 6. Implementation-package dependency ruling

Engineering's proposed Mandatory Benchmark Execution Boundary remains the right first visible execution package, but it is **not self-contained** until shared processor-policy coordination and recovery have a defined contract.

Engineering must specify two separately testable packages:

### P6-A — Shared Processor Policy Coordinator and Transaction Hardening

Purpose: provide one supported host-level lease and cross-root recovery authority for the benchmark-only processor transaction.

Required design scope:
- Host-level serialization across LocalAI roots, processes and sessions.
- Owner SID, machine, scheme and lease identity in recovery evidence.
- Cross-root discovery of active and unresolved transactions.
- Lock-before-baseline ordering, journal-before-write ordering and exact pre-write/readback verification.
- Independent AC/DC restoration with per-side compare-before-restore and retained partial-conflict journal.
- Crash/interruption/recovery state machine.
- Explicit behavior for inaccessible shared lock/journal, stale lock, different SID, missing/corrupt journal and power-plan changes.
- Race-injection and recovery acceptance matrix.

### P6-B — Mandatory Benchmark Execution Boundary

Dependency: P6-A contract implemented and independently verified; plus the approved campaign/qualification identity and generator contracts.

Required design scope:
- One shared entry contract for every supported benchmark and formal qualification generation route.
- All routes acquire the P6-A policy lease and verify application before inference.
- Removal or retirement of optional policy switches and direct-generation bypasses from benchmark-class paths.
- Explicit classification of campaign versus formal qualification origin without weakening exact evidence linking.
- Consistent retry, resume, cancellation, cleanup, restoration and interruption recovery.
- Exact campaign/qualification, job/case, attempt, stage and generation evidence identities, preserving append-only history.
- Tests proving every supported entry route either acquires/verifies policy or fails before any model-generation call.
- Tests proving an unresolved policy conflict blocks later benchmark-class work from every LocalAI root.

P6-A and P6-B may be developed as separate packages or as tightly coupled, independently reviewable subpackages, but the acceptance contract must preserve the dependency: route integration cannot be accepted as complete while cross-root policy serialization and recovery remain unproven.

Do not instruct Executioner to replace the existing helper before Engineering has completed the architecture and QC has challenged the proposed ownership, locking and recovery contract.

## 7. Cross-department assignments

### Engineering

Continue the already-authorized architecture assignment. Add these decisions to the architecture record and:

1. Complete the atomic capability/requirement/source/evidence/QC-acceptance crosswalk and normalize each roadmap row to exactly one allowed status: First release, Later release, Deferred or Future possibility.
2. Complete the supported benchmark/qualification route inventory across StandaloneBenchmarks, ExecutionCampaign, TaskScaleDrift and any other generation-producing entry point. Classify each route using §3 and name the exact source ref/blob.
3. Produce a processor-policy concurrency and recovery ADR that respects the OS API scope in §4.2 while enforcing the host-level PM contract in §4.1. Compare viable lock/journal designs, ACL and SID behavior, crash release, root discovery, and false-lock/stale-journal handling.
4. Specify P6-A and P6-B with dependencies, contracts, error states, recovery, rollback, outputs and independent acceptance tests. Include cancellation/retry/resume and no-inference proofs.
5. Preserve exact evidence provenance and mark uninspected routes, target behavior and unknowns as unknown. Do not start implementation.

### Quality Control

Independently challenge the completed architecture and its proposed acceptance matrix, without implementing the design:

1. Challenge the completeness of the benchmark/qualification route inventory and the execution-purpose classification, including TaskScaleDrift.
2. Verify the fail-before-inference property for every supported route and negative cases for unavailable/busy/mismatched policy coordinator.
3. Challenge cross-root, concurrent-process and multi-session race tests; lock release on process death; unresolved-journal visibility from another root; owner-SID mismatch; and partial AC/DC restore.
4. Verify retries, resumes and cancellation preserve distinct attempt identity and append-only evidence.
5. Challenge the proposed availability/qualification status model separately from roadmap status and functional disposition.

QC's response is an independent review, not architecture acceptance or implementation authorization.

### Design

Review the five-workspace capability facade and the user-facing status model against the accepted Design v0.1 baseline. In particular, advise how to present:
- setup required / actionable preparation;
- blocked / exact unmet prerequisite and safe next action;
- unavailable or deferred / not currently delivered;
- available for manual use but not qualified for automatic routing;
- qualified / the exact qualification scope and evidence level.

Keep roadmap status, operational availability and qualification state distinct. Design should focus on user comprehension and dead-end prevention, not rebuild the old menu maze. This is a focused consultation on the current architecture assignment, not a request to resubmit or alter accepted Design v0.1.

## 8. Unchanged decisions and authorization boundaries

- OPEN-01 remains unresolved. The active percentage validation stays **20–99**. The initial default remains **80%** and owner configurability remains ratified. No 100% semantics are approved or implied.
- No R1 scope expansion is made by this decision. Design v0.1 remains unchanged.
- The existing Prepared 72-job ExecutionCampaign state remains untouched.
- No changes to `E:\RAG`, RAG source libraries or indexes.
- Qwen4 remains unqualified absent the established technical and semantic gates.
- Engineering remains authorized only for architecture documentation and specifically scoped read-only source inspection.
- This decision does not authorize source implementation, PowerShell/BAT/config/installer/test-harness changes, target/workstation operations, power-setting changes, state migration/reset, runtime/model preparation, inference, semantic qualification, benchmark/queue execution, installation, merge or release.
- No Executioner implementation package is authorized. A later PM order is required after Engineering submits architecture, PM reviews it, QC independently reviews it and PM resolves the remaining gates.
- The user retains final authority over all owner-reserved decisions and any separate target operation approval.

## 9. Next gate

Engineering continues the crosswalk, route inventory, roadmap normalization, processor-policy ADR and P6-A/P6-B specifications. Design and QC provide the scoped reviews above. Engineering then submits the complete architecture-only package for PM review. PM will not issue an Executioner implementation order before the independent QC review is complete.
