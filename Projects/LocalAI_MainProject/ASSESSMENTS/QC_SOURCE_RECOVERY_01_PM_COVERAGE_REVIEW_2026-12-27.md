# PM coverage review — QC Source Recovery 01 (2026-12-27)

**Disposition: QC Source Recovery 01 is a strong, useful source-lineage package. It is not yet a complete consolidated QC assessment. Design may begin a bounded discovery phase now, while QC closes the specific evidence gaps below.**

**Review boundary:** PM reviewed the QC handoff, its 241-row compact source inventory, the QC branch tree, and the referenced repository source. The original workstation files and original collector archive were not independently re-read by PM. Target facts below remain QC-reported unless explicitly labelled repository-verified.

## 1. QC source package reviewed

QC branch: `qc-source-inventory-2026-12-27`  
Branch head at review: `ba8ef79851d81f71f87ef88b44eb02521e4a5e9c`.

The QC folder contains:
- `QC/SourceRecovery01/QC_SOURCE_RECOVERY_01_HANDOFF.md` — blob `5f0eaa88dc346047124e6d5908cf10ad15e0e1a3`.
- `QC/SourceRecovery01/source_inventory.csv` — blob `fe24f0e9ad32e3aa9856350440b9443d3f3e6f11`.

The inventory has 241 selected records: 179 backup files, 52 current Config files and 10 current Launcher module files. QC states it examined 478 backup candidates. This is intentionally targeted and excludes logs/raw benchmark outputs, model weights, runtime executables, RAG data, credentials and unrelated workspace content. It is not a complete `C:\\LocalAI` inventory and unlisted files must not be treated as absent.

No consolidated master QC defect register or full QC findings report was present in the inspected QC folder at this branch head. The archive-intake report and this source-recovery handoff are complementary evidence packages, not a single closed QC assessment.

## 2. Important corrections to the earlier PM/archive interpretation

### 2.1 TaskScale and SequentialDrift scene identity

QC recovered both requested earlier and later scene files for TaskScale and SequentialDrift. QC reports the parsed JSON structures are identical and that the raw SHA-256 differences result from LF versus CRLF line endings, not different scene content.

This corrects the earlier PM wording that implied semantic scene changes between those attempts. Preserve both raw byte hashes as provenance, but do not classify these specific pairs as different benchmark content versions solely because of line endings. Comparisons should use a documented canonical representation or parsed-JSON/rubric identity while retaining the original raw hashes.

The broader design requirement remains: every benchmark result must bind to an immutable scene and rubric identity. Canonicalization must be deterministic and must not erase the original raw-byte provenance.

### 2.2 Phi preset labels

QC recovered the exact Phi generation profile. It explicitly defines four conceptual preset labels with the same `temperature=0.0` setting and says the intended behavioural difference is expressed through task/stage prompts, not four separate sampler recipes.

This means the identical recorded settings are intentional in this profile; the archive evidence does not establish a runner defect applying four intended sampler variants incorrectly. These four labels must not be described or counted as four sampler-condition experiments. They may represent prompt/role conditions only where the relevant prompt differences are independently identified and matched.

### 2.3 Campaign Center installed-source mismatch

QC reports the exact target-local caller/callee pair:
- Installed `BenchmarkCampaigns/run.ps1`, SHA-256 `8542774611a71f8ff8957b3f171f543fce9c2d01ff89a504cbe4c60fce3d38f0`, invokes PipelineRunner with `-OpenBenchmarkCampaign`.
- Installed `PipelineRunner/run.ps1`, SHA-256 `60b554cc85080cf876bf7e2a221b0f218400e72af85710d08bdeaf7b512ba8d3`, does not declare that parameter and instead exposes `-CampaignOnly`.

This is a concrete installed caller/callee interface mismatch consistent with the reported parameter exception. Repository copies inspected earlier are not the same byte-identified pair as these installed target files. Treat this as an installation/source-lineage mismatch until the exact coherent package pair is identified. It does not prove that the current repository PR source pair has the same defect, and this handoff does not authorize a patch.

## 3. New binding owner requirement: universal temporary processor ceiling

QC records the user's requirement that **every benchmark execution path in the next release must enforce a temporary 80% Windows maximum processor-performance ceiling**. This is the Windows AC/DC maximum processor-performance setting, not CPU utilization or a wattage/TDP cap, and is a resource/thermal safeguard rather than a semantic-quality variable.

The policy must be enforced centrally at a shared execution boundary. It must not be left to optional menu checkboxes or each menu author remembering to call a helper. QC identifies legacy inconsistency: some StandaloneBenchmarks paths apply no ceiling or a user-selected value, the nightly path applies 80%, ExecutionCampaign reads 80% from its manifest, BenchmarkCampaigns has no independent handling, and TaskScaleDrift does not itself alter the power plan.

Minimum policy behaviours in the QC handoff are appropriate design constraints:
- Read active power-scheme identity and exact original AC/DC values.
- Apply 80% or preserve any stricter existing cap; never relax a stricter cap.
- Persist a recovery journal before changing settings.
- Read back and verify application.
- Restore and verify exact original AC/DC values on success and failure.
- Preserve safe recovery information after abnormal exit.
- Do not overwrite settings changed externally after LocalAI's application.
- Fail closed when a previous transaction cannot be safely recovered.
- Record requested/applied values and restoration outcome with run metadata.

The referenced helper `TemporaryProcessorCeiling.ps1` received static source review and includes journaling, locking, readback and restore safeguards. It calls `Write-LocalAIJsonAtomically`; the actual source/load/reachability of that dependency must be proven in every future execution host. The helper has not passed target Windows runtime validation through this QC package. The requirement is binding; the helper is not yet an accepted universal implementation.

## 4. Coverage assessment — what QC has and has not established

| Area | Current assessment |
|---|---|
| Exact earlier/later TaskScale and SequentialDrift files | Recovered. QC's line-ending explanation corrects the earlier semantic-version inference. |
| Phi generation profile | Recovered. Four same-temperature labels are intentional conceptual/prompt modes, not sampler variants. |
| Installed Campaign Center call interface | Specific target-local mismatch identified with exact SHA-256 values. |
| Historical source candidates | 179 selected backups inventoried; version selection and package coherence still require controlled reconciliation. |
| Current configuration | 52 selected Config files inventoried, including current benchmark/pipeline/profile sources. |
| Current menu/launcher entry points | Incomplete for design: the 10 current Launcher entries cover five module manifest/runner pairs. The inventory does not include the top-level launcher/dispatcher or current Qwen35Inference menu/runner. Do not infer those files are absent from the workstation; they were outside this selected inventory. |
| Processor ceiling policy | Owner requirement is explicit and well specified at policy level; universal integration and runtime recovery remain unverified. |
| Historical benchmark results | Covered by the separate archive-intake report, not closed by Source Recovery 01. The compact source inventory deliberately excludes raw run outputs and logs. |
| Execution Campaign state mismatch/recovery | Still unresolved. No exact old/current state-manifest pair or accepted migration/recovery behaviour is established here. Preserve state; no reset/overwrite/bypass. |
| Qwen3.6 menu discoverability and Qwen4 preparation | Still unresolved. The current Qwen35Inference target menu source was not recovered in this inventory. |
| GitHub uploader SSL failure | Still unresolved; separate transport/tooling investigation. |
| Thermal outcomes | Cooldown observations remain user-reported. The benchmark archive harness does not measure CPU temperature or GPU VRAM; Source Recovery 01 is not target thermal validation. |
| Privacy/public staging | Raw prompts, outputs, paths, process/runtime details and private RPG continuity remain private. The source inventory is not a publication clearance. |

## 5. Is Design ready to be brought in?

**Yes — for discovery and workflow design, not for freezing a final implementation-ready specification.** QC has provided enough real evidence to stop designing around guesses. The remaining gaps are specific and can be closed alongside early design discovery, without moving implementation ahead of the agreed sequence.

Design should first produce:
1. A current-state inventory of user goals, benchmark entry modes and observed pain points, clearly separating target-confirmed routes from repository-only routes.
2. An information architecture and user journeys for single-module runs, multi-stage single-model pipelines, stage-specific heterogeneous pipelines, campaign generation, queue review, run history, checkpoint/resume and diagnostics.
3. Explicit distinctions between scene, condition/settings combination, cell/job, repetition, attempt, stage and dispatched generation.
4. Preflight and run-review representations that show each stage's role, resolved model/profile, effective generation settings, runtime/context/output budget, handoff contract, model switches, and failure/truncation state.
5. A central safety-policy interaction that communicates the mandatory processor ceiling and restoration/recovery status without making it an optional per-menu preference.
6. Local-first/offline operation, visible progress and logs, resumable state, privacy boundaries and the user's preference for safe, understandable launcher workflows.
7. A clickable or otherwise reviewable prototype and a design rationale, with unresolved source/behaviour assumptions visibly marked.

Design must not:
- choose or promote benchmark definitions, settings, model capabilities or semantic rubrics on its own;
- authorize menu deletion, state migration, new runtime preparation or target execution;
- treat a proposed screen as proof that the underlying operation exists;
- hand Engineering an implementation-ready architecture until the missing target menu/launcher/state evidence and cross-functional review are complete.

## 6. Targeted QC follow-up to run alongside Design discovery

QC should keep ownership of the master defect/evidence register and close a small, specific evidence delta:

1. Recover the exact current top-level launcher/dispatcher/module-discovery sources and the current Qwen35Inference `module.json`, runner and associated lifecycle adapter. Record target path, bytes and SHA-256; reconcile them to the 25-option menu observation.
2. Recover the exact existing Execution Campaign state, its recorded schema/CampaignId/ManifestSHA256, current manifest identity, related backups and run/job references. Document recovery choices without modifying state.
3. Identify the exact source path that defines `Write-LocalAIJsonAtomically` and prove how it is loaded in every intended benchmark execution host. Static helper review alone is insufficient.
4. Consolidate the archive-intake run reconciliation and Source Recovery 01 findings into one master QC register, keeping all run evidence private and preserving the distinction between source defects, target packaging/source drift, benchmark-method limitations, UX discovery, runtime qualification and transport issues.
5. Keep the uploader SSL investigation separately tracked with exact exception, URL/host, uploader build and transport path when available.

No broad second workstation scan is requested. Collect only these missing paths/state identities and the evidence needed to close the open findings. Do not modify target files or run inference/benchmarks as part of this read-only follow-up.

## 7. Recommended handoff sequence

1. **Hire/onboard UI/Design now** for bounded discovery and workflow design using the existing assessment, archive-intake report and QC Source Recovery 01 handoff.
2. **QC continues in parallel only on the targeted evidence delta above** and remains owner of the consolidated buglist/evidence register.
3. Design's draft workflows are checked against the recovered target entrypoints, state/recovery constraints and the universal processor-ceiling requirement before they are frozen.
4. **Engineering is consulted after UI/Design**, using the QC master register and reviewed design artifacts to define technical contracts and bounded implementation slices.
5. PM retains scope, priority, authorization and acceptance. No implementation, target operation, state migration, runtime/model preparation, queue release, benchmark execution, preset/capability promotion or merge is authorized by this coverage review.

**Conclusion:** Do not delay Design until every old defect is fixed. Do not call QC complete yet either. The right route is Design discovery now, QC's narrow evidence close-out in parallel, then Engineering after the design and QC evidence are reconciled.
