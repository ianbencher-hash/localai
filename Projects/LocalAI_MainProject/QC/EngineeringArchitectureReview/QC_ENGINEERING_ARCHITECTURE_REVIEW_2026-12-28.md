# Independent QC Review — Engineering Architecture Package PR #18

**Document ID:** QC-ENG-ARCH-001  
**Version:** 0.1.0  
**Owner:** Quality Control  
**Status:** Independent architecture/evidence challenge; not architecture acceptance or implementation authorization  
**Review date:** 2026-12-28  
**Reviewer target:** `ianbencher-hash/localai`, PR #18, draft/open/unmerged  
**Base:** `main@3315fc1c6925b48257605dc89e6c93b48e67915c`  
**Reviewed head:** `engineering-architecture-slate-2026-12-27@f0155615410534980c1d70ddd609df7511bfb6c6`

## 1. Executive disposition

**QC disposition: RETURN FOR CORRECTION; NOT ACCEPTED AS FINAL ARCHITECTURE.**

The package is a substantial and generally coherent architecture proposal. It correctly separates capability dimensions, inventories the declared route families, identifies the Qwen35Inference actions, describes the host-level policy transaction and makes P6-B dependent on P6-A. The bounded source-tree scan is also accurately limited in scope.

However, three blocking issues prevent architecture acceptance at this revision:

1. The 46-capability crosswalk and the 70-row requirement-to-capability register are internally inconsistent. Their forward and reverse mappings do not agree.
2. CAP-RPG-01 through CAP-RPG-04 remain normalized as `Deferred` in the crosswalk, contrary to the controlling PM correction that they must be `Later release` while remaining outside R1.
3. GT-08 and GT-09 process-launched benchmark workloads are identified, but P6-B does not define a first-class process-launch boundary contract or tests that prove zero benchmark process starts when policy/admission prerequisites fail.

The Open WebUI transport gate is additionally **NOT DEMONSTRABLE AT THIS PHASE** and remains a hard P6-B acceptance blocker. The package itself appropriately acknowledges that its source scan did not inspect the external Open WebUI backend, but it does not yet resolve how the supported direct-chat experience will be admitted or prevented from bypassing HGC.

P6-A's host-transaction architecture is promising and contains the correct core invariants. Its proposed test package still needs explicit ACL provisioning/object-integrity and owner-thread lifecycle coverage before P6-A can be independently accepted.

This is a review of architecture documents and bounded repository evidence. It is not evidence that any P6 test, package, installation, runtime, or semantic qualification has passed.

## 2. Exact review target and controlling authority

### 2.1 PR #18 documents and reviewed blob identities

The five Markdown-only files at the reviewed head were:

| Deliverable | Exact blob |
|---|---|
| `ENGINEERING_CAPABILITY_CROSSWALK_AND_ROADMAP_2026-12-27.md` | `e0a9df10096266450efb2942f20b19178bfb3d88` |
| `ADR_ENGINEERING_HOST_GENERATION_AND_PROCESSOR_POLICY_COORDINATION_2026-12-27.md` | `82cb0da906178ae9e09566122d89a76d6b3a24e5` |
| `ENGINEERING_QUALIFICATION_ROUTE_INVENTORY_2026-12-27.md` | `e832fc6ee0f674d38c7b78d7e522538a7afce50c` |
| `ENGINEERING_P6A_P6B_PROCESSOR_COORDINATOR_AND_BENCHMARK_BOUNDARY_SPECIFICATIONS_2026-12-27.md` | `c23f6fbf9838c3fdf280560ffceab2654fd08387` |
| `ENGINEERING_ROLLING_SLATE.md` | `b82c47c1e7a47b59d00ac08a8f59aadfcb4a336c` |

No code, configuration, installer or test-harness file was part of this PR at the reviewed head.

### 2.2 Governing project records

- PM review: `PM-REVIEW-2026-12-28-01`, blob `1a9f78773e39f528e0800c7b461fcb99b82232e5`.
- PM department handoff: Issue #5 comment `8133057273`.
- Controlling QC assignment: Issue #5 comment `8133382555` (OM-ORD-002).
- QC receipt: Issue #5 comment `8133450763`.
- Accepted product baseline by PM authority: `LOCALAI-PRODUCT-GOALLINE-001`, Design v0.1.0, SHA-256 `b3bb90a2eb9a75d27638f8ed2122c731f5d7f6a5d5dc5cf0f72a1b49087d86f3`, 1,250 lines. The Library copy's original submission header says “not yet accepted”; PM's subsequent review explicitly treats the exact v0.1.0 artifact/hash as the accepted product/requirement baseline. QC uses PM's later acceptance decision as the controlling authority and does not modify the Design artifact.
- PM Decision 2026-12-27-03 and Decision 04 remain controlling. QC does not reopen PM's classification of TaskScale/Sequential RPG Drift as formal qualification or the approved machine-wide concurrency scope.

## 3. Review method and evidence limits

QC fetched all five exact reviewed blobs and independently checked their contents. The following structural checks were reproduced:

- Crosswalk: 46 capability rows, 46 unique capability IDs; 70 requirement rows, 70 unique requirement IDs.
- Every capability row has a capability name, owning component, requirement references, one functional disposition, one roadmap status, an evidence statement and a proposed QC acceptance ID.
- Route inventory: 16 BR families, 6 IR families, 6 NR families and 9 generation-capable transport IDs.
- P6 specification: 24 named P6-A tests and 29 named P6-B tests.
- Qwen35Inference action map: 25 actions in Route Inventory §10.5.
- PR #16 candidate Git tree `83e9dcbe8155a8b91d1af60bc308428c88c38c61`: QC independently fetched the recursive tree; it was not truncated and contained 727 blobs. Applying the declared prefixes (`LocalAI/Launcher`, `LocalAI/Tools`, `LocalAI/Start_*`) and extensions (`.ps1`, `.psm1`, `.psd1`, `.py`, `.bat`, `.cmd`) yielded exactly 58 source files.

The 727/58 result proves completeness only for that exact repository tree, path-prefix set and extension filter. It does **not** prove target-local completeness, inspect the external Open WebUI Python installation, cover arbitrary user scripts or third-party API clients, or prove absence of dynamic/reflection-generated calls. The scan is static pattern review, not AST/control-flow proof. No additional broad scan was performed.

Source blobs inspected for the process-launch challenge include:
- Qwen35Inference `run.ps1`: PR #16 blob `b595a0b8904e8519843f42d7a20f677d960520e0`.
- RustingStrata lifecycle: PR #16 blob `4f597c656ad7f2f5200605161d8c20335f1069f2`.

## 4. Independent review matrix

| ID | Disposition | Affected requirements / routes / tests | Exact evidence and maturity | Finding and acceptance implication | Required correction / owner |
|---|---|---|---|---|---|
| ARCH-01 | **BLOCKING** | All CAP IDs; all 70 requirement mappings; GOV-003 | Crosswalk blob `e0a9df1...`, §§5–6; architecture-document evidence | The capability rows contain 161 forward requirement links; the reverse requirement register contains 161 links, but the membership differs. After excluding explicitly cross-cutting wildcard mappings (GOV-001, GOV-003, GOV-004 and NFR-005), QC found 18 forward-only links and 15 reverse-only links. Examples: CAP-UI-01 lists UX-001, which UX-001's reverse mapping omits; CAP-MOD-01 lists MOD-003, whose reverse mapping omits CAP-MOD-01; CAP-RPG-01 lists UX-005, whose reverse mapping omits CAP-RPG-01; CAP-MEM-02 lists RPG-005/BEN-011, whose reverse mappings omit CAP-MEM-02. In the other direction, MEM-004/RAG-005 include CAP-RAG-05 absent from that capability's row; BEN-007 includes CAP-SET-01/02 absent from their rows; SET-003 includes CAP-BEN-05/06 absent from their rows. Counts and IDs are correct, but the two traceability directions cannot both be authoritative as written. | Engineering must reconcile the two directions so every asserted relationship is consistent, or define and label distinct relationship semantics (for example, requirement ownership versus affected capability) rather than presenting the tables as inverse mappings. Retain legitimate many-to-many relationships and explicit cross-cutting requirements. **Owner: Engineering.** Blocks architecture acceptance until corrected and rechecked by QC. |
| ARCH-02 | **BLOCKING** | CAP-RPG-01..04; RPG-001..008; roadmap normalization | Crosswalk blob `e0a9df1...`, §5 rows CAP-RPG-01..04 and §7; Engineering slate blob `b82c47c...`, roadmap normalization; PM review blob `1a9f787...` | All four RPG capabilities are normalized as `Deferred` in the crosswalk, and §7 repeats that status. PM explicitly required `Later release`, with all four still outside R1. Engineering's rolling slate already shows the normalized status as `Later release` and describes the Stage 3 destination, so the crosswalk and slate disagree. Current counts are First release 29, Later release 6, Deferred 9, Future possibility 2. After the four required corrections the expected counts are First release 29, Later release 10, Deferred 5, Future possibility 2. | Correct all four crosswalk roadmap values and dependent rationales/counts to `Later release`; retain their exclusion from R1. Do not modify accepted Design v0.1. **Owner: Engineering.** Blocks architecture acceptance until corrected. |
| ARCH-03 | **BLOCKING** | BEN-005, BEN-006, BEN-010, BEN-011; GT-08, GT-09; BR-13; P6B-AC-01/03/05; P6B-T14/T26/T29 | ADR blob `82cb0da...` §§4.3/5; Route Inventory blob `e832fc6...` GT-08/GT-09; P6 spec blob `c23f6fb...` §§4.5, 4.8–4.9, 4.12; PR #16 source blobs above. Architecture + repository-source evidence. | Engineering correctly identifies process-launch workloads as benchmark execution: GT-08 launches llama-bench/PolyStrata (and related selected benchmark executables) via `Invoke-LoggedCommand` / `Start-Process`; GT-09 launches RustingStrata CLI benchmark workloads via `Invoke-Qwen36Cli` / `Start-Process`. Route inventory and §10 correctly say policy must be acquired before process launch. However, P6-B's explicit interface exposes `DispatchGeneration(... exactRequest)` and its transport-level oracle is `GenerationDispatchCount`. There is no typed/equivalent process-launch operation contract. P6B-T14 groups HTTP smoke and process-based inference actions; P6B-T26 specifies a generation-transport spy. The test package does not specify a process-start counter/spy or a negative oracle requiring zero benchmark process starts on policy, Busy, SID, journal or boundary failure. This does not meet PM's explicit process-based correction. | Add a typed process-workload/benchmark-launch operation (or an equally explicit adapter contract) to the P6-B boundary. Specify lease/origin/plan/job-or-qualification/AttemptId propagation, executable identity/hash, exact arguments/workload, working directory/environment where relevant, process PID plus creation identity, start/end/exit evidence and captured stdout/stderr. Add separate GT-08 and GT-09 positive/negative tests; policy/admission failures must assert **zero process starts** as well as zero HTTP generation dispatches. Prove no direct helper or nested adapter bypass. **Owner: Engineering.** Blocks P6-B architecture acceptance and future P6-B acceptance. |
| ARCH-04 | **CONCERN** | P6-A ACL/SID/bootstrap; P6A-AC-01/05; P6A-T05/T07/T20/T24; ADR-QC-19 | ADR blob `82cb0da...` §§5.1–5.3/11; P6 spec blob `c23f6fb...` §§3.4, 3.8–3.9. Architecture evidence plus Microsoft API documentation. | The Global named Mutex with restrictive DACL plus protected ProgramData journal is technically plausible for the stated Windows PowerShell 5.1/.NET Framework target. Microsoft documents the `Mutex(Boolean, String, Boolean, MutexSecurity)` overload for .NET Framework 4.8 and the Global namespace for cross-session visibility. Mutex ownership/release is thread-affine. Importantly, Microsoft's constructor documentation says the supplied security is applied when the named mutex is created; if it already exists, the supplied ACL is ignored. The P6-A suite covers foreign SID denial, abandonment and journal failures, but has no explicit test for safe first provisioning, an existing pre-created/mismatched-DACL object, verification of the actual object ACL, ProgramData directory ACL provisioning, or same-thread release/abandoned ownership behavior as a named package test. ADR-QC-19 mentions thread change but is not included in P6A-T01..T24. | Add explicit provisioning/ACL tests: first create; existing compatible object; existing object with unexpected/hostile ACL; wrong owner SID; ProgramData root owner/inheritance/permissions; no insecure fallback; and acquire/release on the owning thread. Verify the actual descriptor after opening an existing object rather than assuming the creation descriptor was reapplied. State the exact .NET Framework API/dependency used; do not accidentally depend on a newer package-only `MutexAcl` helper without packaging it. **Owner: Engineering.** Blocks future P6-A acceptance until demonstrated; not currently proof of an API impossibility. |
| ARCH-05 | **NOT DEMONSTRABLE AT THIS PHASE** | IR-01, IR-06; GT-01/05/06; P6B-AC-01/06; P6B-T19; UX-005; Open WebUI hard integration gate | ADR blob `82cb0da...` §4.3; crosswalk blob `e0a9df1...` §3; Route Inventory blob `e832fc6...` §§10.1/10.4; P6 spec blob `c23f6fb...` P6B-AC-01/T19. Architecture only; external Open WebUI backend source not in bounded scan. | The package honestly states that ChatEnvironment launches an external Open WebUI application and the source scan did not inspect its backend request path. HGC mediation at the actual Open WebUI request/transport boundary is not proven. P6B-T19 is a proposed future test, not evidence that the direct route is already mediated or prevented. PM made this a hard acceptance gate. | Design/Engineering must provide a concrete supported integration (gateway/proxy/request hook) or a concrete prevention of the unsupported direct route plus a supported, user-visible direct-chat alternative. QC must later verify the property at the actual request/transport boundary: InteractiveRequest admission, no benchmark power writes, rejected/Busy during BenchmarkSession/unresolved state and no direct runtime bypass. **Owners: Engineering for architecture option; Design for user-facing contract; PM for resolution.** Blocks final P6-B acceptance. Architecture acceptance remains conditional on this gate being resolved, not merely documented. |
| ARCH-06 | **CONCERN** | BR-13; Qwen35Inference action inventory | Route Inventory blob `e832fc6...`, §10.4–10.5; Engineering slate blob `b82c47c...`, §15. Repository-document evidence. | Section 10.4 still says the Qwen35Inference action map “needs” a focused read, while §10.5 contains the completed 25-action map and the Engineering slate says the map is complete. The stale statement creates contradictory completion status. | Update §10.4 to say that the Qwen35Inference action-map gap was closed by §10.5, retaining the remaining Open WebUI/arbitrary external-source limitations. **Owner: Engineering.** Correct before PR #18 can be considered a consistent architecture package. |
| ARCH-07 | **PASS** | All 46 capabilities; GOV-003 | Crosswalk blob `e0a9df1...`, §§2–5; accepted Design baseline v0.1.0 SHA-256 `b3bb90...`; PM review blob `1a9f787...`. Architecture/library-baseline evidence. | Engineering preserves all 46 unique Design capability IDs and all 70 unique requirement IDs. Each capability row has one disposition and one roadmap status, and the package keeps implementation, availability, permission, qualification, use eligibility, roadmap and functional disposition as distinct dimensions. The source/evidence register does not claim target installation merely from repository presence. The baseline capability/requirement ID sets match. This pass does not waive ARCH-01 mapping-pair inconsistency or ARCH-02 roadmap error. | No correction to the dimensional model or ID sets required. Re-run consistency checks after ARCH-01/02 corrections. **Owner: Engineering; QC rechecks.** |
| ARCH-08 | **PASS** | BR-01..BR-16; IR-01..IR-06; NR-01..NR-06; GT-01..GT-09; Qwen35Inference options 1–25; BR-12/GT-07 | Route Inventory blob `e832fc6...`, §§1–10.5; PR #16 candidate tree `83e9dcbe8155a8b91d1af60bc308428c88c38c61`; Qwen35Inference blob `b595a0b...`; RustingStrata blob `4f597c6...`. Repository-source/static-scan evidence. | Counts are correct: 16 BR, 6 IR, 6 NR, 9 GT. The source-tree scan independently reproduces 727 blobs and 58 selected source files under the declared filter. The 25 Qwen actions are mapped; options 4/12/22 are three-request technical smokes; options 6/8/15/16/21/25 are process-based inference benchmarks; maintenance/preflight/download/build/status/stop/recovery/reused-smoke actions are separated as no new generation. The one-token Qwen4 chat-completions probe is correctly treated as an admitted generation request unless replaced by a verified non-generative endpoint. Limitations in §3 of this report remain. | No route-classification correction identified in the mapped routes. Keep all stated scan boundaries. ARCH-06 separately requires the stale §10.4 text correction. **Owner: Engineering; QC rechecks.** |
| ARCH-09 | **PASS** | P6-A-AC-01..06; P6A-T01..T24; BEN-008/009/010; NFR-001/002 | ADR blob `82cb0da...`, §§3–9/11; P6 spec blob `c23f6fb...`, §§3.5–3.9. Architecture/API-document evidence only. | The architecture retains lock-before-final-baseline reads and durable journal-before-write ordering; binds the transaction to host, SID, PID+creation identity, session, scheme GUID and per-side AC/DC values; separates machine-wide LocalAI arbitration from the current-user Windows power scheme; requires independent AC/DC restoration and compare-before-restore; attempts safe restoration of the unaffected side; preserves unresolved/corrupt state as a host-wide generation blocker; and explicitly disclaims atomic CAS/no-race guarantees against unrelated external actors. This is a specification pass, not runtime proof. | Preserve these invariants. Add ARCH-04's missing tests. Actual Windows PowerShell 5.1 target behavior, ACL provisioning and recovery remain unverified until a separately authorized P6-A test package is executed. **Owner: Engineering; future QC verification.** |
| ARCH-10 | **PASS** | BEN-003/004/011; P6B-AC-04/07; P6B-T17/T28; P6-A prerequisite | P6 spec blob `c23f6fb...`, §§4.5, 4.7, 4.10–4.12/5. Architecture specification evidence. | The package keeps the materialized plan distinct from attempts/stages, requires immutable plan/hash identity, stable campaign/job or qualification identity, unique attempt identity for retry/resume, append-only stage/attempt/recovery evidence and explicit finish/truncation/output validation. It explicitly gates P6-B on independently verified P6-A. The generic retry/resume contract is good; process-start evidence must be added under ARCH-03. | Preserve the contract and extend it to process-launched workloads. **Owner: Engineering; future QC verification.** |

## 5. Detailed traceability discrepancy — ARCH-01

The two crosswalk directions have equal aggregate link counts (161 each), but not equal link membership. After excluding four requirements explicitly expressed as cross-cutting wildcard mappings, QC found:

- **18 capability-to-requirement references absent from the reverse requirement register**.
- **15 requirement-to-capability references absent from the capability rows**.

Illustrative examples (not the exhaustive 33-pair list):

| Direction | Example |
|---|---|
| Capability row → requirement register | CAP-UI-01 lists UX-001, but UX-001 omits CAP-UI-01. |
| Capability row → requirement register | CAP-MOD-01 lists MOD-003, but MOD-003 omits CAP-MOD-01. |
| Capability row → requirement register | CAP-MEM-02 lists RPG-005 and BEN-011, but those reverse mappings omit CAP-MEM-02. |
| Capability row → requirement register | CAP-RPG-01 lists UX-005, but UX-005 omits CAP-RPG-01. |
| Requirement register → capability row | MEM-004 and RAG-005 list CAP-RAG-05, but CAP-RAG-05 omits those requirement IDs. |
| Requirement register → capability row | BEN-007 lists CAP-SET-01 and CAP-SET-02, but those capability rows omit BEN-007. |
| Requirement register → capability row | SET-003 lists CAP-BEN-05 and CAP-BEN-06, but those capability rows omit SET-003. |
| Requirement register → capability row | BEN-012 lists CAP-MOD-03, but CAP-MOD-03 omits BEN-012. |

The complete pair reconciliation should be performed by Engineering against the exact PM-accepted Design requirement register. QC does not dictate which side is correct; it requires one internally consistent mapping model and explicit handling of cross-cutting requirements.

## 6. P6-A Windows/Mutex feasibility note

Microsoft's .NET Framework 4.8 documentation lists the `Mutex(Boolean, String, Boolean, MutexSecurity)` constructor overload. The same documentation describes `Global\` mutex visibility across Terminal Services sessions and warns that unrestricted named mutexes can be interfered with by other users. Microsoft also documents same-thread release semantics and abandoned-mutex behavior. A package-provided `MutexAcl` helper is a separate API surface; Engineering should identify whether it uses the framework constructor or a separately packaged helper.

A particularly important creation detail: the .NET Framework constructor applies the supplied security when the named mutex is created; if the named mutex already exists, the supplied security is ignored. The creation/open path must therefore distinguish a newly created object from an existing one and inspect/verify the actual ACL before relying on it. A restrictive ACL supplied to a constructor is not proof that an existing object has that ACL.

Official references:
- .NET Framework 4.8 Mutex constructors, including the `MutexSecurity` overload and Global namespace/security remarks: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.-ctor?view=netframework-4.8
- Mutex ACL helper API surface and assembly/package: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutexacl
- Named mutex opening/access-denied behavior: https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.openexisting

This supports **technical plausibility**, not successful PowerShell 5.1 target execution. QC did not run Windows PowerShell or exercise the coordinator.

## 7. P6 acceptance gate summary

- **P6-A:** Architecture is promising; future acceptance remains blocked pending explicit ACL/ProgramData provisioning, existing-object ACL verification and owner-thread lifecycle tests, followed by authorized independent test execution and evidence review.
- **P6-B:** Future acceptance is blocked by ARCH-03 process-launch boundary/test omissions and ARCH-05 Open WebUI transport admission. P6-B cannot be accepted by passing isolated route tests while P6-A remains unverified.
- **Architecture package:** Return for the three blocking corrections (ARCH-01/02/03), plus the stale route text correction (ARCH-06) and explicit handling of the Open WebUI hard gate (ARCH-05). QC does not recommend final architecture acceptance at this revision.

## 8. Scope, authority and non-actions

This review is documentary/source-evidence analysis only. QC did not:
- edit Engineering's five artifacts or PM-owned records;
- change the accepted Design v0.1 artifact;
- run P6-A/P6-B tests on the user's machine;
- build an installer/test harness or implement code/configuration;
- read or change Windows power settings;
- start/stop a model/runtime, issue inference, qualification, queue or benchmark work;
- change the 72-job Prepared campaign, RAG corpus/index or `E:\RAG`;
- change target/workstation state;
- merge, release, authorize Executioner or submit an approval review on PR #18.

If PR #18 changes from the reviewed head, these findings do not automatically transfer. QC must record the new head and changed paths and perform an explicit delta review before applying the conclusions to it.

**QC conclusion:** The package is suitable for focused correction, not acceptance. Its strongest sections are the host transaction invariants, route-classification structure and immutable attempt/evidence model. Its main outstanding risks are mapping integrity, the required RPG roadmap normalization, and process-launch admission evidence. The external Open WebUI integration remains a hard, unproven gate.
