# PM Continuity Reconstruction — Role Ownership, Context and Handoff Discipline

**Record type:** PM-owned continuity and operating-practice note  
**Recorded:** 2026-12-28  
**Repository:** `ianbencher-hash/localai`  
**Status:** Historical reconstruction and prospective PM control guidance. This note is not a numbered PM architecture decision and does not amend PM14–PM21.

## 1. Purpose and reconstruction basis

This note preserves the context supplied by the user after a sequence of PM continuity responses began to drift. The supplied excerpts cover the transition from the OM-ORD-023-R1/QC-007 work through PM Decisions 17–21, including the point at which PM incorrectly treated the absence of a departmental order as the absence of active PM work.

This is a reconstruction, not a verbatim transcript of every intervening conversation. The user-provided excerpts are combined with the corresponding Issue #5 authority, dispatch, receipt and report records. Where a distinction matters, the GitHub record remains the controlling project evidence.

The purpose is to prevent recurrence of the specific role and workflow errors below while preserving the actual technical decisions and their provenance.

## 2. Central correction: departmental inactivity is not PM inactivity

The central operating distinction is:

> **“No department order is active” does not mean “PM has no active responsibility.”**

A department may be stopped after delivering its report while PM has an active obligation to assess the report, reconcile findings, create a PM-owned decision or revision, and determine the next independent gate.

PM must track these as separate states:

- **Department status:** whether Engineering, Design, QC or OM has an active assignment, and whether it has stopped after delivery.
- **PM ownership:** the next PM deliverable or decision that remains active under existing authority.
- **User/controller boundary:** whether a genuine decision is reserved for the user because it exceeds PM's delegated authority or the departments cannot produce an acceptable solution.
- **Project authorization boundary:** what the current PM decision permits or prohibits. A PM-owned documentary task does not imply implementation, target operations, release or Executioner authority.

In the drift being corrected, PM19 explicitly stated that no OM or Engineering order had been issued. That correctly described the department state, but it did not cancel the PM-owned next deliverable: prepare the controlled architecture revision integrating PM19. Treating the absence of an OM order as “no work underway” erased PM's responsibility and caused unnecessary inactivity.

The user had already delegated PM authority to coordinate the project, issue appropriate bounded assignments and create PM documents. PM should therefore execute the next task that is already within that authority. It should not ask the user to relay an instruction to OM or to re-authorize an ordinary PM action that the user has already delegated. The user retains final control when a proposed solution is unacceptable or a real controller-level decision is required.

## 3. Reconstructed timeline and the meaning of each transition

### 3.1 OM-ORD-023-R1, renewed QC-007 review

The earlier dispatch had a stale continuity-reference problem. OM-ORD-023-R1 (Issue #5 comment [8143761580](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143761580)) corrected the PR #9, PM_STATE and Continuity Index pins. The corrected dispatch did not itself constitute a successful QC receipt: QC still had to independently re-fetch the complete source set.

QC's renewed receipt passed at [8143850628](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143850628), and QC-ENG-ARCH-007 returned PARTIAL at [8143885621](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143885621). The receipt and the substantive report were separate gates.

### 3.2 PM Decision 17: PM assessed QC-007 and dispatched bounded departmental work

PM accepted QC-007 as PARTIAL in [PM Decision 17, comment 8143985035](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8143985035). It identified the remaining documentary work and issued two distinct assignments:

- OM-ORD-024 to Engineering: [8144036790](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144036790).
- OM-ORD-025 to Design: [8144044563](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144044563).

The departments were to work independently, report directly to PM and stop after submission. Engineering's report was PARTIAL ([receipt 8144213443](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144213443), [report 8144442700](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144442700)); Design's report was COMPLETE ([receipt 8144180062](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144180062), [report 8144200145](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144200145)).

Once those reports arrived, the next action was PM reconciliation. Sending the user back to OM, or treating the completed departmental assignments as the end of all project work, would have been a role error. OM was not a mandatory relay between PM and the next department.

### 3.3 PM Decision 18: direct PM reconciliation

PM reconciled the Engineering and Design reports in [PM Decision 18, comment 8144576273](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144576273), with exact PM-owned assessment commit `1a8e008f6b81413f3fa09e6193918f2dc5dc964c` and blob `dd2fc42ae43e113c77d1edc2c1ffadc2549afa69`.

The PM decision selected the no-independent-supervisor first-RC design, adopted the five resource-state categories, adopted the Broker-owned ProcessFactory proposal and adopted Design's scoring aggregation correction. It kept final architecture acceptance withheld and explicitly left further QC to a separate PM decision.

PM18 was a proposal, not an implementation or target result. Its completion did not automatically close the remaining architecture gates.

### 3.4 QC-008 and PM Decision 19: direct independent review, then PM disposition

The useful next gate was independent QC review of PM18. PM had to dispatch QC directly; there was no reason to send the user back to OM. QC-ENG-ARCH-008 was dispatched at [8144836032](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144836032), followed by the PM post-dispatch pin audit [8144860795](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144860795). QC's exact-pin receipt passed at [8144920683](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8144920683); the substantive report was PARTIAL at [8145104792](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145104792).

PM then issued [PM Decision 19, comment 8145233225](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145233225). It accepted the QC findings and made the next policy decisions: creation-time Job association was required instead of create-then-assign; the in-flight `CreateProcessW` interruption remained explicitly unknown; and unplanned session loss remained fail-closed without automatic termination, purge, retry or resource reuse. PM19's next deliverable was a PM-owned documentary revision.

This sequence illustrates the intended loop: PM defines the question and authority, QC independently assesses the pinned source, QC reports directly to PM, and PM disposes of the findings. QC's PARTIAL status is neither a veto over PM's role nor final architecture acceptance.

### 3.5 PM Decision 20, QC-009 receipt stop and corrected reissue

PM20 completed the PM19 documentary follow-through in PR #20 and separately authorized QC-ENG-ARCH-009. The decision is [comment 8145711098](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145711098); the initial dispatch is [8145723928](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145723928).

QC correctly stopped before substantive assessment at [receipt 8145881880](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8145881880). PR #20's primary source pins were sound, but the dispatch also required a preserved PR #9/PM_STATE continuity snapshot that had moved. QC was right to enforce the explicit hard-stop rule.

The stop applied to **QC's substantive review under that dispatch**. It did not transfer PM ownership to QC, erase PM's active responsibility, or require the user to repair the dispatch. PM's responsibility was to decide whether to re-pin the mutable continuity reference or withdraw that unnecessary exact-pin requirement and reissue the order.

PM chose the latter in QC-ENG-ARCH-009-R1, [comment 8146023389](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146023389). It preserved the exact technical source gate while withdrawing PR #9/PM_STATE from the mandatory exact-pin set because those are mutable continuity/navigation records, not technical dependencies of PR #20. QC then passed the renewed receipt at [8146087681](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146087681) and submitted a PARTIAL report at [8146218633](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146218633).

The correct lesson is not to weaken an explicit QC gate. It is to stop narrowly, identify which pin is a true technical dependency, and have PM explicitly correct and reissue the authority before substantive review resumes.

### 3.6 PM Decision 21: QC-009 disposition and current PM-owned task

PM accepted QC-ENG-ARCH-009 as PARTIAL in [PM Decision 21, comment 8146343272](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146343272), with no outright FAIL. It accepted the documentary PASS areas only at proposal level, retained final first-RC architecture acceptance as WITHHELD, and adopted findings F1–F4 for controlled documentary follow-through.

PM21's next action is a **PM-owned documentary revision of exactly three dependent documents**, in a separate draft PR stacked on the exact PR #20 head. Those are the P6 specification, ADR and Engineering Rolling Slate. PR #20 remains unchanged. A new QC follow-up requires a separate PM decision and fresh exact-pin receipt after the new revision is complete.

At the time this continuity note was created, live PR metadata was independently re-fetched:
- PR #20 remained open/draft/unmerged at head `7a9894bbb47e8be62bbd84721971c38ac398b6c4`, based on PR #18 head `e77ed09c41971d3208715ead26d22c0dda7e1eba`.
- PR #18 remained open/draft/unmerged at `e77ed09c41971d3208715ead26d22c0dda7e1eba`.
- PR #9 was open/draft/unmerged at head `2f41022a1e98186010f4bfdcd2ac6ce30532e213`. Its PM_STATE snapshot blob was `3563bf1373bbcced8d80fcdf0f6e73c329d655e1` and still described the PM20/QC-009-R1 stage, so it was stale relative to PM21. This is another reason to treat PM_STATE as mutable continuity material rather than silently assuming it is the latest authority. Issue #5 and the numbered PM decisions control.

## 4. User-originated context that must survive handoffs

The user explicitly supplied system-stability priorities as design input. The principle is that **system stability outranks preservation of warm model residency**.

The associated distinctions are important:

- Stable, observable passive RAM/VRAM residency may remain until a controlled reboot; its persistence alone is not a reason to purge or terminate.
- Passive residency does not prove workload completion, ownership reconciliation, resource reusability or `InteractiveReady`.
- Active orphan/work, unknown or unstable state, and exited-but-resource-state-unknown must remain distinguishable.
- Missing identity or lifecycle evidence must not be replaced with a guessed process-name/PID kill, automatic purge, assumed restart success or inferred resource return.

This is a user-originated requirement, not target-machine evidence. PM20 identifies the original user input at Issue #5 comment [8142529308](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8142529308).

More generally, the user's contributions may include system-level workarounds or constraints even when they are not expressed as implementation detail. When a genuine blocker remains unresolved after reasonable analysis, PM should identify the exact blocker and the kind of insight that could help. Do not ask the user to repeat information already supplied, and do not turn the user's willingness to contribute ideas into a requirement that they solve departmental technical problems.

## 5. PM operating controls to prevent recurrence

1. **Keep ownership states separate.** Every status note must distinguish PM's active next deliverable from whether a department currently has an order. Use explicit labels such as `PM ACTIVE`, `QC ACTIVE`, `Engineering STOPPED`, `Design STOPPED`; do not collapse them into “nothing open” or “waiting” when PM still owns the next action.

2. **Execute delegated PM work.** When the next action is within existing PM authority, do it. Do not ask the user to authorize again, route it through OM by habit, or announce that the project is waiting for a decision that the PM is empowered to make. Escalate only a genuine controller-level choice, an unacceptable departmental result or a blocker outside the mandate.

3. **Use OM for its actual role, not as a ceremonial relay.** OM is appropriate when formal registration/dispatch workflow is required. It is not automatically an intermediary for PM-to-QC review, PM reconciliation, or every transition between departments. Respect the actual order and reporting line.

4. **Make each departmental assignment bounded.** State recipient, authority, exact source pins, requested deliverable, stop condition and reporting line. Departments should report independently to PM when that is the order. Once a department has delivered and stopped, PM takes responsibility for synthesis and disposition.

5. **Preserve QC independence and exact-pin discipline.** QC must independently re-fetch its authority and source set. An exact-pin mismatch is a hard stop before substantive review when the dispatch says so. PM must correct/reissue the dispatch or explicitly revise the requirement; QC must not be asked to overlook the mismatch. Keep receipt PASS/STOP separate from substantive PASS/PARTIAL/FAIL.

6. **Make PM disposition explicit.** For every report, record what PM accepts, rejects, leaves open and authorizes next. A PARTIAL report requires an informed PM disposition; it is not an instruction to repeat the same assignment or an automatic reason to stop all project work.

7. **Keep evidence classes separate.** A documentary proposal, a QC assessment, an implementation/test result, target/workstation evidence and release acceptance are different things. Never elevate proposed wording into verified runtime behavior, and never allow a successful pin receipt to be mistaken for substantive review.

8. **Treat continuity snapshots as navigation, not hidden authority.** PM_STATE and PR #9 can help reconstruct context, but may move independently. The numbered Issue #5 decision, current dispatch and exact technical artifact pins determine authority. Refresh continuity records through their intended process; do not make a mutable PM snapshot an unnecessary technical dependency.

9. **Keep handoffs compact and actionable.** Option C should state the next action and recipient, controlling authority, report/receipt evidence, exact source/artifact pins, prior review state, deliverable, preserve constraints and any new authorization. Mark non-applicable fields N/A. A handoff must identify the current owner, not merely list old references or repeat a generic “wait” instruction.

10. **Do not confuse user oversight with PM passivity.** The user is the controller and has the final word where a solution is not acceptable. That does not require the user to perform routine PM coordination or manually carry instructions between departments after delegating that authority.

## 6. Current authority and non-effects of this note

- Current controlling PM decision: PM21, Issue #5 comment [8146343272](https://github.com/ianbencher-hash/localai/issues/5#issuecomment-8146343272).
- Current technical review source: PR #20 head `7a9894bbb47e8be62bbd84721971c38ac398b6c4`, based on PR #18 head `e77ed09c41971d3208715ead26d22c0dda7e1eba`.
- The next PM-owned technical deliverable remains the three-file PM21 documentary revision. QC-010 or another QC follow-up is not yet dispatched by PM21.
- This continuity note is separate from that three-file architecture revision. It does not change PR #20, PR #18, PR #9, PM_STATE, PM21's exact scope, prior QC findings, or any technical design contract.
- This note authorizes no implementation, testing, harness/CI work, target/workstation/process/service inspection, runtime/model/power operations, RAG or campaign changes, merge, release or Executioner activity.
- Preserve PM14–PM21, QC-007/008/009, PR #9/#16/#18/#19/#20, model/runtime identities and qualification history, Open WebUI data, `E:\\RAG`, and the prepared 72-job campaign.

**Control statement:** PM remains the active owner of the PM21 documentary follow-through. QC remains independent and is dispatched only by a separate, exact-pinned PM order after that revision is complete. No further user relay through OM is required for PM-owned work.
