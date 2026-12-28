# Independent QC Delta Review — Engineering Architecture PR #18

**Document ID:** QC-ENG-ARCH-002  
**Version:** 0.1.0  
**Owner:** Quality Control  
**Status:** Independent delta review and P6 test-contract challenge; not final architecture acceptance  
**Review date:** 2026-12-28  
**Controlling order:** OM-ORD-005, Issue #5 comment 8134146529  
**Reviewed PR:** `ianbencher-hash/localai#18`  
**Exact head:** `be212e8d5d3183755f76da70a6f77037dbafb50c`  
**Exact base:** `main@3315fc1c6925b48257605dc89e6c93b48e67915c`

## 1. Executive disposition

**QC delta disposition: ARCH-01, ARCH-02 and ARCH-06 are corrected at the pinned revision. ARCH-03 is materially corrected. ARCH-05 now has the correct unsupported-route safeguard. ARCH-04 is substantially improved but still has a .NET Framework create/open decision gap. P6 acceptance-test coverage requires further additions. Three PM-flagged documentation-coherence defects remain.**

The revised package is a meaningful correction. The canonical capability/requirement mapping now reproduces exactly; roadmap values match PM's normalization; the GT-08/GT-09 typed process-workload contract and separate process-start oracle are present; the Mutex/ProgramData design now contains specific ACL and thread requirements; and the route inventory correctly says the Qwen35Inference action map is complete.

QC does **not** recommend final architecture acceptance yet. Outstanding items:

1. The Mutex create/open flow does not explicitly handle the .NET Framework constructor's `UnauthorizedAccessException` case for an already-existing secured Mutex when the caller lacks `FullControl`. A limited-rights `OpenExisting` path is described, but the transition into it and its concurrent create/open test oracle need to be explicit.
2. The 34 P6-B test contracts omit tests for the newly specified Busy/RequestId/AdmissionAttemptId/DispatchId/OutcomeUnknown lifecycle, and do not explicitly cover abrupt coordinator-owner death while a child inference process is active.
3. P6B-T19 needs a concrete pass/fail oracle for the two allowed Open WebUI dispositions (actual HGC mediation or effective prevention of the unsupported route).
4. Process-factory ownership is not sufficiently explicit: `processFactory` appears as an argument to `DispatchBenchmarkProcess`. It should be a boundary-owned, test-injectable dependency, not a caller-supplied delegate that can create an unmediated path.
5. Engineering rolling slate §16.7 and §16.8 remain stale; the §16.7 self-blob request must be handled without attempting to embed a file's own content-derived SHA into itself.
6. The P6 specification still orders section 11 before section 10.

No P6 tests were executed. No target, workstation, Windows power, process, runtime, API, inference, benchmark, campaign, RAG or `E:\\RAG` operation was performed.

## 2. Exact revision verification

QC independently fetched each path at commit `be212e8d5d3183755f76da70a6f77037dbafb50c`. All five live blob SHAs matched OM-ORD-005's pins exactly.

| Engineering artifact | Verified blob SHA | Result |
|---|---|---|
| Capability crosswalk / roadmap | `fdd77fca2a226c143161a19843e7ce65c099d6c5` | Exact match |
| Qualification route inventory | `9b6af7426f4e588f1a552e8a464f63d3c0a9dff8` | Exact match |
| Host-generation ADR | `2d5d3bde2d49555c451301c23679ffae53d641bd` | Exact match |
| P6-A / P6-B specifications | `0bf1e9e27ba4996f3200d3dd12e0ab618c686030` | Exact match |
| Engineering rolling slate | `b540b1d8068e30574da5547b438e1447379f2384` | Exact match |

PR #18 remained open, draft, unmerged, based on `main@3315fc1c6925b48257605dc89e6c93b48e67915c`, and limited to the same five Markdown documents at the final review check. The review did not follow a moving branch.

## 3. ARCH-01 — canonical mapping integrity

<badge>PASS at pinned source revision</badge>

QC independently parsed the primary capability crosswalk (§5) and reverse requirement register (§6), not merely the recorded result in §10.4.

| Check | Independent result |
|---|---:|
| Unique capability rows | 46 |
| Unique requirement rows | 70 |
| Forward direct-pair count | 159 |
| Reverse direct-pair count | 159 |
| Forward/reverse exact pair-set equality | True |
| Forward-only pairs remaining | 0 |
| Reverse-only pairs remaining | 0 |
| Unmapped direct product requirements | 0 of 65 |
| Cross-cutting overlays | 4 |
| Governance-only requirement | 1 (`GOV-002`) |

The four overlay rows are explicitly excluded from atomic direct pairs:
- `GOV-001`: each capability record distinguishes end-state, R1 and verified implementation.
- `GOV-003`: each capability retains independent disposition and roadmap fields.
- `GOV-004`: independent verification applies across capability/evidence production.
- `NFR-005`: shared-service architecture overlay.

`GOV-002` is retained in the 70-row requirement register as a PM authorization/governance gate, with no product capability pair. QC confirms this is the correct treatment under the accepted Design baseline and PM Decision 05.

### 3.1 Review of every disputed-pair rationale

QC checked all 18 forward-only decisions and all 14 reverse-only decisions in §§10.2–10.3 against the stated direct-ownership criterion. The Keep/Remove/Add rationales are consistent with the capability and requirement responsibilities. No disputed rationale left an unresolved pair or a direct product requirement unmapped.

**Original forward-only pairs**

| Pair | Engineering decision | QC assessment |
|---|---|---|
| CAP-UI-01 → UX-001 | Keep | Shell/navigation owns the five-workspace entry surface. |
| CAP-UI-03 → MOD-001 | Remove | Module metadata is not exact model artifact identity. |
| CAP-UI-03 → SET-002 | Remove | Module metadata does not own typed profile separation. |
| CAP-MOD-01 → MOD-003 | Remove | Artifact identity does not own manual-versus-automatic eligibility. |
| CAP-MOD-04 → SET-003 | Keep | Generation preset values are versioned and frozen for a run. |
| CAP-MOD-05 → CTL-004 | Keep | Exact runtime/profile qualification directly gates a permitted reroute. |
| CAP-MOD-05 → CTL-007 | Keep | Exact qualification directly gates fallback eligibility. |
| CAP-WF-04 → CTL-003 | Keep | Adaptive controller owns defined drift evaluation. |
| CAP-WF-04 → CTL-005 | Keep | Controller owns obligation/attempt preservation during rerouting. |
| CAP-WF-05 → CTL-004 | Keep | Controller policy profile constrains eligible alternate routes. |
| CAP-CTL-01 → CTL-006 | Keep | Deterministic validation enforces branch/retry/policy limits. |
| CAP-MEM-02 → RPG-005 | Remove | Generic event recording is not RPG domain-state validation/commit authority. |
| CAP-MEM-02 → BEN-011 | Remove | Benchmark reconstruction belongs to benchmark/evidence capabilities. |
| CAP-RPG-01 → UX-005 | Keep | RPG workspace owns the product-level distinction of RPG from chat/workflow/benchmark. |
| CAP-BEN-01 → BEN-002 | Remove | Catalogue does not own plan materialization or its no-inference property. |
| CAP-SET-01 → SET-002 | Keep | Central settings ownership preserves distinct typed profile domains. |
| CAP-FUT-01 → SEC-003 | Remove | Optional adapters consume, but do not own, shared permission/consent policy. |
| CAP-CTL-01 → AI-004 | Remove | Origin conversation/final-response linkage belongs to workflow/session services. |

**Original reverse-only pairs**

| Pair | Engineering decision | QC assessment |
|---|---|---|
| CAP-BEN-05 → NFR-002 | Add | Host policy coordinator directly bounds concurrency/resource use. |
| CAP-BEN-05 → SET-003 | Add | Processor policy binds the frozen effective policy revision/hash. |
| CAP-BEN-06 → SET-003 | Remove | Evidence records settings identity but does not own settings versioning. |
| CAP-CTL-01 → MEM-006 | Add | Deterministic validation prevents unverified summaries/proposals becoming state. |
| CAP-MEM-02 → CTL-005 | Add | Append-only events preserve prior obligations/attempt history during reroute. |
| CAP-MOD-02 → NFR-002 | Add | Runtime adapters own process/resource preflight facts. |
| CAP-MOD-03 → BEN-012 | Add | Direct chat is the concrete ordinary path that must not acquire benchmark-only power policy. |
| CAP-OPS-02 → SEC-003 | Remove | Recovery journal preserves transaction state; it does not authorize consequential actions. |
| CAP-RAG-05 → MEM-004 | Remove | User-source RAG workspace is not session-memory authority/retrieval. |
| CAP-RAG-05 → RAG-005 | Add | RAG workspace directly exposes separation of source collections and session memory scopes. |
| CAP-SEC-01 → SEC-001 | Remove | Permissioned actions do not own the core local/offline deployment property. |
| CAP-SET-01 → BEN-007 | Add | Central settings owns the owner-configurable benchmark ceiling setting. |
| CAP-SET-02 → BEN-007 | Add | Versioned policy registry owns storage/version identity for the configurable ceiling. |
| CAP-UI-03 → UX-002 | Remove | Module declarations do not own purpose-led navigation. |

The independent parser also confirmed 46/70 unique rows and no capability/requirement identifier drift from the accepted Design v0.1 baseline. The accepted Design file was not changed.

## 4. ARCH-02 — roadmap normalization

<badge>PASS at pinned source revision</badge>

The crosswalk now marks CAP-RPG-01 through CAP-RPG-04 **Later release**, preserving their exclusion from R1. Independent row counts are:

| Roadmap status | Count |
|---|---:|
| First release | 29 |
| Later release | 10 |
| Deferred | 5 |
| Future possibility | 2 |
| **Total** | **46** |

The crosswalk §10.5 and Engineering rolling slate §16.3 agree on the four RPG dispositions and the normalized totals. No roadmap correction remains for ARCH-02.

## 5. ARCH-03 — GT-08/GT-09 process-launch boundary

<badge>PASS with implementation/test-contract conditions</badge>

The new P6 specification §4.5.1 is a substantial correction. It defines `DispatchBenchmarkProcess` as a first-class guarded operation before the actual `Process.Start` boundary. The process-workload identity includes:
- campaign or formal-qualification origin and unit identity;
- unique AttemptId, StageId/GenerationId where applicable, WorkloadId and GT route ID;
- immutable manifest/plan and hash;
- frozen policy revision/hash and verified P6-A BenchmarkSession lease;
- owner SID and clean/recovered journal state;
- canonical executable path, hash/version/build, exact argument vector and its hash;
- canonical working directory, environment identity hash and non-secret environment values;
- runtime/model/profile qualification-envelope identity;
- ProcessExecutionId, PID plus process creation identity/StartTimeUtc, owner SID/session, parent process identity, exit/cancellation details and stdout/stderr evidence references/digests.

The positive/negative oracles correctly separate:
- HTTP generation: `GenerationDispatchCount == 0` at the actual HTTP generation transport.
- Process benchmark: `ProcessStartCount == 0` at the instrumented process factory immediately before `Process.Start`.

P6B-T30/T31 cover GT-08 positive/negative paths; P6B-T32/T33 cover GT-09 positive/negative paths. They bind positive execution evidence to the workload attempt and no longer rely on wrapper logs or absent output files.

### Remaining contract clarifications

1. **Factory ownership:** the logical signature is `DispatchBenchmarkProcess(attemptContext, processWorkloadSpec, processFactory)`. State explicitly that the production factory is owned/registered inside HGC/P6-B and that callers cannot supply an arbitrary delegate. A test seam may replace the internally owned factory with a spy/fake. Add a bypass test proving that an unregistered caller-supplied factory cannot run before admission.
2. **Negative-class enumeration:** §4.5.1 lists owner/thread/lease invalidity, working-directory/environment identity mismatch and recovery-blocked cases. P6B-T31's enumerated examples do not name all of these, and T33 says to repeat T31's classes. Update T31/T33 to explicitly cover every §4.5.1 negative class rather than relying on a general phrase.
3. **Abrupt owner death during child inference:** P6B-T34 checks that the child remains under the parent BenchmarkSession through exit/evidence persistence and that cancellation/recovery targets PID plus creation identity. It does not explicitly inject sudden parent/coordinator-owner termination while the child remains active. Add a case that proves the durable journal remains a host-wide blocker, the exact surviving child is discovered/contained or safely stopped before restoration, and no orphan inference continues after the owning attempt is abandoned.

The process boundary is architecturally much stronger and the core ARCH-03 correction is accepted at document level. The above are future implementation/acceptance conditions, not executed process tests.

## 6. ARCH-04 — Mutex, ProgramData and P6-A test-contract review

<badge color="warning">PARTIAL — one API-flow detail remains</badge>

### 6.1 What is now correct

The ADR and P6 §3.4.1/.2 specify Windows PowerShell 5.1 / .NET Framework 4.8, distinguish creation from opening, inspect actual owner/DACL, require minimum rights, protect ProgramData, reject reparse/redirection, preserve same-thread ownership, and treat AbandonedMutexException as acquired ownership requiring journal inspection rather than a clean/free state.

QC independently checked the named Microsoft API behavior:
- The .NET Framework 4.8 `Mutex(Boolean, String, Boolean, MutexSecurity)` overload exists.
- Security supplied to that constructor is applied when a new named Mutex is created and ignored if the object already exists.
- If an already-existing Mutex has access-control security and the caller lacks `MutexRights.FullControl`, that constructor can throw `UnauthorizedAccessException`; the API directs callers to `OpenExisting` for existing objects with only required rights.
- `Mutex.OpenExisting(String, MutexRights)` supports desired access rights.
- `GetAccessControl()` requires `MutexRights.ReadPermissions` and returns the mutex security information for Access, Owner and Group.
- Mutex ownership is thread-affine; an abandoned mutex raises AbandonedMutexException in the next thread that acquires it.

Official Microsoft documentation:
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.-ctor?view=netframework-4.8
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.openexisting?view=netframework-4.8.1
- https://learn.microsoft.com/en-us/dotnet/api/system.threading.mutex.getaccesscontrol?view=netframework-4.8
- https://learn.microsoft.com/en-us/dotnet/standard/threading/mutexes

### 6.2 Remaining creation/open flow gap

The document correctly states that a supplied MutexSecurity descriptor is ignored for an existing object and that existing objects must be opened with limited rights. However, it does not spell out the exact transition when a contender calls the security constructor against an already-existing secured Mutex and receives `UnauthorizedAccessException` because it lacks `FullControl`.

The current text says contenders that encounter an existing name must verify its actual descriptor, but does not explicitly specify:
- which exception/path determines that the object already exists;
- whether that specific constructor UnauthorizedAccessException triggers `OpenExisting(name, Synchronize | Modify | ReadPermissions)`;
- how the opener distinguishes a safe limited-rights open from access denial caused by an unsafe or foreign object;
- that a failed limited-rights open, failed permission read or descriptor mismatch remains fail-closed without a broader-rights retry.

**Required refinement:** define one deterministic create/open algorithm. A viable shape is try `OpenExisting` first; only on the documented missing-object result attempt the secured create constructor; if a concurrent creator wins and the constructor reports the existing-secured-object access case, reopen with the minimum rights and verify the actual owner/DACL; any access-denied or inspection uncertainty is Blocked. Do not repair the ACL during ordinary admission. Engineering may choose another equally rigorous flow, but must document its exception branches.

P6A-T26 should explicitly inject this exact .NET Framework race/exception branch and prove the contender reopens with minimum rights, reads the actual ACL and rejects hostile/mismatched DACL without acquiring a lease or writing policy.

### 6.3 P6-A test coverage

QC verified 30 unique tests, P6A-T01 through P6A-T30. The package covers:
- root/process/session contention, SID denial and PID-reuse discrimination;
- abandoned Mutex, journal loss/corruption and flush/readback failures;
- lock-before-baseline and journal-before-write ordering;
- independent AC/DC application and restoration, scheme changes and partial failures;
- external actor conflicts/races and unresolved blockers;
- interactive-versus-benchmark serialization and no-power-write ordinary operation;
- first provisioning, concurrent create/open, pre-existing compatible/hostile DACL, ProgramData/reparse protections, thread identity and abandoned recovery.

Two test details should be made more explicit:
- P6A-T26 as described above must cover the constructor's existing-object `UnauthorizedAccessException` transition, not only the abstract fact that contenders open an existing name.
- P6A-T25 refers to a pre-enrolled owner SID, while §3.4.1 requires a protected enrollment record for the owner SID and approved principal set. Specify where that record lives and either verify it is protected by the same validated ProgramData policy or add a tamper/unauthorized-write test before mutex creation.

The Mutex design is technically plausible for the stated framework. This is a specification gap, not a claim that the Windows API approach is impossible. None of these tests has been executed on the target.

## 7. ARCH-05 — Open WebUI and supported direct-chat boundary

<badge>PASS as a conditional architecture safeguard; hard acceptance gate remains open</badge>

The route inventory §10.4/§11.4, ADR §4.3/§14.4 and P6B-AC-01 consistently state:
- Open WebUI direct-runtime generation is unsupported/unavailable as a protected LocalAI route until its actual generation requests are proven to pass HGC, or its unsupported direct path is effectively prevented in the supported product configuration and QC verifies prevention.
- A launcher wrapper, startup health check, port check or pre-check is not proof of per-request admission.
- The LocalAI AI Assistant direct single-model chat remains first-class and uses common HGC `InteractiveRequest` admission.
- Ordinary interactive generation does not write benchmark processor settings and is rejected while BenchmarkSession/unresolved recovery owns the host lane.

This is the correct product-facing boundary. The documents do not claim that the external Open WebUI transport is currently mediated, and they do not present it as Ready/supported. The real request-boundary proof or verified prevention remains a future hard P6-B gate.

**P6B-T19 is under-specified as a test contract.** “Open WebUI/direct runtime request path cannot bypass HGC” needs two explicit alternative oracles:
1. If a supported Open WebUI integration is selected, each completion request is observed at the actual transport boundary with InteractiveRequest admission; during benchmark/unresolved state it is rejected before dispatch, with no processor-policy write during ordinary operation.
2. If Open WebUI direct-runtime remains unsupported, the supported product configuration demonstrably prevents that route from reaching the direct runtime endpoint; independently verify that the supported LocalAI AI Assistant direct-chat alternative still dispatches only through HGC.

Do not use a launcher-only test or a documentation-status assertion as the T19 pass condition.

## 8. ARCH-06 — Qwen35Inference action map

<badge>PASS at pinned source revision</badge>

Route Inventory §10.4 now explicitly says the Qwen35Inference menu/action-to-argument classification is complete and the earlier gap is closed. §10.5 retains the complete 25-action map. The remaining limitations are correctly confined to Open WebUI's external request boundary, arbitrary/uncollected external scripts and the limits of static pattern scanning. No stale Qwen-map completion claim remains in §10.4.

QC did not broaden the source scan or claim target/runtime coverage.

## 9. Complete P6 test-contract inventory assessment

### 9.1 P6-A — 30 unique test contracts

| Range | Scope assessed |
|---|---|
| P6A-T01–T07 | Same-root, cross-root, process/session contention, foreign SID, PID reuse and abandoned owner. |
| P6A-T08–T10 | Missing/corrupt journal, durable journal failure and lock-before-baseline ordering. |
| P6A-T11–T18 | Independent AC/DC apply/restore, single-side external conflict, partial write/readback failures, scheme change and crash points. |
| P6A-T19–T20 | External power utility modification and race in comparison/write window. |
| P6A-T21–T24 | Unresolved-state blocking, ordinary interactive serialization without power writes, benchmark exclusion of chat/RPG, cancellation/exception cleanup. |
| P6A-T25–T30 | Pre-enrollment/new ACL, create/open race, compatible/hostile existing ACL, ProgramData/reparse protection, owner thread and abandoned ownership. |

**Assessment:** Broad coverage of P6-A's stated transaction and serialization invariants. Supplement T26 with the specific framework constructor exception/open-existing path; specify protected owner-enrollment record integrity under T25/T29. P6-A still requires real future P6 execution and independent evidence.

### 9.2 P6-B — 34 unique test contracts

| Range | Scope assessed |
|---|---|
| P6B-T01–T06 | Standalone queue, legacy campaign, Qwen campaign, nested Kestrel/PipelineRunner and CampaignOnly wrapper routes. |
| P6B-T07–T10 | TaskScale, Sequential RPG Drift, combined qualification units and Refusal Calibration. |
| P6B-T11–T13 | Qwen4 RUN/RESUME and one-token chat-completion probe. |
| P6B-T14–T15 | Qwen35Inference smoke/process benchmarks and all ExecutionCampaign manifest phases/resume handlers. |
| P6B-T16–T18 | Cancellation, new AttemptId on retries/resume, unresolved P6-A journal blocks BR/IR routes. |
| P6B-T19–T22 | Open WebUI no-bypass, ordinary direct chat, workflow-stage admission and ordinary RPG isolation. |
| P6B-T23–T29 | Zero-generation fixtures/plan creation, hash mismatch, actual HTTP transport spy, finish/truncation validation, append-only attempts and no-generation Qwen actions. |
| P6B-T30–T34 | GT-08/GT-09 positive/negative process dispatch, process evidence and lifecycle ownership. |

**Assessment:** Strong source-route coverage and clear separation of HTTP dispatch from OS process start. The remaining omissions/weak oracles are:

1. **No explicit Busy/request-identity tests.** None of P6B-T01–T34 tests the PM05 request contract: exact unsent prompt retained; same RequestId across an explicit retry; unique AdmissionAttemptId for each Busy attempt; no DispatchId on Busy; same RequestId/payload duplicate suppression; changed payload receives a new request identity; OutcomeUnknown reconciles the same DispatchId without blind resend; and explicit retry is permitted only when evidence proves no handoff. Add a dedicated test group (or extend T20/T26) with counters at the actual transport boundary.
2. **T19 direct-runtime alternatives need explicit oracles**, as detailed in §7.
3. **T31/T33 should enumerate every typed process-spec negative**, including owner/thread/lease invalidity, recovery-blocked state, working-directory and environment identity mismatch, not only the shorter list currently named in T31.
4. **T34 needs abrupt owner-process termination while a child process is active.** Verify exact child discovery/containment and that policy restoration/new generation cannot proceed until the child is safely stopped or completed and evidence is reconciled.
5. **Factory ownership should be tested.** The production process factory must not be supplied by a route caller capable of bypassing HGC. The test seam must be injected internally and observed at the same boundary as `Process.Start`.

P6-B test contracts remain proposed tests. No execution occurred.

## 10. PM-flagged documentation-coherence checks

### 10.1 Engineering rolling slate §16.7 — confirmed placeholder, but self-blob replacement is self-referential

**Confirmed:** The row for `ENGINEERING_ROLLING_SLATE.md` still says: “This correction-cycle commit; verify live blob after commit.” The exact pinned current blob is `b540b1d8068e30574da5547b438e1447379f2384`, confirmed by fetching the file at the pinned PR head.

There is a technical issue with the requested literal correction: the row is inside the file whose blob SHA it would contain. Embedding the file's own current blob SHA changes its content and therefore produces a different blob SHA. It cannot be a stable self-identity. QC therefore does **not** recommend inserting `b540b1...` into the same file as its own current blob identity.

**Minimal safe correction:** replace the placeholder with a non-self-referential statement such as: “Self blob identity is resolved from the containing Git tree; the exact blob SHA is recorded externally by the PR/OM revision pin.” Keep the actual `b540b1...` identity in PR #18/OM/PM tracking records (where it already exists). This resolves the unresolved placeholder without publishing a false self-hash. PM may choose another external, non-self-referential artifact index.

### 10.2 Engineering rolling slate §16.8 — confirmed stale pending language

**Confirmed:** §16.8 still says Engineering “must publish” exact branch/head/base/blob identities and OM “then pins” and dispatches the reviews. This is no longer pending: the five blobs were published, PM re-fetched and verified them, OM pinned the exact head/base, and OM-ORD-004/005 have been dispatched.

**Minimal correction:** state that Engineering submission, publication and OM review pin/dispatch are complete at the pinned PR #18 revision; Design/QC delta reports remain outstanding; PM final architecture acceptance is pending. Retain the no-implementation/no-test/PR-draft stop conditions.

### 10.3 P6 specification section order — confirmed

**Confirmed:** the P6 document has `## 11. PM Decision 2026-12-28-05` before `## 10. Generation-transport call-site integration baseline`.

**Minimal correction:** move the complete §10 block before §11. Preserve the existing section numbers, text, requirements and cross-references; no substantive change is needed.

## 11. Consolidated correction / acceptance matrix

| Item | QC status | Owner / next action |
|---|---|---|
| ARCH-01 | Pass | Engineering correction accepted at exact pinned source level; preserve canonical set. |
| ARCH-02 | Pass | Engineering correction accepted at exact pinned source level. |
| ARCH-03 | Pass with future conditions | Engineering clarify internal process-factory ownership, complete all negative classes and child-owner crash recovery test contract. |
| ARCH-04 | Partial | Engineering specify .NET constructor UnauthorizedAccess → limited-rights OpenExisting flow; make T26 test it; protect/test owner enrollment record. |
| ARCH-05 | Conditional pass; future gate open | Engineering/PM retain explicit unsupported status; Design preserves AI Assistant direct chat; future QC proves actual HGC mediation or effective prevention. Strengthen T19 oracle. |
| ARCH-06 | Pass | No further Qwen action-map correction. |
| P6-A 30-test inventory | Present, broad, not executed | Engineering add T26 API branch and enrollment integrity. Future QC execution required after separate authorization. |
| P6-B 34-test inventory | Present, broad, not executed | Engineering add Busy/request identity, fuller T19/T31/T33 and child-owner crash cases; clarify factory ownership. |
| Slate §16.7 | Confirmed placeholder; self-hash literal is not viable | Engineering replace with non-self-referential resolution note; maintain exact SHA externally. |
| Slate §16.8 | Confirmed stale | Engineering update completed handoff / pending review state. |
| P6 §10/§11 | Confirmed ordering defect | Engineering reorder section blocks only. |

## 12. Scope, independence and non-actions

QC reviewed the exact five pinned files and the controlling PM Decision 05. QC did not rely on Engineering's completion report or PM's structural intake checks as a substitute for the independent parse/API review. The new test counts and test IDs were independently parsed.

QC did not:
- edit Engineering's five artifacts or the accepted Design v0.1 artifact;
- execute P6-A/P6-B tests or create a test harness;
- access or change Windows power settings;
- start a process, model or runtime; issue an API request, inference, qualification or benchmark;
- change the Prepared 72-job campaign, RAG corpus/index or `E:\\RAG`;
- modify the target/workstation;
- merge/release PR #18 or authorize Executioner work.

PR #18's exact reviewed head was `be212e8d5d3183755f76da70a6f77037dbafb50c`. These findings do not automatically transfer if it moves. A new head/base/file set requires a new PM/OM pin and a separate delta review.

**QC conclusion:** The corrected crosswalk and roadmap, Qwen route inventory and primary GT-08/GT-09 process boundary now satisfy the specific ARCH-01/02/03/06 corrections at source-document level. The Open WebUI policy is correctly conservative but awaits real-boundary proof. The P6 packages are materially stronger, yet their future test contracts still need the additional request-lifecycle, create/open exception, child-owner-crash and explicit route-prevention cases before they can serve as complete acceptance suites. The remaining §16.7/§16.8 and heading-order issues are confirmed documentation defects, with the §16.7 self-identity handled non-self-referentially.
