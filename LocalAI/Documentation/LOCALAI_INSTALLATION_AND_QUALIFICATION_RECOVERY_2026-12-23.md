# LocalAI Installation & Qualification Recovery Status — 2026-12-23

> Snapshot of the user's live `C:\\LocalAI` workspace as reported on 2026-12-23. This is a recovery handoff, not a release or qualification claim. Distinguish installed state from GitHub source state.

## Current position

The Single-Model Launch Qualification v0.1.0 package was installed and its package/payload checks reported 89 passes. The first installed-integration check then found a PowerShell parse failure in Runtime Manager.

That failure was traced to UTF-8 BOM handling: the installer prepended an integration comment before the original file's BOM, leaving U+FEFF embedded before `[CmdletBinding()]`. The user ran `Repair_Current_Install`; the repair succeeded. The latest read-only diagnostic confirms Runtime Manager now has **zero parser errors and zero detached `else/elseif` commands**.

The follow-up static integrity check was reported successful. This is **not** the dynamic model-launch preflight. No full dynamic preflight or overnight qualification run has passed yet.

## Latest live-install diagnostic

Read-only diagnostic run under Windows PowerShell 5.1.22621.4391. It made no workspace changes and started/stopped/switched no process.

| Installed file | Parser errors | Detached else/elseif | Current finding |
|---|---:|---:|---|
| `Launcher/Modules/RuntimeManager/run.ps1` | 0 | 0 | Clean in this diagnostic |
| `Launcher/Modules/StandaloneBenchmarks/run.ps1` | 0 | 2 | Two duplicate detached `else` commands remain |
| `Launcher/Engine/Benchmarks/NightlyQualification.ps1` | 0 | 0 | Direct `PlanHash` assignment still fails at runtime |

Live-file SHA256 values from that diagnostic:
- RuntimeManager: `de35bf364a1714818661174f34e8b4be4cb6ffb74989c5a664626cf2790ff967`
- StandaloneBenchmarks: `1914a6ddd1c76e7548fc688c857dad4809243903c8079395186d7b5afd40d64d`
- NightlyQualification: `66cdfcb3c8d9805bea0a72a0d31ff90f8f053bbd705ac2ccafe6ffcab1c4d816`

The two AST-detected commands are at StandaloneBenchmarks lines **379** and **411**. Each is a redundant second `else` after an existing validator `if/else` pair:
- line 379: `uncertainty_arrays` (`ordering_limits` / `unknowns`)
- line 411: `player_unknown_arrays` (`player_control` / `global_unknowns`)

Do not merely join these extra clauses to the preceding line. The first `else` at lines 378 and 410 is already the intended failure branch; the second `else` at 379 and 411 is the defective duplicate and should be removed narrowly. PowerShell parser success alone does not detect this defect; retain the AST check.

NightlyQualification line 281 currently uses:
```powershell
foreach($cell in $cellArray){$cell.PlanHash=$hash}
```
The cells are PSCustomObjects without a pre-existing PlanHash property. Create the property explicitly (for example with `Add-Member -NotePropertyName PlanHash -NotePropertyValue $hash`) before it is consumed by queue/evidence code.

An earlier option-9 attempt also failed with an Int32 overflow converting `2492792128`. The suspected source was the untyped `0` in `[Math]::Max(0,$stream.Length-$sampleBytes)`; an explicitly Int64 seek offset was proposed in a separate hotfix. **Whether that offset correction is present in the current installed file has not been established by the latest diagnostic; inspect it before retrying option 9.**

## Benchmark and queue evidence

Phi-4-mini-instruct Q4_K_M was successfully loaded through KoboldCpp (API model ID `koboldcpp/Phi-4-mini-instruct-Q4_K_M`, port 5001) on two attempts. Both returned the same visible 460-token JSON response and then failed in post-generation processing with the PowerShell error that `else` was not recognized as a command. Inference therefore ran; the benchmark job did **not** pass. Treat the output as pending human review. It has the expected four NPC entries and top-level JSON keys, but appears to omit Rin's wristwatch comparison and Ilya's P-3 clock comparison, and it uses a Markdown JSON fence despite the JSON-only instruction. Persistence of the complete raw response into the run record has not been verified.

The latest read-only queue inspection found:
- `StandaloneBenchmarkQueue.json`: 2,675 bytes; SHA256 `277fa87c6c84c02c0dd9d4f25813eb83973d40c57331f2fefe43c24611ed15f4`
- One job, status `Failed`
- `NightlyPlan` absent

Preserve this queue and its failed historical run. Do not clear or overwrite it as part of repair.

The combined Control-Flow + PlanHash repair kit failed its **pre-write** AST safety check after detecting the two remaining detached `else` commands. It did not reach the confirmation prompt or modify the three target files. Runtime Manager was already clean in the subsequent diagnostic; do not rewrite it unnecessarily.

## Repository versus laptop state

At the time of this snapshot, GitHub `main` was at `2cc193f7f52bdc3a37d9fdcb12b3182cafdfcc63` (shared-chat-context commits). The v0.1.0 installed package and the local hotfixes have not been committed as a finalized implementation on `main`. The live installed integration files are therefore newer/different from the corresponding source files on `main`.

The branch `feature/single-model-launch-qualification-v0.17.0` is not an authoritative drop-in replacement: its StandaloneBenchmarks v0.17.0 manifest references launch-qualification dependencies absent from that branch tree. Do not merge or install it as a substitute for the tested v0.1.0 package.

The v0.1.0 package also includes TaskScale Drift v0.1.2 assets/module, v0.1.3 qualification documentation, the exact 100-row run matrix, nightly experiment plan, thermal cooldown gate and profile-selection integration. Their package presence/hash checks are not evidence that TaskScale Drift execution or nightly model qualification has been tested.

## Next actions — do not skip

1. Make a narrow repair: remove only the two redundant validator `else` lines (379 and 411); fix `PlanHash` property creation; verify the Int64 seek expression. Keep the current queue untouched.
2. Run PowerShell parser checks **and** AST detached-command checks on the three installed files. Add a focused validator test covering both affected branches and a synthetic queue-cell PlanHash test.
3. Repeat Phi-4-mini / `BM-KNOW-001` / `P1-Greedy`. Confirm the run JSON/TXT, raw response, schema result and format-compliance result are saved. Human semantic review remains separate.
4. Inspect queue with Workbench option 2; preserve the failed historical job. Then retry option 9 and inspect count, models, exclusions and condition distribution.
5. Continue the accepted qualification sequence: build queue (Phase 4) before the end-to-end launcher test (Phase 3), then dynamic nightly preflight (Phase 5). Do not run option 10 before a valid reviewed plan; do not run option 11 until the full preflight report is reviewed.
6. During dynamic preflight, treat Gemma-4-26B-A4B's first load failure as a hard stop. Do not allow repeated profile attempts for that model.

## Working rule for future chats

Treat this document as the dated recovery snapshot. Before changing code, inspect the current GitHub branch and exact live files. Preserve the distinction between static integrity, successful inference, successful benchmark evidence, semantic correctness, runtime qualification and completion of the full nightly queue. Do not claim a fix or test passed unless its actual output demonstrates that.


---

# Chronological update — later qualification work (2026-12-23)

> This addendum supersedes earlier status statements above wherever later observed results conflict with them. It records the user's subsequent live-workspace results. It does not claim that the full dynamic preflight or overnight benchmark has passed.

## Confirmed repairs and observed outcomes

### RuntimeManager BOM / integration repair

- The installed Launcher/Modules/RuntimeManager/run.ps1 had an integration comment inserted before its original UTF-8 BOM, moving U+FEFF to line 2 immediately before [CmdletBinding()].
- The user ran the targeted current-install repair successfully. It preserved a verified backup and removed the misplaced BOM.
- A subsequent diagnostic reported zero PowerShell parser errors and zero detached else/elseif commands in RuntimeManager.
- Leave RuntimeManager untouched unless a new diagnostic demonstrates a regression.

### Standalone benchmark control-flow / evidence path

- Earlier benchmark attempts loaded Phi-4-mini and completed inference, but post-generation handling failed with PowerShell treating else as an external command.
- A later targeted repair cycle was followed by a successful saved benchmark run. The former post-generation else command failure did not recur in that run.
- Exact current source hashes for the repaired StandaloneBenchmarks validator were not captured in the latest handoff. Treat the functional path as demonstrated by the saved run, but inspect the exact installed source before any further edits.
- The saved run was:
  C:\LocalAI\Logs\Benchmarks\StandaloneModel\20261223_090319_485_42beeee5_Phi-4-mini-instruct_BM-KNOW-001_P1-Greedy.json
- Model: Phi-4-mini-instruct Q4_K_M; API ID koboldcpp/Phi-4-mini-instruct-Q4_K_M; benchmark BM-KNOW-001; preset P1-Greedy.
- Result: inference completed and the run was saved with an integrity/schema warning. Raw format was MarkdownFencedJson; normalized JSON was used for schema validation while the raw-format defect remained recorded. This is not a clean benchmark pass. Semantic review is separate; the visible answer may omit clock-comparison details required by the fixture.

### NightlyQualification PlanHash and model fingerprint path

- The original PlanHash runtime error came from assigning a property that did not exist on queue-cell PSCustomObjects. A later repair added the property before assignment.
- The earlier Int32/Int64 fingerprint overflow (value 2492792128) was also addressed. A prior source comparison found the installed NightlyQualification.ps1 matched the package version containing the Int64 seek correction.
- Subsequent successful queue construction confirms that the builder passed these earlier failure points in the user's live installation. Do not reapply either correction without checking the current file first.

### CandidateIsRepeat and transactional candidate construction

- The queue builder previously accessed CandidateIsRepeat directly on model definitions where the property was absent. Under StrictMode this excluded four model packs and left the plan incorrectly filled with fallback baseline repeats.
- The targeted correction treats an omitted repeat flag as Boolean false, preserves explicit true, and prevents partially constructed model candidates from remaining in the included set after an error.
- Following this correction, option 9 built the intended 100-run queue with all five model packs and no exclusion report.
- The previous invalid queue was cleared/archived before rebuilding. The new option-2 listing was subsequently checked: all 100 JobIDs were unique and different from the prior queue; all 100 were Pending; no attempts had run.

## Current queue — preserve it

Latest successful builder summary:

- Inference runs: **100**
- Models: **5**
- Scenes: **14**
- Unique model/launch profiles: **15**
- Unique model/generation-preset combinations: **19**
- Speculative cells: **40**
- PlanHash: 50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7

Verified model distribution from the subsequent option-2 queue listing:

| Model | Runs | Baseline | Candidate | Speculative |
|---|---:|---:|---:|---:|
| Phi-4-mini-instruct | 20 | 8 | 4 | 8 |
| Nemotron-3-Nano-4B | 20 | 8 | 4 | 8 |
| Gemma-4-26B-A4B | 20 | 8 | 4 | 8 |
| DeepSeek-R1-Distill-Llama-8B-Uncensored | 20 | 8 | 4 | 8 |
| L3-8B-Stheno-v3.2 | 20 | 12 | 0 | 8 |
| **Total** | **100** | **44** | **16** | **40** |

Stheno's candidate is configured as a repeat of its baseline; its 12 baseline assignments are intentional. The queue listing showed 100 unique JobIDs, 100 Pending, and zero attempts.

**Do not clear, rebuild, or execute this queue while repairing PipelineRunner.** It is the first queue whose count, model balance and condition distribution have been verified.

## Current blocker — PipelineRunner preset reconstruction

The end-to-end launcher test reached the generation preset menu but failed at:

C:\LocalAI\Launcher\Modules\PipelineRunner\run.ps1:97

The call site is:

$ preset=Select-Preset -ModelProfile $ctx.Profile

Source inspection of the selected-preset reconstruction found that the newly created $chosen PSCustomObject included Id, Name, Status, Provenance and Parameters, but omitted Description. The menu then directly accessed $p.Description under StrictMode. The Phi generation profile itself contains descriptions; the metadata was lost during reconstruction. Preserve the original Description, Notes and Provenance metadata and the already validated sampler parameters. Both preset-description display locations should also tolerate an absent optional description.

A PipelineRunner metadata-preservation repair was previewed successfully and the user explicitly confirmed APPLY. During the write phase, the repair script failed with:

Exception calling "Replace" with "3" argument(s): "The path has an invalid format."

The repair's error handler restored the original PipelineRunner and verified its original hash. Backup:

C:\LocalAI\Backups\PipelineRunnerPresetMetadataFix_v0.1.0\20261223_154728_025\PipelineRunner_run.ps1.original

**Current state: PipelineRunner is not repaired.** No successful file replacement occurred. Do not rerun that repair blindly. Inspect the repair script's failing three-argument Replace call and its path/argument construction; distinguish .NET File.Replace(source,destination,backup) from String.Replace overloads and ensure all arguments are valid filesystem paths. First verify the installed PipelineRunner hash against the backup/current file, then prepare a corrected, narrowly scoped patch with backup, atomic write and post-write parser/hash verification.

Until PipelineRunner is repaired and tested, the following have not been demonstrated:
- Cancellation at the final LOAD prompt without starting/switching runtime.
- Loading Phi using CONTROL-CTX3072.
- Model-specific generation module option 8 context/tokenizer diagnostics.
- Option 1 single request using the selected Balanced preset and a 32-token cap.
- Correct active runtime profile identity and generation-parameter logging.

## GitHub repository incident and restoration

- An automatic uploader unexpectedly committed a broad preview despite the user's intention to upload only two requested files. Commit: 0036a15ac84cb02ec71261150a6548421e504109.
- A forward restoration commit was created: 2f4f38ff15d44b7de747605d215033ce885d2df5.
- The restored main tree was reported to match the pre-incident tree. The accidental commit remains in public Git history; the restoration changed the current tree, not the historical record.
- No local workspace files were changed by the GitHub restoration.
- The accidental commit contained PipelineRunner source used to diagnose the missing preset metadata. The Phi generation profile was unchanged in that upload and was read from the restored repository.

## Next steps — exact order

1. **Repair the repair tool first:** inspect the failed PipelineRunner patch script and correct its invalid three-argument Replace invocation/path handling. Do not touch the 100-job queue.
2. Verify the current PipelineRunner file has the original hash (the previous repair reported successful rollback) and preserve a fresh backup before applying the corrected patch.
3. Verify parser success, metadata preservation, both safe description-rendering locations, and a focused StrictMode regression test.
4. Repeat the launcher cancellation test, then LOAD Phi with CONTROL-CTX3072.
5. Run model-specific generation option 8, then option 1 with exact input Reply with exactly the single word READY., maximum response tokens 32, selected Balanced preset as the default. Inspect the active runtime identity and parameter log.
6. Only after Phase 3 succeeds, run the previously agreed dynamic nightly preflight (Workbench option 10). Review its complete report before authorizing option 11.
7. Do not start the overnight 100-run queue yet. The user reports that the overnight run has not happened.

## Qualification terminology — do not conflate

- The package/static integrity check passed after the BOM repair.
- Phi inference and benchmark evidence persistence have worked, but that sample retains a raw-format/integrity warning and is not a clean task-quality pass.
- Queue construction and its 100-job distribution are now verified.
- The end-to-end runtime/generation-preset launcher test remains blocked by PipelineRunner.
- Full dynamic preflight has not been completed.
- The overnight 100-run benchmark has not run.

Future chats must inspect the current installed files and repository branch before editing. Treat this addendum as the latest recovery status and the earlier sections above as historical evidence where superseded.


---

# Chronological update — repaired preflight and processor-ceiling policy (2026-12-23)

> This addendum supersedes earlier statements above wherever later live evidence conflicts. The 100-run queue remains unexecuted and must be preserved.

## PipelineRunner and preflight repair status

- The user reports the PipelineRunner preset-metadata repair completed successfully. A subsequent short 12-token request succeeded. This is a narrow integration smoke, not full pipeline qualification.
- The earlier NightlyPreflight Duration/Evidence Repair v0.2.0 passed its fixture tests but failed during final atomic replacement. The user then ran v0.2.1, whose installer preview reported the target hash 722e879a66d52e2f430a3107e499ab4de914ce2cf89495b7947fc181086eaf68 and candidate hash 7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313. User's validation output showed:
  - PowerShell parser PASS;
  - no response.DurationSeconds dependency;
  - Stopwatch fixture with a response object lacking that property PASS;
  - failure-stage/raw-evidence fixture PASS;
  - missing NightlyPlan metadata addition and JSON roundtrip PASS;
  - preflight queue metadata fields and compatibility guard preserved;
  - tests did not read or modify the active queue.
- The next live run confirms the repaired preflight proceeded beyond the former DurationSeconds exception and saved per-smoke evidence. Its report:
  C:\LocalAI\Logs\Diagnostics\NightlyPreflight\Preflight_20261223_165918_045_b7a6101f.json
- The user ran after reboot, with OMEN vents already set to maximum, OMEN Gaming Hub closed, and browser closed. Record this as the cleaner observed test condition. The earlier low-available-RAM snapshot may have coincided with transient OMEN Gaming Hub use; that causal link remains plausible but unproven.

## Latest dynamic preflight result: BLOCKED

- Dynamic smoke tests: **19/24 passed**.
- Five DeepSeek smoke tests were blocked by output truncation:
  1. NATIVE-BASELINE / D0-Base
  2. NATIVE-BASELINE / D1-Low
  3. CONTROL-CTX3072 / D0-Base
  4. CONTROL-CTX3072 / D4-Speculative-B
  5. SPEC-A-CTX6144 / D3-Speculative-A
- Three Phi smoke outputs produced MarkdownFencedJson raw-format warnings, while normalized JSON parsing passed. Preserve both facts: this is not a clean raw-format pass, but the normalized schema parse succeeded.
- Model load/identity checks in the console repeatedly reported “Model loaded and verified” for the tested profiles, including Gemma at the tested context profiles. This does not erase the five truncation blockers.
- Telemetry was unavailable. The preflight used the shared timer fallback (30 seconds after ordinary inference, 60 seconds total for generations at/above 45 seconds) and explicitly did not touch fan, BIOS, GPU-power or Windows power-plan controls.
- Preflight is therefore **not READY**. Do not start the 100-run nightly queue until all five truncation blockers are investigated, addressed with evidence, and a subsequent preflight passes.

## Processor-performance ceiling: required policy and verified implementation scope

The user's durable preference for sustained LocalAI benchmark batches, including the nightly run, is an **80% Windows processor maximum-performance ceiling**. Slower execution is acceptable.

- This refers to Windows PROCTHROTTLEMAX maximum processor-performance index, not CPU utilization, wattage or TDP.
- Use LocalAI's existing recovery-safe TemporaryProcessorCeiling.ps1 transaction only for benchmark execution. Keep its exclusive lock and recovery journal; restore the exact prior AC/DC settings after the selected run/batch. Do not persistently edit the Windows power plan or bypass recovery.
- The preflight itself does not apply 80%. Its console showed CPU threads: 4 and Priority: BelowNormal; neither is a processor-performance ceiling. The report says Windows power settings were not touched.
- Standalone Workbench v0.16.4 option 4 prompts for a percentage and applies it to the **entire selected pending queue invocation**. It remains active during each job's post-run idle period and is restored after the batch. This is queue-wide, not per-job, per-preset or per-level. Option 3 runs with normal power settings.
- The current repository runner source does not contain the local nightly integration visible to the user. The exact installed runner must be inspected before hardcoding the 80% ceiling into the nightly execution branch. Do not assume that preflight option selection or the standalone menu automatically caps the distinct nightly execution path. Do not start that path uncapped.
- OMEN fan preparation remains manual: user sets vents to maximum in OMEN Gaming Hub before sustained CPU-heavy work and closes Gaming Hub. No automatic fan/BIOS/EC changes.

## GitHub evidence upload

- The user uploaded chatgptneu.zip to the repository root on the current main branch (commit c7f4d3b3227ab5460440bb4100454e7a3785b5fb). The user reports that it contains 52 files from Logs\Diagnostics\NightlyPreflight. Its presence is verified in the repository tree; individual archive contents have not yet been independently reviewed here.

## Current queue: preserve

- 100 inference runs, five models, 14 scenes, 15 unique model/launch profiles, 19 unique model/preset combinations, 40 speculative cells.
- PlanHash: 50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7.
- Do not clear, rebuild, alter, or start the queue during the remaining preflight and processor-ceiling integration work.

## Next actions

1. Inspect the raw JSON/TXT evidence for the five DeepSeek failures. Determine whether this is output-budget exhaustion, reasoning-token consumption, context/profile interaction, or another reported finish/truncation condition before changing settings.
2. Obtain and inspect the exact installed C:\LocalAI\Launcher\Modules\StandaloneBenchmarks\run.ps1 (and any integrated nightly execution source it calls). The GitHub main copy does not include the local nightly integration.
3. Add an 80% temporary ceiling to the nightly execution path only, with recovery-safe apply/restore in a try/finally-equivalent lifecycle, explicit applied AC/DC telemetry in the run report, and fail-closed behavior if the ceiling cannot be applied. Preflight itself should remain non-mutating.
4. Confirm the existing standalone option 4 remains queue-wide and recovery-safe; do not redesign it as per-level without evidence of a requirement for per-job control.
5. Rerun preflight after the five DeepSeek blockers are resolved. Only after status becomes READY/READY_WITH_WARNINGS and the execution path is verified at 80% should the overnight queue be considered.
6. Preserve the 100-job queue, PlanHash, model assets, prior benchmark evidence and repair backups.


---

# Chronological update — diagnostics bundle reviewed and DeepSeek truncation cause isolated (2026-12-23)

## Uploaded evidence bundle contents

The GitHub root file chatgptneu.zip was downloaded through the repository connector and parsed as a ZIP. It contains exactly 52 entries:
- Five failed-smoke JSON/TXT pairs for the five DeepSeek blocker cells.
- Nineteen successful-smoke JSON/TXT pairs.
- Two preflight report JSON/TXT pairs (the earlier failed DurationSeconds run and the latest v0.2.1 run).

All five failed-smoke JSON records were inspected.

## What the five failures actually show

Each failure has:
- InferenceCompleted = true.
- FailureStage = OutputValidation.
- Request.max_tokens = 96.
- Response.usage.completion_tokens = 96.
- Response.choices[0].finish_reason = length.
- WasTruncated = true.
- An incomplete assistant response beginning with an unclosed `<think>` block; the requested JSON object is never reached.
- InvocationElapsedSeconds approximately 2.47–2.68 seconds.

This establishes that DeepSeek loaded, accepted the request and generated output, but the fixed 96-token completion budget was exhausted by its inherited thinking trace before it produced the required JSON. This is not evidence of a model-load failure, API connectivity failure, thermal problem or memory problem. The test is explicitly rejected at output validation after the inference call.

The separate RawOutput field is empty in these failure records because PipelineEngine's shared helper detects an unclosed `<think>` block when finish_reason is length, moves that partial content into ReasoningText, sets Text to an empty string, and marks the result truncated. The nested Response object still contains the partial API response in the failure JSON. The current failure record does not separately persist the ReasoningText property, which is a useful evidence-schema improvement but does not mean the nested response was lost.

Repository source confirmation: PipelineEngine.ps1 contains this handling in the completion helper (current main blob SHA 08b8c922af5af79ea42392de2ce3bff56c2eefa6, around lines 171–189). The standalone registry's DeepSeek presets state that thinking mode is inherited from the template and that Jinja-thinking control is unverified/not exposed by the current KoboldCpp launcher.

## Narrow next repair

- Change only the **preflight diagnostic smoke** token allowance for DeepSeek, initially testing 512 completion tokens instead of the current hard-coded 96. Keep other models at their current smoke budget unless evidence suggests otherwise.
- Record requested/applied smoke budget and reasoning-output presence in both pass and failure records.
- Keep the 100-run benchmark scene output budgets, model presets, launch profiles and PlanHash unchanged. This short diagnostic request is not a valid basis to tune the actual benchmark scenes.
- Retest the same five DeepSeek cells and require a complete non-truncated JSON response. If the 512-token attempt still truncates, inspect the new completion/finish details before increasing again.

The preflight remains BLOCKED until a subsequent report records all 24 smoke tests as passed (and no other blockers). This update does not authorize the 100-run execution.


## 14. Nightly CPU-ceiling source audit and repair handoff — 2026-12-23

### User execution policy

- The user's durable preference is a temporary **80% Windows maximum processor-performance ceiling** for sustained benchmark batches, including the full nightly queue. This is not an 80% CPU-utilisation cap, a watt/TDP limit, or a permanent power-plan change.
- Apply it only during benchmark execution through `TemporaryProcessorCeiling.ps1`. The existing transaction journals exact original AC/DC indexes, applies the lower of each original value and 80, verifies the readback, and restores the exact original values afterward. Preserve its recovery journal/rollback behaviour; do not bypass it.

### Exact runner source audit

- The integrated runner was recovered from commit `0036a15ac84cb02ec71261150a6548421e504109`, path `LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1`, Git blob `8f08044c47d4c03b810bbfdb22b660f8999829b8`.
- Important repository distinction: commit `2f4f38ff15d44b7de747605d215033ce885d2df5` reverted the accidental workspace upload on the default branch. Current `main` has the older standalone runner (blob `de97a141df3a5f1001ee9658352bc8d0591360b7`) without the nightly integration. The integrated commit remains readable by exact commit ref and reflects the nightly runner snapshot reviewed here.
- In the integrated runner, option 10 calls `Invoke-NightlyPreflight` without a processor ceiling. Option 11 called `Invoke-StandaloneJobs` without `-UseProcessorCeiling`, whose default is uncapped. More importantly, option 3 could run the same pending NightlyPlan queue without a ceiling as well. Therefore changing option 11 alone would leave an uncapped bypass.
- The ordinary standalone option 4 accepts one percentage for the entire selected pending queue. It is not a per-job/per-preset/per-level setting. Option 3 uses normal power settings for ordinary queues.
- The preflight is a separate diagnostic stage and remains uncapped/non-mutating in this repair. Its prior report policy says it does not change Windows power settings.

### Repair package prepared, installation pending

- Package: `LocalAI_NightlyBatch_ProcessorCeiling80_v0.1.0.zip` (SHA256 `541f4ffa345ea97136f75fad9cac54ee6ab16a8fe809bb04998120598e487151`).
- Its proposed patch centralizes enforcement inside `Invoke-StandaloneJobs`: whenever the active queue has a non-null `NightlyPlan`, it forces the existing transaction to 80%, regardless of whether the queue was entered through option 3, option 4, option 11, or another caller. Option 11 also requests 80% explicitly, and menu text explains the rule.
- Ordinary queues without a NightlyPlan retain prior behaviour. Preflight option 10, queue contents, PlanHash, job order, models, launch profiles, generation presets, scenes, logs, and evidence are untouched.
- Installer uses a Git-blob hash guard against the integrated source snapshot, tests the Windows PowerShell parser on the candidate, runs a replacement probe in the target directory, creates/verifies a backup, verifies the installed hash, and includes rollback. The package ZIP integrity and patch-anchor assertions were checked in the authoring environment; Windows PowerShell 5.1 execution is still pending on the laptop. Do not describe the patch as installed until the user's installer output confirms it.
- If the local target hash differs, the installer must abort. Obtain the exact current installed runner before preparing a new hash-guarded patch; never bypass the guard.

### Queue and preflight remain blocked/preserved

- Active NightlyPlan: 100 runs, PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7`. Preserve without rebuilding, clearing, or editing.
- Latest preflight: 19/24 smoke tests passed; five DeepSeek cells failed because each request had `max_tokens=96`, consumed 96 completion tokens, ended with `finish_reason=length`, and returned an incomplete thinking trace before the requested JSON. This is an output-budget/template behaviour failure, not evidence of model-load failure, a thermal fault, or memory pressure.
- The nightly queue must not be executed until the DeepSeek preflight blockers are resolved, the preflight is READY/READY_WITH_WARNINGS, and the 80% execution repair is installed and verified. Preflight remains uncapped as a separate diagnostic stage.


## 15. Nightly 80% processor ceiling installed — 2026-12-23

- User confirmed **REPAIR APPLIED AND VERIFIED** on the live Windows workspace.
- Live target: `C:\\LocalAI\\Launcher\\Modules\\StandaloneBenchmarks\\run.ps1`.
- Installed target SHA-256: `c2715d8dde1a27a1796b62586edf0af5cb352723`.
- Verified pre-repair backup: `C:\\LocalAI\\Logs\\Repairs\\NightlyProcessor80_20261223_180412_518\\run.ps1.before-repair.bak`.
- Installer manifest: `C:\\LocalAI\\Logs\\Repairs\\NightlyProcessor80_20261223_180412_518\\RepairManifest.json`.
- The installed behaviour enforces a temporary 80% Windows maximum processor-performance ceiling for any queue execution where the active queue has a NightlyPlan. The existing transaction/finally lifecycle restores the exact original AC/DC values after the complete NightlyPlan batch and its post-run cooldowns. This covers the shared runner, not merely the option 11 menu branch.
- Ordinary standalone queues retain their manual ceiling selection. Nightly preflight remains a separate uncapped diagnostic step and does not change the Windows power settings.
- This is installation confirmation, not a benchmark result. The 100-job NightlyPlan remains preserved and has **not** been authorized to start. Its current PlanHash is still `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7` as last user-confirmed; verify against the active queue before execution.
- Remaining gate: repair/retest the five DeepSeek preflight smoke failures (96-token completion exhaustion while emitting an incomplete thinking trace), obtain READY/READY_WITH_WARNINGS, then verify the preflight report and installed NightlyPlan state before starting the batch.


## 16. DeepSeek preflight smoke-budget repair package prepared — 2026-12-23

- Source base is the installed v0.2.1 duration/evidence payload, SHA-256 `7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313`. This was recovered from `NightlyPreflight_DurationEvidence_Repair_v0.2.1.zip`; the repair's target hash guard enforces this exact source and refuses to proceed on mismatch.
- The five latest DeepSeek smoke failures all consumed 96 completion tokens in an unfinished `<think>` trace, with `finish_reason=length`; the completion helper moves that trace to `ReasoningText` and returns empty `Text` when the thinking block is unclosed.
- Proposed diagnostic-only policy: `DeepSeek-R1-Distill-Llama-8B-Uncensored` requests 512 tokens; all other models retain 96. The policy is selected by a small pure helper using case-insensitive exact ModelId matching.
- Successful and failed smoke evidence records now capture requested and applied max tokens, completion-token count, whether reasoning output exists, the reasoning source and the extracted reasoning text. The top-level report includes an explicit `SmokeTokenBudgetPolicy`.
- The change only affects the short preflight smoke completion request. It does **not** alter benchmark scene output-budget checks, 100-run queue cells, PlanHash, model-specific generation presets, launch profiles, model files or the installed 80% nightly processor-ceiling policy.
- Package prepared: `LocalAI_NightlyPreflight_DeepSeekSmokeBudget_v0.1.0.zip`. ZIP SHA-256: `765357746a733187935a852ad9b3f9e26990395fc7da277d7cee30b46f88a538`. Candidate target SHA-256: `d9e28921f1c2b765a8d0431bec7a439a0c7da0d5c6fb5128ff62c2dbb5138462`.
- Package ZIP CRC and source-patch anchor checks passed in the authoring environment. Windows PowerShell 5.1 parser execution and installer regression tests remain pending on the laptop; the installer performs those checks before asking for `APPLY`. Do not describe this repair as installed until user output confirms the final hash.
- Next steps: install only if the live target matches expected source hash; run preflight option 10 only; inspect new DeepSeek evidence (especially CompletionTokens, AppliedSmokeMaxTokens, ReasoningText and finish reason). If 512 still truncates, diagnose the new evidence before any further increase. Do not run option 11 until the full preflight is READY/READY_WITH_WARNINGS and the other gates remain satisfied.


## 17. Nightly preflight failed-only delta retest package prepared — 2026-12-23

### Failure of the previous installer attempt

- User reported the v0.1.0 DeepSeek smoke-budget installer stopped with: `FunctionDefinitionAst` has no method named `GetScriptBlock`.
- This occurred in the pre-install test script, before the APPLY prompt and before target replacement. The failed invocation therefore did not install v0.1.0. The failed v0.1.0 candidate was never installed. The v0.2.0 package is built directly on the installed v0.2.1 duration/evidence source and expects that exact live source hash; it aborts if the live target differs.
- The corrected test obtains the function body from `FunctionDefinitionAst.Body.Extent.Text` and creates a script block with `[scriptblock]::Create()`. It includes a regression fixture for this AST extraction path.

### New preflight execution policy

- Rather than permanently excluding other model families, the preflight now uses **failed-or-missing-only retesting when a complete prior report with the exact same PlanHash is available**.
- It verifies that the prior report contains exactly the expected model/launch/preset smoke identities and every expected model/launch/scene output-budget identity, with all budget checks previously passing.
- Passing smoke cells are carried forward separately with `Status=CARRIED_FORWARD`, `OriginalStatus=PASS`, source PreflightId and source evidence path. Failed/missing smoke cells are rerun.
- Prior passing scene output-budget records are also carried forward with provenance. The current run still rechecks all static queue cells and their exact GGUF fingerprints, scene hashes, launch-profile hashes and generation-profile hashes.
- If no complete matching prior report exists, or the PlanHash differs, the preflight safely runs the full dynamic smoke matrix rather than using incomplete/stale evidence.
- For the current known preflight: the expected delta is 5 DeepSeek failures rerun at 512 tokens, 19 previous smoke passes carried forward, and 60 previous scene output-budget checks carried forward. The expected five smoke requests cover the same DeepSeek model/launch/preset combinations that failed previously. Other model families are not reloaded or re-smoked in this delta run.
- Carried-forward evidence is explicitly disclosed and produces `READY_WITH_WARNINGS` when all new tests pass; it is not misrepresented as a newly executed PASS.

### v0.2.0.1 package-only correction, installation pending

- User reported the previous delta-retest installer stopped with `Regression test script is missing`. The v0.2.0 ZIP contained `Tests/Test-DeltaPreflight.ps1`, but `Apply-Repair.ps1` incorrectly referenced `Tests/Test-PreflightRepair.ps1`. The installer banner also incorrectly identified itself as the older duration/evidence v0.2.1 repair. This was a package defect; the regression test file itself was present in the ZIP.
- Corrected package: `LocalAI_NightlyPreflight_DeltaRetest_v0.2.0.1.zip`.
- ZIP SHA-256: `f980f2fe84c01b2810e0f6798fa8caa3d6a247a807adb7347ebc1fb5ef4d2e19`.
- Expected installed source SHA-256 remains `7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313`. The user's previous error occurred before APPLY and before replacement, so no target write was attempted by that invocation. The installer still enforces the exact current hash and aborts on mismatch.
- Candidate `NightlyQualification.ps1` SHA-256 remains `f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a`; the runtime payload has not changed from v0.2.0.
- Installer now references the exact packaged `Tests/Test-DeltaPreflight.ps1` path, checks its SHA-256 (`3c862f474880575b1d1b264108aabd69918f4eca061e974ba3987b4ed823dc10`), and reports the correct delta-retest version. The regression test also inspects the installer source to ensure that the packaged filename is referenced and the stale filename is absent.
- Installer SHA-256: `e7a5da8c582a1c7ebeb7a1ea5f1a08462df8731ffab4bd753b1464d1db453774`. ZIP CRC, exact archive inventory, embedded SHA-256 manifest and regression-test path assertions were verified after packaging.
- Windows PowerShell 5.1 parser/runtime execution remains pending on the laptop. No claim of installation should be made until the installer confirms it. Run option 10 only after installation; do not run option 11 unless preflight passes.


## 18. Nightly preflight delta-retest package v0.2.0.2 — regression-test correction

### User-reported v0.2.0.1 failure

- The user ran the corrected-path package v0.2.0.1 and received a PowerShell type-conversion error: the value shown was the body of `Get-NightlyPreflightSmokeMaxTokens`, with type `System.Management.Automation.ScriptBlock`, and PowerShell could not convert it to `System.Int32`.
- Root cause was in the regression test, not the NightlyQualification payload. The test took `FunctionDefinitionAst.Body.Extent.Text`, which is already a brace-delimited script block, passed that to `[scriptblock]::Create()`, and invoked it. That expression evaluated to a nested ScriptBlock value rather than running the function body and returning 512/96. The following Int32 conversion therefore failed.
- The installer runs the regression suite before the APPLY prompt and before creating a backup or replacing the target. This failed attempt did not install v0.2.0.1 and did not attempt the target replacement. The next installer must recheck the live source hash rather than assuming it.

### Corrected v0.2.0.2 package

- Package: `LocalAI_NightlyPreflight_DeltaRetest_v0.2.0.2.zip`.
- ZIP SHA-256: `f6fce1cb42b322611ef5ed18999a74693aad807d81528f69dbebc09fc55c1c5f`.
- Runtime candidate is unchanged from v0.2.0.1: `NightlyQualification.ps1` SHA-256 `f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a`.
- Expected current target SHA-256: `7a275dfe05bfc931ffc0438ceb95d408e997eb69918855b6df1a54e301355313`. The installer rechecks this exact guard and makes no change if it differs.
- Regression test now extracts the complete `FunctionDefinitionAst.Extent.Text` function declaration, creates and dot-sources that declaration into the test scope, then invokes the named function normally. It explicitly validates Int32 type and values: DeepSeek 512, other models 96. The same fixture still checks failed-only selection (five DeepSeek failures selected; nineteen prior PASS records carried forward).
- Regression test SHA-256: `06de35a5eefd165aed5bb0582f49456ba1ea2a80007d4a339666e91f49748e70`. The installer pins this hash and the packaged test path. Installer and rollback manifest version are both v0.2.0.2.
- Static package verification passed: ZIP CRC, nine-file inventory, all eight embedded file hashes, exact installer test-hash pin, unchanged candidate payload hash, version consistency and expected regression-test implementation. Windows PowerShell 5.1 parsing and execution have **not** been run in the authoring environment; the laptop installer must still perform those checks before approval.
- Status: prepared, not installed. No new preflight has been run. Continue to run option 10 only after the installer prints **REPAIR INSTALLED AND VERIFIED** and confirms the candidate hash. Keep option 11 blocked until the resulting report is READY or READY_WITH_WARNINGS and all other execution gates remain satisfied. The 100-job queue and PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7` remain untouched.


## 19. Nightly preflight READY_WITH_WARNINGS — DeepSeek delta retest and next-patch design note

### Completed failed-only delta retest

User supplied the console output for report ID 20261223_184640_864_067addd8:
- Report path: C:\\LocalAI\\Logs\\Diagnostics\\NightlyPreflight\\Preflight_20261223_184640_864_067addd8.json.
- Status: READY_WITH_WARNINGS.
- Five freshly executed DeepSeek smoke configurations passed: NATIVE-BASELINE/D0-Base; NATIVE-BASELINE/D1-Low; CONTROL-CTX3072/D0-Base; CONTROL-CTX3072/D4-Speculative-B; SPEC-A-CTX6144/D3-Speculative-A.
- Nineteen previously passing smoke configurations were carried forward from matching-PlanHash preflight 20261223_165918_045_b7a6101f.
- Sixty previously passing scene output-budget checks were carried forward. All queue cells and input hashes were revalidated in this preflight.
- All five new DeepSeek responses emitted MarkdownFencedJson rather than bare JSON. The normalizer parsed them successfully, so these are warnings only. The model did not follow the raw no-Markdown format instruction exactly.
- Model loading and active API identity were verified. Cooldown used the 30-second timer fallback because thermal/CPU/GPU telemetry was unavailable. No fan/BIOS/GPU-power/Windows power-plan controls were touched.
- The report's JSON has not yet been supplied for independent inspection in this chat. The console is the evidence currently available. In particular, the console does not expose each run's ReasoningOutputPresent/ReasoningSource fields.
- The run is not a fresh 24/24 dynamic smoke execution. Correct reporting remains 5 fresh PASS + 19 carried-forward PASS + 60 carried-forward scene-budget checks.

### DeepSeek reasoning-only design requirement, deferred to next benchmark patch

- The v0.2.0.2 NightlyQualification payload captures ReasoningText, ReasoningSource and ReasoningOutputPresent in both success and failure evidence records.
- The same preflight still asks the model to produce a final JSON object with exactly two keys (ok and message); it validates the returned Text for truncation and normalized JSON schema. It does not treat the reasoning trace as the primary answer, evaluate trace quality, or prove a reasoning-only handoff exists in the actual 100-run NightlyPlan.
- The 512-token DeepSeek allowance changes only preflight smoke. It does not touch scene output budgets, sampler presets or PlanHash. It was added because 96 tokens were consumed by an incomplete thinking trace before the smoke JSON was reached.
- All five successful responses in this run triggered a MarkdownFencedJson warning, but normalized parsing passed. This is a raw-format deviation, not a schema failure. Inspect the per-cell JSON evidence before claiming whether reasoning text was captured in these particular runs.
- Next benchmark patch should add a distinct DeepSeek reasoning-only condition: capture and score ReasoningText as the primary model artifact; keep final answer as a separate control; assess reasoning validity, evidence/operand selection, and final-answer correctness separately; route useful claims through deterministic calculation and independent audit before a separate writer/synthesizer. Do not alter the existing 100-run queue for this purpose.
- Before patching, inspect the exact active queue scenes, prompts, profiles and handoff mappings. The present evidence is not sufficient to say the current plan already contains the reasoning-only condition.

### Install-package failure tracking and upload intake

- Added LocalAI/Documentation/INSTALL_PACKAGE_FAILURE_CATALOG.md with incidents IP-001 through IP-004 and a mandatory package pre-delivery checklist. Three NightlyPreflight package failures were distinct defects in newly authored repair/test packages, each occurring before target replacement. They share a process gap: end-to-end Windows PowerShell 5.1 testing was not performed in the authoring environment. Do not imply the errors were caused by the user's existing LocalAI runtime.
- Catalog covers the unsupported FunctionDefinitionAst.GetScriptBlock assumption (v0.1.0), installer/test filename mismatch plus stale banner (v0.2.0), nested ScriptBlock-to-Int32 test failure (v0.2.0.1), and the separate uploader missing-branch 404.
- Created branch uploaderworkaround from main. Added LocalAI/Incoming/AutomatedUploads/README.md on that branch so the directory exists in Git.
- Uploader destination: repository ianbencher-hash/localai; branch uploaderworkaround; path LocalAI/Incoming/AutomatedUploads/. This was a branch/folder bootstrap fix only. No force-push or automatic deletion occurred. The branch starts from main and retains the current source/docs snapshot.


## 20. Automated uploader authentication failure — GitHub 401

- User reported: `GitHub API 401 for POST /repos/ianbencher-hash/localai/git/blobs: Bad credentials`.
- This occurred after the `uploaderworkaround` branch and `LocalAI/Incoming/AutomatedUploads/README.md` had been created and verified. Therefore the earlier missing-ref/directory bootstrap issue (IP-004) is resolved and is not the cause of this 401.
- The uploader's own authentication credential is the likely failure point: invalid, expired, revoked, malformed or not correctly loaded. A permission-only issue more commonly produces 403, so do not overstate scope as the cause until authentication is verified.
- No token was requested or exposed. User says no automatic deletion or force-push. Partial success of earlier requests in the same upload batch is unknown and must be checked before retrying.
- Recovery: inspect the uploader's local configured credential source and GitHub account; remove stale/bad configuration; re-authenticate or replace with a fresh repository-authorized token that has Contents write access; then run a lightweight authenticated repository/branch check before bulk retry.
- See INSTALL_PACKAGE_FAILURE_CATALOG.md, IP-005. 


## 21. Isolated GitHub upload-intake branch and successful upload — 2026-12-23

- The `uploaderworkaround` branch is a separate branch in the same `ianbencher-hash/localai` repository, created from `main`. It is not a separate repository or a copy of the live `C:\\LocalAI` installation.
- Purpose: the automated uploader performs its standard broad scan and does not reliably support selecting individual file paths. Directing that scan to `main` would mix unreviewed benchmark outputs and configuration snapshots into the maintained source/documentation branch.
- Uploader target: branch `uploaderworkaround`; path `LocalAI/Incoming/AutomatedUploads/`. This intake area is specifically for new benchmark files, JSON/TXT reports, configuration snapshots and related diagnostic evidence so future chats can inspect them without changing `main`.
- User reported a successful upload to this directory on 2026-12-23, after the earlier missing-branch 404 and credential 401 incidents. The operational upload path is now working. The specific credential change was not independently verified.
- Treat uploaded files as raw, unreviewed evidence. Inspect provenance, report IDs, PlanHash, model/runtime/profile identity, input hashes and fresh-vs-carried-forward status. Do not infer live installation state from a configuration snapshot or repository branch.
- Keep raw bundles in the intake branch. Promote only concise reconciled findings to documentation on `main`; make specific code/config changes through reviewed patches. Do not merge the entire intake branch merely to inspect uploaded files. Do not automatically delete/overwrite previous uploads.
- The branch README at `LocalAI/Incoming/AutomatedUploads/README.md` documents purpose, destination and handling rules. See the shared chat context and INSTALL_PACKAGE_FAILURE_CATALOG.md for the recurring upload-bootstrap/authentication checks.


## 22. Current 100-job NightlyPlan assessment — 2026-12-23

### Active queue identity and state

- Inspected the uploaded live workspace snapshot at `AutomatedUploads/Launcher/State/StandaloneBenchmarkQueue.json` (Git blob SHA `c1549366abd9eea32780c4bc7ac683d039bc1ff2`; 701,710 bytes).
- Queue updated at `2026-12-23T18:50:44.3961006+01:00`, immediately after the latest preflight report.
- Exactly 100 jobs; all 100 are `Pending`, attempts 0, no StartedAt/CompletedAt values, 100 unique JobIds, no duplicate IDs.
- Model distribution: 20 each for DeepSeek-R1-Distill-Llama-8B-Uncensored, Gemma-4-26B-A4B, L3-8B-Stheno-v3.2, Nemotron-3-Nano-4B and Phi-4-mini-instruct.
- The plan describes 14 scenes, 15 unique launch configurations, 19 unique generation presets and 40 speculative cells. Queue statuses and plan descriptor were not rewritten during this review.
- Current PlanHash and PreflightPlanHash both equal `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7`. Plan's PreflightStatus is `READY_WITH_WARNINGS`, and report path is `C:\\LocalAI\\Logs\\Diagnostics\\NightlyPreflight\\Preflight_20261223_184640_864_067addd8.json`.
- The latest report has 102/102 static checks PASS, no blockers, five freshly executed DeepSeek smoke passes, 19 carried-forward smoke passes, and 60 carried-forward scene output-budget PASS checks. All five fresh DeepSeek smoke results record ReasoningOutputPresent=true from the API `reasoning_content` field. All five have a `MarkdownFencedJson` raw-format warning while normalized JSON parsing passed.
- Available system RAM in the preflight snapshots ranged from approximately 9.72 to 10.87 GB of 15.35 GB. Process-specific memory samples were not reliable (one PID was not found and later samples were zero); do not present them as accurate per-process memory. Disk free space at report time was about 30.6 GB.
- Thermal/CPU/GPU telemetry was unavailable. Cooldown therefore used the configured timer fallback: 30 seconds per ordinary completed inference, 60 seconds total for generations at/above the configured 45-second threshold. This is not sensor-driven thermal control.

### Queue file selection: beware older snapshots

- The separate `LocalAI/Launcher/State/StandaloneBenchmarkQueue.json` in the same uploaded Git branch contains an older 60-job queue with 37 Completed and 23 CompletedWithWarnings; it has no NightlyPlan. Do not mistake it for the current nightly queue.
- An archived 100-job queue `AutomatedUploads/Logs/Benchmarks/StandaloneModel/QueueArchives/StandaloneBenchmarkQueue_20261223_150715_318_5dd005e2.json` was archived at 15:07:15 with an older PlanHash `fe762d...`. The current queue was built at 15:07:36 with the different current PlanHash above and was updated after the 18:50 preflight. The older archive is historical, not the active queue.
- Current pending queue copy is `AutomatedUploads/Launcher/State/StandaloneBenchmarkQueue.json`. Preserve it exactly. Do not rebuild, clear, re-hash, reorder or mutate the 100 jobs.

### 80% processor ceiling and recovery state

- Uploaded `AutomatedUploads/Launcher/Modules/StandaloneBenchmarks/run.ps1` has Git blob SHA `c2715d8dde1a27a1796b62586edf0af5cb352723`, matching the identifier previously confirmed for the installed 80%-ceiling repair.
- In `Invoke-StandaloneJobs`, any non-null NightlyPlan is forced to `ProcessorMaximumPercent=80`, calls the existing temporary processor-ceiling transaction before the job loop, then restores in `finally` after all jobs/cooldowns. Option 11 also gates the current preflight and enters that shared runner. This is Windows processor maximum-performance percentage, not a watt/TDP limit or CPU-utilization cap.
- `TemporaryProcessorCeiling.lock` is present in the uploaded state snapshot with old PID/timestamp metadata from 2026-12-20. This is not by itself evidence of an active lock: the helper explicitly retains the small lock file and Windows releases the exclusive file handle when its owning process exits. **Do not delete it.** The uploaded state directory does not contain the separate `TemporaryProcessorCeiling.json` recovery journal; the runner checks for that journal and prints a stop warning if one exists before starting another cap session. Verify the live menu after reboot rather than deleting state files.
- Option 10 preflight is deliberately uncapped. Nightly option 11 must print that it is enforcing 80%, then report the requested and applied AC/DC performance indices. If the expected message/indices do not appear, do not allow inference to begin.

### DeepSeek interpretation and output-budget caveat

- Existing standalone benchmark run JSON stores reasoning and final output separately: `Stages[].Reasoning` and `Stages[].ReasoningSource` alongside the final output and its completion/truncation fields. The uploaded 2026-12-20 DeepSeek samples explicitly recorded `ReasoningOutputObserved=Observed` and `ReasoningSource=API message reasoning_content field`.
- This means the current benchmark can preserve the reasoning trace for later analysis, but it does **not** make reasoning the primary scored output or score reasoning quality separately. The 100-run plan is not a dedicated thinking-only experiment. The prior design note remains deferred to the next benchmark patch; do not change this preserved queue to retrofit it.
- Known output-completion weakness: earlier DeepSeek `BM-CAUSAL-001` and `BM-HYPOTHESIS-001` D0 runs each consumed the full 1,300 completion-token allowance and ended with `finish_reason=length` / `WasTruncated=true`. The current scene files still specify `MaxTokens=1300` for those scenes. The preflight budget check only established that the requested output allowance fits the context window; it does not demonstrate semantic completion within that allowance. Expect possible repeated truncation in some DeepSeek cells. This is a benchmark-quality risk, not a queue-integrity or launch blocker; truncation is saved as evidence and the queue runner treats CompletedWithWarnings separately from Failed.
- The plan can still serve as a valuable controlled baseline for all five model families, launch contexts and preset conditions. Interpret DeepSeek's reasoning and final output as separate evidence during post-run review; do not call this a thinking-only qualification result.

### Recommendation and reboot sequence

**Recommendation: proceed with the existing 100-job run after a clean reboot, but perform the post-reboot preflight gate first.** The current snapshot shows a coherent 100-job pending queue, matching PlanHash/preflight, 102 static PASS checks, no blockers, and the exact previously confirmed 80%-ceiling runner. The warnings are understood and do not require changing this preserved plan.

1. Reboot Windows. After login, allow startup activity to settle; connect AC power, set OMEN fans to maximum in OMEN Gaming Hub, then close Gaming Hub. Keep vents unobstructed and do not run RAG indexing or other heavy jobs alongside the batch.
2. Open the Standalone Model Benchmark Workbench. Review the active queue (option 2) and confirm 100 Pending jobs and the same NightlyPlan. Do not select option 9 or rebuild the queue.
3. Run option 10 only. Require `READY` or `READY_WITH_WARNINGS`, verify the displayed report references the same PlanHash, and inspect any new blocker. Do not assume carried-forward checks were freshly executed.
4. Only after that gate clears, run option 11. Confirm the console explicitly says a NightlyPlan is forcing 80% and shows the applied AC/DC performance indices before inference starts.
5. Watch the first few jobs for abnormal heat, fan behaviour, runtime load failures or repeated process restarts. Telemetry is unavailable, so the fixed cooldown cannot guarantee safe temperatures. If there are thermal warnings/shutdown behaviour, repeated load failures, a failed job that pauses the queue, or a processor-ceiling restoration error, stop and preserve logs; do not manually delete the lock or recovery journal. If the first jobs remain stable, the existing serial queue/cooldown design is reasonable for the full run.

The recommended run is a controlled baseline, not a claim that every result will pass or that the hardware is automatically temperature-monitored. Preserve all raw run evidence and the final queue status for review.


## 23. Nightly run stop after first DeepSeek truncation — 2026-12-23

### User-reported first execution

- User started option 11 after the post-reboot preflight. The console confirmed a NightlyPlan and applied AC=80%, DC=80%.
- Job 1/100: DeepSeek-R1-Distill-Llama-8B-Uncensored, BM-CAUSAL-001, D0-Base.
- KoboldCpp loaded the model successfully on Vulkan/RX 6600M. It offloaded 33/33 layers to GPU; model buffer 4403.49 MiB, KV buffer 544 MiB; detected available GPU memory 7856 MB and RAM 10717 MB. No load/OOM failure was shown.
- Runtime AutoFit reported `-c 4224 -ngl -1`; actual context log showed `n_ctx=4352`, while the launch profile/configuration requested 4096. Record this discrepancy for later profile/runtime normalization review; it did not cause this first job's failure.
- The actual completion request used max_tokens=1300 and generated 1300/1300 tokens, ending at the token limit. Generation took approximately 35.67 seconds at 36.45 tokens/second. The captured answer began with `<think>` reasoning and only then started the requested JSON; the final structure was incomplete.
- This is an output-budget truncation, not a runtime load error, GPU memory failure or demonstrated thermal failure. Existing scene BM-CAUSAL-001 specifies MaxTokens=1300.
- Source runner explicitly converts `WasTruncated=true` to `Status='Failed'`, emits the warning that the nightly queue will pause, saves the evidence, and returns the failed outcome. The blank `Job failed:` line is consistent with a policy-classified truncation that has no exception ErrorMessage; the following "Post-run idle phase: 30s" text is the separate cooldown display, not the cause of failure.
- Queue execution paused as designed. Based on the console, job 1 is the failed job and the remaining 99 were left pending. The latest GitHub upload snapshot still predates this execution and therefore still displays 100 Pending; do not cite that stale snapshot as current post-run status until a new upload arrives.
- The temporary processor ceiling restored successfully and verified original AC=100%, DC=100%. No recovery issue was reported.

### Action on the preserved queue

- Do not resume option 11 on the existing plan unchanged. The first causal baseline is truncated and will not qualify as a complete output; other DeepSeek analytical cells with 1,000–1,400 token caps may have the same issue.
- Do not edit the failed job, raise its token budget in-place, mark it complete, clear the queue, or rebuild this plan silently. Preserve the failed run JSON/TXT and the original PlanHash as evidence.
- Next experiment should be an isolated DeepSeek BM-CAUSAL-001 D0-Base run with an increased completion allowance (2,048 tokens is a reasonable first diagnostic step, not yet a validated final budget). Keep the same model file, launch profile, sampler and prompt; vary only the output-token allowance. Confirm the final JSON completes, inspect the separately saved reasoning text, finish_reason, applied tokens and WasTruncated flag.
- Then measure the other DeepSeek scenes individually before designing a new revised matrix. Do not assume the same allowance will suit every scene. Any scene input/budget change changes its content hash and therefore requires a new NightlyPlan/PlanHash and a new preflight; retain the old 100-job plan and run as historical evidence.
- Other four model families have not been reached in the current execution. Do not treat them as tested by this run.

### OMEN fan-control incident and interpretation of preflight telemetry

- User reported that, during the latest preflight preparation, they killed all OMEN processes in the background. Fans continued for roughly a minute, then went silent; sensor readings were unavailable for minutes, and the user later observed 55°C without fan airflow. User recognizes this as an unnecessary experiment and intends to return to the established practice: set OMEN fans to maximum in Gaming Hub, then close the Gaming Hub interface normally. Do not kill all OMEN processes/services as a substitute.
- The behaviour is consistent with terminating the software component maintaining the fan curve or sensor service, but exact process causality is not proven. Do not label this a fan hardware failure.
- The latest preflight JSON `Preflight_20261223_184640_864_067addd8.json` records `TelemetryStatus=UNAVAILABLE`, null temperature/GPU telemetry, and a warning that thermal/CPU/GPU telemetry was unavailable. It did **not** log fan RPM or an OMEN-specific sensor read.
- One resource snapshot error says in German that process ID 2336 could not be found. This is a runtime process lookup/sampling error, not an OMEN fan/sensor error. Other runtime process samples succeeded, though they were not useful model-memory readings.
- Therefore the preflight log cannot confirm that killing OMEN processes caused the unavailable telemetry, nor can it provide a temperature history. Keep the sensor gap and the fan incident as distinct observations.
- User-observed 55°C alone is not evidence of thermal damage; nevertheless, do not intentionally run sustained GPU/CPU inference without the established fan-control procedure and unobstructed vents.

### Current decision

**Halt the original 100-job run at the first failure. Do not resume it unchanged.** The launch/80% transaction worked; the benchmark's DeepSeek causal completion allowance did not. Keep the original queue and evidence intact, run an isolated larger-budget diagnostic, then create and preflight a new plan if the measured scene budgets need revision.


## 24. Revised nightly batch decision — 2026-12-23

The user requested a single model-level output allowance per model across that model's assigned scenes and launch conditions; continuation after non-critical result/classification failures (including `Not Reached`); and interruption only for more critical execution/evidence/integrity failures. The full specification is maintained at `LocalAI/Documentation/NIGHTLY_BATCH_REVISION_SPEC_2026-12-23.md`.

### Approved design

- One model-level requested completion cap: Phi-4-mini-instruct 2048; Nemotron-3-Nano-4B 2048; Gemma-4-26B-A4B 2048; L3-8B-Stheno-v3.2 2048; DeepSeek-R1-Distill-Llama-8B-Uncensored 3072 (reserved for the separate trace task). Keep scene files shared; scene MaxTokens must not override the model-level cap. Preflight records requested and applied values, including any context-driven reduction.
- Exclude DeepSeek from the ordinary 20-cell comparison sweep and final-answer scoring. Ordinary night plan becomes exactly 80 jobs from the four other model families, four scenes each and five conditions per scene. No filler repeats to hide an excluded/unavailable model; block if a required model is missing.
- The next results-batch/analysis-enabled batch receives one sophisticated, single-run DeepSeek reasoning-trace-only job. Preserve the raw final answer as diagnostic evidence only; score the extracted model-emitted ReasoningText/ReasoningSource for evidence coverage, hypothesis competition, causal/counterfactual reasoning and explicit uncertainty. One run is diagnostic, not repeatability qualification.
- Continue after output truncation, format/schema failures, completed-but-empty or malformed content, semantic/task failure, loop heuristic, and classifier Not Reached. Preserve each failure without converting it to pass.
- Interrupt after runtime/API/process/model-identity/load failure; changed plan/scene/profile/GGUF identity; queue checkpoint or evidence write/readback failure; qualification-index persistence failure; processor ceiling/restoration or recovery journal failure; or any unknown exception where valid inference and evidence persistence are uncertain. Preflight blockers stop execution. Do not auto-retry interrupted jobs.

### Implementation status and safety

The uploaded runner currently uses each scene's MaxTokens for inference, marks truncation as Failed, and pauses after any Failed outcome. The nightly preflight scene-budget check also uses the scene value. These are not yet patched. The inspected uploader snapshot and main branch lack `Config/Benchmarks/Standalone/NightlyExperimentPlan.json`, required by the queue builder. However, the user's Library contains `ExactRunMatrix.json`, a flattened 100-row export. Its model-to-scene assignments match the current registry, with five conditions per assigned scene. Removing the 20 DeepSeek rows yields 80 standard-nightly cells. This export can be deterministically transformed into the builder's `ModelConditions`/`LaunchConditions` schema after cross-checking preset rows; it is not yet the executable plan, and its identity with the old local plan is unproven. No valid revised queue has yet been recomputed. Do not run option 11 against the old queue.

A versioned implementation draft now exists in PR #2 (`https://github.com/ianbencher-hash/localai/pull/2`), branch `codex/nightly-batch-revision-2026-12-23`. It adds the revised registry allowances, 80-cell plan, model-cap queue/preflight handling, critical-only interruption policy, DeepSeek trace-only scoring mode, and PowerShell 5.1 regression script. The source matrix was transformed from the Library 100-row `ExactRunMatrix.json` export and cross-checked against current assignments. Static JSON/matrix/source-anchor checks passed. The PowerShell script and end-to-end Windows preflight remain unexecuted here; PR is draft, unmerged, and not installed locally. The launcher module manifest is also updated to `0.17.0`, and run evidence must pass JSON readback identity checks. No repository GitHub Actions workflows exist to run these checks remotely. No revised queue, new PlanHash, or preflight has been generated. Do not invoke option 11 until the PR has been reviewed, the patch installed, regression tests pass and the new preflight is clear. The prior 100-job PlanHash `50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7` and first truncated run remain historical. The earlier isolated DeepSeek final-answer token diagnostic is superseded by the trace-only plan. The PR now permits automatic supersession only for the exact original 100-job PlanHash; it first archives and verifies the active queue by SHA-256, JSON parse, job count and plan identity before replacement. Running/Interrupted jobs, a different active plan or any archive mismatch block replacement.


## 25. v0.17.0 installer preflight and unrecognised installed baseline — 2026-12-23

### User-observed test sequence

1. The first hardened BAT attempt falsely reported that C:\LocalAI did not exist. IP-007 records the cause: the quoted CMD NUL-device directory check was unreliable. Both BAT workspace checks were changed to the quoted directory form ending in \. in commit 02638124482bb6df77c4f15224b3d8275b135337.
2. The user's next option-1 run accepted C:\LocalAI and reached the PowerShell installer. This demonstrates that the directory-check correction advanced execution beyond the BAT bootstrap.
3. The installer validated the embedded Registry, NightlyExperimentPlan, StandaloneBenchmarks runner and NightlyQualification payload. It then refused the existing installed NightlyQualification.ps1 because its digest was not an approved baseline.

### Current blocked file

- Relative path: Launcher\Engine\Benchmarks\NightlyQualification.ps1
- Installed SHA-256: f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a
- Installed Git blob SHA-1: d21e965e906ac0c4fb877f783143cff81c8ced36
- v0.17.0 target Git blob SHA-1: fa629f5b091eca6c8d49acb1f8affa8191d7e9e8
- The installer has three recorded SHA-256 baselines for this destination; none matches the observed installed digest.

### Interpretation and target impact

This is an intentional pre-apply integrity refusal. The installed file differs from the v0.17.0 target and from all three approved historical baselines. That proves a content identity mismatch, not corruption or the exact provenance of the local file.

The error was raised during the destination-validation loop, before the installation summary and APPLY prompt. No evidence indicates that target files were replaced. Earlier "Workspace destination accepted" output lines report only accepted candidates, not completed writes. The installer stages embedded payloads in TEMP and removes staging in its final cleanup. No queue, run evidence, model, runtime, power setting or fan setting is a destination in this package.

### Required handling

Do not add the observed digest to the allowlist just to bypass the error. Do not disable baseline validation or force replacement. Preserve the installed file byte-for-byte, export it read-only, compare it with the v0.17.0 payload and the three known baselines, and inspect whether it contains required local hotfixes or other changes. Reconcile reviewed changes or recognise a supported exact baseline only after provenance review and regression coverage. Until then, keep v0.17.0 installation blocked.

The canonical procedure and detailed IP-007/IP-008 incident records are in INSTALL_PACKAGE_FAILURE_CATALOG.md. This recovery document records the live consequence and current block; it does not claim installation or qualification.


## 26. IP-008 baseline comparison and installer correction — 2026-12-23

The user's option-1 preflight stopped because the installed NightlyQualification.ps1 had SHA-256 f1f986c4050f580cbe728a97ee69f308dc6321d53875de15c6c7daa35c9fef7a and Git blob d21e965e906ac0c4fb877f783143cff81c8ced36, which were not in the installer allowlist.

The exact Git blob was retrieved and compared against the v0.17.0 payload. The installed file is 757 lines; the target is 786 lines; 736 lines match. The differences are entirely accounted for by the intended new nightly policy: fixed model-level token allowances, exact four-model/80-job target and required-model gates, no fallback filler repeats, verified old-queue archive/supersession, and model-level preflight budget/hash/report fields. The installed file's earlier PlanHash property creation and Int64 model-fingerprint seek-offset fixes are both present in the replacement.

The blob has no established original tracked-commit provenance in the current repository tree, so it is recorded as a reviewed exact live-install baseline rather than being given a release/version label. The companion installer now accepts only its exact SHA-256 and Git blob identities in addition to the three existing approved historical SHA-256 values. The installer continues to verify the backup before replacement and verify installed payload hashes afterward; unmatched files remain blocked.

**Current status:** the specific IP-008 preflight blocker has been resolved in the installer source. The target installation has not yet occurred. Do not assume APPLY, backup creation, destination replacement, regression tests or nightly preflight have passed; those require the next user-run BAT result. Full incident procedure remains in INSTALL_PACKAGE_FAILURE_CATALOG.md.


## 27. v0.17.0 queue-build failure: missing speculative sampler parameters — 2026-12-23

The user cleared/reviewed the active queue and ran Workbench option 9. The builder reported:

`No registered model pack has a valid exact GGUF and four valid assigned scenes. The nightly queue was not built.`

Source review found a defect in the v0.17.0 NightlyExperimentPlan: all four required model definitions supplied two speculative preset IDs and hypotheses but omitted the corresponding Name and Parameters objects. Add-NightlyPresetsToPack copied the absent Parameters property into each temporary model pack; Get-StandalonePreset then rejected those presets. Each model was caught/excluded, and the terminal generic error discarded the specific reasons. This is not evidence of missing GGUF files or invalid assigned scenes.

The eight actual sampler request payloads were recovered from the successful earlier preflight evidence, PreflightId `20261223_165918_045_b7a6101f`, and restored to the plan as observed applied values. The updated source now validates the explicit sampler maps and reports each model's exclusion reason. Regression tests now require all eight definitions to contain supported numeric values, names and provenance.

**Queue / runtime impact:** option 9 failed before saving the revised queue and did not start inference. The builder may have created native/3072/6144 launch-profile JSON files earlier in candidate construction because it requests profile creation before it reaches preset validation. Do not delete such files blindly. No runtime process, model, processor setting or fan setting was changed by this failure.

**Repair package:** `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.bat` plus its same-folder PS1 companion. It targets only NightlyExperimentPlan.json, NightlyQualification.ps1 and Test-NightlyBatchRevision.ps1, with exact-source baseline checks, verified backups, atomic replacement, regression execution and rollback. The package has not yet been run on the laptop. Its Windows PowerShell 5.1 validation is pending.

After the patch: read-only repair preflight; guarded install and regression; Workbench option 2; option 9; option 2 to verify 80 unique Pending jobs; option 10 dynamic preflight. Option 11 remains blocked until the fresh preflight report is reviewed.


## 28. Repeated transient CMD-sized window during repair BAT option 1 — IP-010

The user reports that selecting option 1 in the v0.17.1 sampler-repair BAT causes an apparently blank/invisible CMD-sized window to appear and immediately disappear. This resembles an earlier launcher/window-handoff symptom. The user has not yet established whether the original menu console remains open or whether the transient window is a child process.

Static review: the v0.17.1 BAT launches the explicit Windows PowerShell 5.1 executable directly and synchronously. It contains no `start`, `cmd /c`, `ComSpec`, recursive CMD wrapper or window-style switch. The repair PS1 preflight contains no `Start-Process` or secondary CMD launch. This is not the old recursive ComSpec path. The direct synchronous PowerShell invocation otherwise resembles the v0.17.0 BAT, which previously advanced to PowerShell preflight. The newer BAT has less detailed phase logging and omits the previous per-menu reset of `RESULT`.

The current BAT log is written to `%TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.1_*.log`. It records that option 1 was selected and that read-only preflight started. It records the PowerShell exit code only after the child returns. No log or exit code from this attempt has been provided, so the exact process boundary failure is unresolved. The symptom is recurring but not proven to share the earlier root cause.

**Stop condition:** Do not retry the current v0.17.1 BAT, do not select option 2, and do not build/run the queue. The next reissue must use the previously tested v0.17.0 BAT structure with full stage checkpoints, per-menu result reset, direct synchronous PowerShell invocation only, retained logs and pause-on-error. This corrected launcher must be tested on Windows PowerShell 5.1 before installation is resumed. The reported option 1 is read-only; there is no evidence it modified the plan, builder, test, queue, model/runtime or hardware settings.


## 29. v0.17.2 sampler-repair launcher reissue

The v0.17.1 BAT is superseded. Do not run it again.

A new launcher reissue has been created:
- Apply_LocalAI_NightlyBatchSamplerRepair_Launcher_v0.17.2.bat — the new user-facing entry point.
- Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1 — the unchanged repair engine; keep it in the same folder as the BAT.
- LocalAI_NightlyBatchSamplerRepair_LauncherReissue_v0.17.2.zip — contains exactly those two files.

The BAT was rebuilt from the earlier v0.17.0 wrapper structure. It resets menu/result state on each return to the menu, keeps a direct synchronous call to the explicit Windows PowerShell 5.1 executable, adds distinct pre-call and post-return checkpoints for each operation, writes a unique run log and child-output files under %TEMP%, and pauses before returning to the menu. The wrapper does not label an exit-code-0 repair-engine return as success: cancelling at APPLY can also return 0, so the engine's own report remains authoritative. It contains no recursive CMD/ComSpec wrapper, start command, cmd /c, Start-Process, or PowerShell window-style switch.

Static validation passed for the BAT structure, ASCII/CRLF format, ZIP CRC, exact archive contents, and byte-for-byte archive/source matching. SHA-256 values:
- BAT: bf8c2c07483d0493a93eb32d9404a9531d6afd38ad7945f75e9799a84983efdd
- PS1: eb66df7a8c0b1f615bb614b034ee0f9c16470b41d589ff2af61cbb23558c29af
- ZIP: 4f9c761917d9499f2baf733596ed1bb10c8e79babc1652c16461641ccf1d9dcb

**Validation boundary:** Windows CMD and Windows PowerShell 5.1 execution were not available here. This is a static package validation, not a confirmed runtime fix. IP-010's exact window/process-handoff cause remains unknown.

**Next safe step:** Place the v0.17.2 BAT and the v0.17.1 PS1 together and run option 1 only. Do not run option 2 until option 1 visibly returns to the same console, displays the preflight result, and pauses. If the console disappears, preserve the newest %TEMP%\LocalAI_NightlyBatchSamplerRepair_v0.17.2_*.log and corresponding preflight child-output file. Do not build or run the 80-job queue during this launcher test. Package creation did not alter the live C:\LocalAI workspace.


## 30. v0.17.2 launcher recurrence — STOP

The user reports that v0.17.2 produces the same disappearance/blank CMD-sized-window behaviour as v0.17.1. The reissue did not resolve the symptom. Do not use v0.17.1 or v0.17.2 again; do not select option 2 or proceed with the queue.

Static inspection of the exact v0.17.2 BAT confirms it writes a main log under %TEMP%, records menu and process-handoff checkpoints, and calls the explicit Windows PowerShell 5.1 executable directly and synchronously. It contains no start, cmd /c, ComSpec, recursive CMD wrapper or window-style switch. The unchanged v0.17.1 repair PS1 contains no Start-Process, secondary CMD launch or process-window manipulation. On a normal return from the read-only PowerShell preflight, the BAT should write CHECKPOINT PREFLIGHT 3, display the child-output file, and pause. Thus the reported symptom is not explained by the expected source path.

**No root cause is established.** The next step is evidence collection, not another wrapper rewrite. In File Explorer, enter %TEMP% in the address bar and sort by Date modified. Preserve the newest LocalAI_NightlyBatchSamplerRepair_v0.17.2_*.log and the matching *_preflight_*.txt if present. Do not delete them.

Interpret the main log:
- No main log: BAT did not reach successful log creation, or the temp path is not the location being inspected.
- CHECKPOINT MENU without a menu-return record: BAT reached menu display but the selection stage did not return normally.
- CHECKPOINT PREFLIGHT 2 without CHECKPOINT PREFLIGHT 3: launcher logged the direct PowerShell handoff but did not record control returning.
- CHECKPOINT PREFLIGHT 3: PowerShell returned to the BAT; investigate a separate transient window/process rather than changing the parent wrapper again.

Package attempt was option 1, intended read-only. There is no evidence the repair was installed, the live C:\LocalAI workspace was modified, or the queue was built/run. If another controlled diagnostic is needed, invoke the existing BAT from a Command Prompt opened in the extracted package folder so that the parent console remains available. Do not add another nested cmd /k launcher.


## 31. No fresh v0.17.2 log — bootstrap isolation

The user reports that the latest v0.17.2 attempt created no new diagnostic log; the previous matching log is hours old. In the exact v0.17.2 BAT, the main log is created before menu display, user input, workspace checks, or PowerShell invocation. This makes a PowerShell preflight failure an inadequate explanation. The likely failure boundary is earlier: the BAT may not have executed through its first file-write commands, the launched file may not have been the exact v0.17.2 file, or the expected logging destination may not have been writable/inspected.

Do not use v0.17.1 or v0.17.2 again. Do not produce another repair wrapper with the same process handoff until bootstrap is isolated.

A minimal probe is supplied as LocalAI_BAT_Bootstrap_Diagnostic_v0.1.bat. It uses only CMD built-ins; attempts a log beside the BAT and another in %TEMP%; writes PAUSE_REACHED before waiting for a key and PAUSE_RETURNED after the keypress. It does not invoke PowerShell, launch CMD recursively, access LocalAI, or write to C:\LocalAI. Package ZIP: LocalAI_BAT_Bootstrap_Diagnostic_v0.1.zip. Static format and ZIP checks passed, but no Windows execution has occurred.

Run the probe from a normal writable folder, preferably a newly created folder on the Desktop:
1. Extract the ZIP.
2. Double-click LocalAI_BAT_Bootstrap_Diagnostic_v0.1.bat.
3. Observe whether the console remains open and which log-write statuses it displays.
4. Do not press a key until the status is read; then press a key to close.
5. Check for LocalAI_BAT_Bootstrap_Diagnostic_v0.1.log both beside the BAT and in %TEMP%.

Interpretation: both logs with PAUSE_REACHED prove the BAT reached its pause; PAUSE_RETURNED is written only after the keypress. A single log identifies which destination was writable. No logs means verify exact file/path and launch handling before another LocalAI installer is attempted.

No repair was installed and no queue was built or run. The probe is only a diagnostic isolation step.

## 32. Generic PowerShell handoff confirmed — repair-specific path remains unresolved

The user ran `LocalAI_PowerShell_Handoff_Diagnostic_v0.2` from `C:\\Users\\horst\\Downloads\\Neuer Ordner (4)`. Both tests passed on Windows PowerShell 5.1.22621.4391: inline `-Command` returned exit code 0 and its output marker was found; companion `-File` execution logged PS1 entry and exit, passed a temporary-file write/read check, and returned exit code 0 to the BAT. The parent BAT displayed its final report.

This is positive target-machine runtime evidence that CMD can synchronously launch the configured Windows PowerShell 5.1 executable, invoke a companion PS1 from a path containing spaces, and regain control after both invocation forms. It narrows the issue to the actual repair launcher, its real PS1 arguments/execution path, or a separate window/process. It does not prove the repair PS1 preflight works or explain the previous disappearance. Do not generalise this result into a repair-package pass.

Continue to prohibit v0.17.1 and v0.17.2 repair-launcher use. No repair install, queue build or inference has been reported. The isolated v0.2 diagnostic does not access or modify C:\\LocalAI.

Next: compare the exact v0.17.2 BAT the user ran with the successful v0.2 BAT, paying particular attention to the menu's branch labels/control flow and the exact PowerShell command/arguments. Then build a repair-specific, read-only invocation probe if source inspection does not already reveal a defect. Do not issue another generic wrapper or enable APPLY.

## 33. Repair-specific preflight probe after generic PowerShell handoff passed — IP-015

The exact v0.17.2 BAT and v0.17.1 PS1 were recovered from the user's GitHub upload staging branch `uploaderworkaround`, under `AutomatedUploads/Data/upload/`. Their sizes match the user's upload listing: 9,339 and 25,086 bytes. Exact Git blob SHAs are `8380242130a9b4304b3ed75adba32f5e2c88ebe3` (BAT) and `d691584705b9333b3cecb3c972cdf8b0f73b7b93` (PS1).

The user's isolated v0.2 generic PowerShell handoff test passed on Windows PowerShell 5.1.22621.4391. Static inspection of the actual repair PS1 then confirmed that its `-PreflightOnly` path does not launch another process or manipulate console windows. It validates three target files and candidate content in memory, then exits 0; errors are caught and printed as `REPAIR BLOCKED: ...`, followed by exit 1. The later nested PowerShell process used for regression testing belongs only to the guarded APPLY path and is not reached by option 1.

No source-level defect explaining the reported window disappearance has been identified. The actual preflight command still needs to be run separately from the original menu/subroutine control flow.

A minimal, read-only diagnostic is supplied:
- `LocalAI_SamplerRepair_PreflightProbe_v0.3.zip`
- Contains `Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.3.bat` and its README.
- Requires the unchanged `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.1.ps1` beside the BAT.
- Executes only the exact PowerShell 5.1 `-File ... -WorkspaceRoot C:\\LocalAI -PreflightOnly` invocation used by v0.17.2 option 1.
- No menu, nested shell, regression test, APPLY branch, backup, replacement, queue build or inference.
- Static BAT/ZIP checks passed. Windows execution remains pending.

**Next:** Run the v0.3 probe once and upload the newest matching main `.log` and `_child.txt` files from `%TEMP%`. The before/after checkpoints will establish whether the actual repair script returns to its parent BAT. Do not use v0.17.1/v0.17.2 repair menu options 2 or 3, and do not build or run the queue. No repair is installed; no queue action occurred.

## 34. v0.3 preflight failure diagnosed; ASCII-safe repair engine issued — IP-016

The user's v0.3 isolated probe successfully invoked the actual v0.17.1 repair PS1 and regained control. It returned exit code 1 with: `Patch anchor count for sampler regression coverage was 0; expected exactly one. No files have been written.` The plan and NightlyQualification candidates had been prepared in memory; failure occurred while preparing the regression-test candidate. The main log confirms both before and after call markers. This proves the real script executed and returned normally. The original transient-window symptom was not a generic CMD-to-PowerShell handoff failure.

**Root cause identified:** the v0.17.1 PS1 is UTF-8 without a BOM but uses the non-ASCII multiplication character `×` within the multiline expected-source anchor and replacement. Windows PowerShell 5.1 may decode a no-BOM script using the active ANSI code page, while the target regression script is read separately through .NET `ReadAllText` as UTF-8. The two strings then differ, so the exact patch anchor count is zero. The new-code block also used that character, so simply bypassing the comparison would risk writing mojibake into the regression test.

A corrected engine and read-only probe are now committed to the upload staging branch `uploaderworkaround`:
- `AutomatedUploads/Data/upload/LocalAI_SamplerRepair_PreflightProbe_v0.4.zip`
- ZIP contains `Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.4.bat`, `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.2.ps1`, and `README.txt`.
- Commit: `cf673b87271c4847d16ca55da8fb66d7feb48066`.
- Corrected PS1 is ASCII-only and uses unique ASCII-only insertion anchors. It preserves the original 80-job assertion line and adds the sampler regression checks separately.
- Existing three target Git-blob baselines and the guarded installation, backup verification, atomic replacement, regression and rollback logic remain.
- The BAT runs only `-PreflightOnly`; no APPLY, test-only or queue action is exposed in the probe.

Static source checks confirm both anchors are unique; the BAT's direct invocation, read-only argument, output logs and before/after checkpoints are correct; and ZIP headers, entry CRCs, sizes and central directory records validate. Windows execution remains untested.

**Next:** Use only the v0.4 package, keeping its BAT and PS1 together. Run once, then upload the newest main `.log` and `_child.txt` from `%TEMP%`. Continue to prohibit v0.17.1/v0.17.2 old launchers, APPLY, queue construction and inference until the corrected preflight passes. No files were written by v0.3 and no queue action occurred.
\n\n## 35. v0.4 preflight passed; UTF-8 BOM enforcement added before APPLY\n\n### Confirmed target-machine result: v0.4 read-only preflight (2026-12-24)

The user ran the v0.4 probe on the target Windows installation at 2026-12-24 00:00. Windows PowerShell 5.1 returned normally with exit code 0. All three exact v0.17.0 baselines were recognised, all three candidates were prepared, all eight model-specific speculative sampler definitions had explicit numeric parameters, and both candidate PowerShell scripts parsed. The report ended with `PREFLIGHT ONLY: no files were changed.` The three target Git-blob identities remained: plan `9803c807a182d77cf1e24a2cdcc18f51ee77f19d`, engine `fa629f5b091eca6c8d49acb1f8affa8191d7e9e8`, and regression test `6653ee4644160261d025be3fbc1171b8bdf71464`.

This is a successful read-only preflight only. It did not test the APPLY/write path, install any files, create backups, build or alter the queue, load a model, or run inference.

### Second encoding safeguard caught before APPLY

Reviewing the v0.17.2 write path after the successful preflight exposed a related but distinct Windows PowerShell 5.1 risk: it wrote all candidate files with `UTF8Encoding(false)`. The candidate `Test-NightlyBatchRevision.ps1` retains two multiplication signs (`×`) in an assertion message. Its candidate parses in memory, but if written UTF-8 without a BOM, Windows PowerShell 5.1 may later read that script through the active ANSI code page when invoked with `-File`. The visible assertion text could then be corrupted. `NightlyQualification.ps1` is ASCII-only, but it is still a PowerShell script and should follow one consistent encoding rule.

The new v0.17.3 engine therefore:
- writes both modified `.ps1` files as UTF-8 with BOM;
- reads back the temporary files and verifies the BOM bytes before atomic replacement;
- leaves the JSON plan as UTF-8 without BOM, since JSON consumers explicitly read UTF-8;
- adds regression assertions that the installed `NightlyQualification.ps1` and the running regression-test script both carry the UTF-8 BOM;
- retains the existing exact-baseline checks, backup verification, atomic replacement, regression execution, and verified rollback.

The v0.17.3 repair source itself is BOM-prefixed and otherwise ASCII-only. The regression test, not the read-only preflight, verifies the installed-file BOMs after APPLY. This distinction must remain explicit.

### v0.5 read-only package

The v0.5 probe package is staged on `uploaderworkaround`:
- ZIP: `LocalAI_SamplerRepair_PreflightProbe_v0.5.zip`
- ZIP blob: `5e471da11441a74d6ac114418dd6f8b6012561f2`
- Companion engine: `Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1`, blob `e9875e5f00393f2f21754318315b7d6e3f21c545`
- BAT: `Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.5.bat`, blob `c1ec3bc340623d16257d9e00a6f19cf1d8c72aa2`
- Staging branch head: `db2ec2cfe93c57b24030c19ae313b83164c7c5d0`.

The final ZIP was rebuilt after a packaging check caught an omitted two-byte central-directory field in the first draft. The released archive now has three entries and has been checked for local headers, central-directory records, all local offsets, sizes, CRCs, central-directory boundaries, and EOCD. ZIP size is 31,498 bytes. Do not use any earlier v0.5 ZIP object from the preceding staging commit; the current branch path is the corrected archive.

The BAT invokes only `-PreflightOnly`. Target Windows execution of v0.17.3 is still pending. Do not apply the repair or build/run the nightly queue until this new preflight passes. Following that, issue a separate BAT-first APPLY package with an explicit confirmation prompt; do not ask the user to run a raw PS1 command.
\n

## 36. v0.5 batch-format defect identified; corrected CRLF package issued

## IP-018 — v0.5 BAT used LF-only line endings; v0.6 corrected (2026-12-24)

- **Observed target report:** The user double-clicked the v0.5 probe and reported the same brief CMD-sized window that immediately closed, with no visible preflight.
- **Root cause in the package created here:** The v0.5 BAT was generated with LF-only line endings (93 LF, zero CR). It should have used Windows CRLF. This was directly confirmed by fetching the exact staged BAT blob. This is a concrete packaging defect in our artifact, not evidence of user error or hostile interference. It is a plausible explanation for CMD's failure to process the batch file as intended; Windows execution of the corrected file remains the definitive test.
- **Correction:** v0.6 reuses the same read-only v0.17.3 preflight logic and companion engine, but the BAT is ASCII with 93 CRLF line endings and zero lone LF. The README explicitly warns not to convert line endings.
- **Current package:** `LocalAI_SamplerRepair_PreflightProbe_v0.6.zip`, staging branch `uploaderworkaround`, branch head `e7dce6edcd7ee5e4bf38fadc076ba7a7438fcc29`, ZIP blob `260d64dec5c53f817e43153622f044edc3b0d4b3`, size 31,642 bytes. BAT blob `023be9eee28435d28740cad44d592619a58a140b`. It contains the unchanged BOM-prefixed v0.17.3 engine blob `e9875e5f00393f2f21754318315b7d6e3f21c545`.
- **Package revalidation:** The staged BAT was fetched back and confirmed as CRLF (93 CR / 93 LF / 0 lone LF). The fetched ZIP was decoded and all three local and central records, offsets, sizes, CRCs, and EOCD were checked. The engine still has its BOM and UTF-8-with-BOM write policy. No target Windows execution has yet occurred.
- **Superseded artifact:** Do not use v0.5. Its BAT has LF-only line endings. Use only v0.6 for the next read-only check.
- **Safety:** v0.6 calls only `-PreflightOnly`; it does not apply changes, create backups, replace files, build/change the queue, load a model, or run inference. No LocalAI workspace files have been changed by these repeated probe launches.
- **Next step:** Run v0.6 once, then inspect its main log and child log. If the window still disappears, stop issuing new BATs and switch to a persistent, user-opened Command Prompt diagnostic so the console cannot vanish before the error can be read. Do not APPLY or run the benchmark queue.


## 37. v0.6 double-click still produces a transient window — persistent CMD diagnostic

The user reports that v0.6, which was staged with CRLF line endings and independently re-fetched/revalidated, produces the same brief window disappearance when double-clicked. This confirms the visible launch symptom persists, but does not establish whether the BAT starts, reaches its first logging write, or invokes PowerShell. No new v0.6 log was provided in this report. No evidence points to a failure inside the v0.17.3 repair engine because the process boundary has not yet been observed.

**Stop issuing new BAT/ZIP variants.** The next diagnostic must avoid the disposable double-click console: open the extracted v0.6 folder in File Explorer, focus the address bar, enter `cmd`, then in the persistent Command Prompt run `call "Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.6.bat"`. The existing console should remain available after the batch returns, preserving any parse or runtime error. Capture the complete visible output. This still invokes only the v0.17.3 `-PreflightOnly` path; no APPLY, queue, model or inference action is permitted.

The user previously secured copies of the relevant files. Do not request a new archive upload for this diagnostic. Do not infer hostile interference from repeated launch failures; the prior v0.5 LF-only line-ending defect was confirmed in our own generated file, while the cause of the v0.6 symptom remains unresolved.


## IP-020 — v0.6 CMD parse failure caused by parentheses in extraction path (2026-12-24)

- **Exact target evidence:** The user ran `call "Apply_LocalAI_NightlyBatchSamplerRepair_PreflightProbe_v0.6.bat"` from `C:\LocalAI\Data\upload\Neuer Ordner (3)` in a persistent Command Prompt. The BAT displayed its banner and then Windows CMD returned the German syntax error: `"\Apply_LocalAI_NightlyBatchSamplerRepair_v0.17.3.ps1" kann syntaktisch an dieser Stelle nicht verarbeitet werden.`
- **Root cause:** v0.6 contains parenthesised `IF ... (` blocks. Inside the missing-repair-script block, it expands and echoes `%REPAIR%` without quotes. `%REPAIR%` contains the extraction directory `Neuer Ordner (3)`; CMD parses the expanded closing parenthesis as command-group syntax, terminating the block incorrectly. PowerShell is never started. The error is entirely consistent with the user's exact path and visible stopping point.
- **Correction:** v0.7 removes all parenthesised IF blocks and uses single-line IF/GOTO checks plus labels. It keeps the same fixed workspace, the same BOM-safe v0.17.3 engine, and the exact read-only `-PreflightOnly` invocation. The PS1 remains a companion file beside the BAT.
- **Current package:** `LocalAI_SamplerRepair_PreflightProbe_v0.7.zip`, staging branch `uploaderworkaround`, branch head `866125175620f1ec85a6e859d3d1b49029b6a02a`; ZIP blob `8eef4213414833661c64c75b6ea5c8cb47cba4c2`, size 31,905 bytes; BAT blob `ec0d65203269a2286c857a172c2f58e048f81d06`; companion engine blob remains `e9875e5f00393f2f21754318315b7d6e3f21c545`.
- **Static validation after fetch-back:** BAT has 111 CRLF pairs, zero lone LF, and zero parenthesised IF blocks. The fetched ZIP has three entries and validates local/central signatures, offsets, names, sizes, CRCs, directory boundaries and EOCD. The companion engine is BOM-prefixed and contains the UTF-8-with-BOM output policy.
- **Execution status:** v0.7 has not been run on Windows. It only runs read-only preflight. No APPLY, file replacement, backup creation, queue build/change, model load or inference is permitted yet.
- **Next:** Use only v0.7, extracted to any folder including one with spaces or parentheses. If the error recurs, keep using the persistent Command Prompt and capture the complete output. Do not create another launcher until the result is understood.


## IP-021 — nightly queue build blocked by missing plan DisplayName (2026-12-24)

- The user reported that the v0.8 guarded sampler repair installer completed successfully on Windows. The installer/regression step is therefore user-confirmed passed. No queue was built or executed by that installer.
- The active standalone benchmark queue was reported empty following its earlier successful clear. The user then selected Workbench option 9 (Build nightly qualification queue) and received the Windows PowerShell strict-mode exception: `Die Eigenschaft "DisplayName" wurde für dieses Objekt nicht gefunden`.
- Source inspection confirmed the exact defect: `NightlyExperimentPlan.json` declared `PlanId`, `TargetRunCount=80`, and the expected superseded PlanHash, but omitted the `DisplayName` property. `Build-NightlyQualificationQueue` accessed `$plan.Matrix.DisplayName` directly while constructing the new `NightlyPlan` metadata object. Under StrictMode 2.0, the missing property throws before `Save-StandaloneQueue` is reached. Because the active queue was empty, there was no superseded queue to archive, and no replacement queue was saved.
- `New-LocalAINightlyQueuePlan -CreateLaunchProfiles` executes before that failing line. It may have created the planned model-specific `CONTROL-CTX3072` and `SPEC-A-CTX6144` context variant JSON profiles for eligible models. Those are intended immutable one-factor launch profiles, not queue jobs; the next build validates and reuses matching existing variants.
- Corrective source change: add `DisplayName: LocalAI Nightly Qualification (80 Jobs)` to the plan JSON and add a regression assertion that requires a non-empty plan DisplayName. PR source changes are committed on this draft branch. No queue-engine redesign is required.
- Targeted local hotfix package staged on `uploaderworkaround`: `LocalAI_NightlyPlan_DisplayName_Hotfix_v0.1.zip`. It updates only the plan JSON and regression test; creates SHA-256-verified backups; preserves JSON UTF-8 without BOM and PowerShell UTF-8 with BOM; verifies installed candidates; runs the Windows PowerShell 5.1 regression test; and rolls back changed files on failure. BAT CRLF and ZIP entry CRCs were verified after fetch-back. The hotfix has not yet been executed on target Windows.
- Next: apply the hotfix, close/reopen the Standalone Model Benchmark Workbench, retry option 9, confirm the queue contains exactly 80 jobs with a new PlanHash, then run option 10. Option 11 remains blocked until the current PlanHash preflight is READY or READY_WITH_WARNINGS.


## IP-022 — DisplayName hotfix v0.1 literal-anchor mismatch; structural v0.2 replacement (2026-12-24)

- User ran the v0.1 hotfix. It passed the 80-job target and approved superseded-PlanHash checks, then stopped with `Plan identity anchor count was 0; expected exactly one.` This happens before the APPLY confirmation, backup creation or file replacement. The active queue was not touched.
- The exact local plan bytes were not supplied, so the character-level reason the PlanId line did not match the v0.1 literal anchor is not independently known. The repair engine does parse and reserialize the plan through `ConvertFrom-Json` / `ConvertTo-Json`; relying on an exact source-text line after that transformation was an unnecessary brittle assumption. v0.1 is retired.
- Rebuilt v0.2 uses the already-parsed JSON object: it validates TargetRunCount=80, the approved SupersedesPlanHash, a non-empty PlanId, four model definitions and five launch conditions; it adds DisplayName through `Add-Member`; serializes the object; then reparses and verifies the expected metadata and superseded-plan identity. No exact PlanId line text is required.
- Regression-test insertion uses a unique semantic 80-job assertion regex, not an exact whole-line string.
- Fetch-back static checks: PowerShell companion has exactly one UTF-8 BOM; BAT has 36 CRLF and zero bare LF; ZIP has three entries, verified central directory/EOCD, offsets and per-entry CRC32. Structural simulation against the known no-DisplayName plan (Git blob `5cf175828f17203fd651d3d4e64f6fa762a7354d`) preserved TargetRunCount and SupersedesPlanHash and added the DisplayName. The regression insertion regex matched exactly one expected line in the known test source.
- **Still untested on target Windows:** v0.2 has not yet run under Windows PowerShell 5.1. Do not claim parser/runtime success from these static checks.
- v0.2 package: `LocalAI_NightlyPlan_DisplayName_Hotfix_v0.2.zip` on `uploaderworkaround`. It changes only NightlyExperimentPlan.json and Test-NightlyBatchRevision.ps1, creates verified backups, uses JSON UTF-8 without BOM and PowerShell UTF-8 with BOM, verifies installed candidate hashes, runs the regression test, and rolls back on failure. It does not touch the queue or launch variants.
- Next after v0.2 passes: close/reopen Workbench, retry option 9 (expect 80 jobs and new PlanHash), then option 10. Option 11 remains blocked until READY or READY_WITH_WARNINGS.


## IP-023 — first real nightly benchmark interrupted by missing QueueWaitSeconds (2026-12-24)

The user reported that option 10 preflight completed, but option 11 interrupted on its first real job after Gemma 4 26B A4B loaded and passed runtime/model identity verification. The exception was a strict-mode property-not-found error for `QueueWaitSeconds`. Source review identified the exact defect: `Add-StandaloneQualificationIndexRecord` read `$RunRecord.QueueWaitSeconds` directly, but `Invoke-StandaloneQueueJob` did not create that property on its run record. The evidence-index failure correctly caused a fail-closed batch interruption; this was not a model-load failure.

The old preflight validated launch, smoke inference, context/output budgets, queue identity and cooldown handling, but did not exercise or verify the post-run qualification-index contract. The source repair now calculates `QueueWaitSeconds` from the queued job's `AddedAt` timestamp to job start, stores it on the run record, reads it with `Get-NightlyObjectValue` defaulting to null for legacy records, and adds a source-contract check to option 10 preflight. Regression assertions were added for the field, safe index read and preflight check.

The saved run JSON/text are written before the qualification-index append. The queue attempt checkpoint also stores the run JSON path. Therefore, inspect the first interrupted job's saved attempt record before using option 5 or option 11. Determine from its recorded status, stage completion, runtime stability and final output whether the inference completed and can be reindexed, or whether only that job needs a deliberate retry. Do not clear or rebuild the 80-job queue; the remaining 79 jobs are still Pending unless the local queue shows otherwise.

A guarded BAT-first repair package is prepared as `LocalAI_NightlyQueueWaitSeconds_Hotfix_v0.1.zip`. It targets only `Launcher/Modules/StandaloneBenchmarks/run.ps1`, `Launcher/Engine/Benchmarks/NightlyQualification.ps1` and `Tests/Benchmarks/Test-NightlyBatchRevision.ps1`; creates SHA-256-verified backups; preserves UTF-8 BOM/line-ending state; performs PowerShell parser checks; runs the Windows regression test; and rolls back on failure. It does not touch the active queue, run records, models, launch profiles or runtime. Static preparation and ZIP checks are complete; target Windows PowerShell 5.1 execution remains required. After installation, rerun option 10 so the new source-contract check is included in the current preflight report.


The v0.1 repair package also includes BAT option 3, a read-only inspector for interrupted attempts. It reads the latest attempt's run JSON, checks RunId/QueueJobId/PlanHash identity and reports saved status, stage completion, runtime stability and output-file presence. It does not alter the queue or evidence.

## IP-024 — verified recovery path for the first saved completed nightly run (2026-12-24)

The first option-11 Gemma job completed inference with `Status=Completed`, `StageSuccess=Completed`, `OutputIntegrityStatus=Complete`, `RuntimeStability=Stable`, `BatchDisposition=Continue`, no truncation and a saved final output. The runner then failed while appending the qualification index because `RunRecord.QueueWaitSeconds` was absent. The saved run JSON is written before indexing, so its `EvidenceIndexStatus=NotApplicable` and null `QualificationIndexPath` are pre-index values; they do not by themselves mean the inference was rejected.

A BAT-first package `LocalAI_NightlyQueueWaitSeconds_Hotfix_v0.2.zip` is prepared. It retains the source repair from v0.1 and adds a guarded recovery option. Recovery proceeds only when exactly one queue job is Interrupted and its latest attempt's saved evidence matches the exact RunId, QueueJobId, PlanHash, model, scene and preset; the run is Completed, stage completed, output integrity Complete, runtime Stable, non-truncated with non-empty output; output SHA-256 matches; run text exists; and post-run idle is complete. It then creates verified backups, appends or verifies exactly one qualification-index record, updates the saved run JSON's index status/path, and marks only that queue job and latest attempt Completed. It does not call the model or repeat inference. All other queue entries and IDs remain unchanged. Readback verification and rollback are included.

Package static checks: ZIP CRCs pass; BAT is CRLF-only; PowerShell source is ASCII-only; source insertion anchors match the original PR baseline exactly once. Windows PowerShell 5.1 parsing, source installation and regression execution remain pending on the target machine. The package must first pass BAT option 1, then install via option 2 with APPLY. Run Workbench option 10 again, then use BAT option 4 and type RECOVER only if the displayed candidate identity matches the first saved run. Confirm queue status shows one completed job and 79 pending, then run Workbench option 11. Do not rebuild or clear the queue.


## IP-025 — recovery atomic-replacement path defect (2026-12-24)

The user invoked recovery for the first Gemma benchmark and confirmed the exact RunId/model/scene/preset. Recovery verified the saved inference (Completed, Complete output integrity, Stable runtime, matching output SHA-256), created backups, then failed while replacing the existing run JSON. The recovery transaction restored the active queue and run JSON from verified backups and removed the newly created qualification index. Thus no partial recovery was committed; the first job remains Interrupted and the other 79 entries remain untouched.

The v0.2 recovery helper used `[System.IO.File]::Replace($temp,$Path,$null)`. The v0.3 utility changes this to a unique, valid same-directory replacement-backup path, with cleanup and a local restore attempt on failure, while retaining the outer verified rollback. The source repair itself was already installed: BAT option 2 took the already-patched fast path and ran the regression suite without writing source files. That path deliberately does not request APPLY because no source change is made; v0.3 makes this explicit in its console output and menu text.

Prepared `LocalAI_NightlyQueueWaitSeconds_Hotfix_v0.3.zip`. It is a recovery-utility correction; it does not re-install or modify the active queue, run JSON, qualification index, models, launch profiles or runtime during preflight/verification. BAT option 1 performs read-only candidate/parser checks; option 2 verifies installed source markers and runs the regression test (or asks for APPLY only if source files actually need changing); option 3 is read-only inspection; option 4 performs strict one-job recovery after explicit RECOVER. Archive CRCs pass, BAT line endings are CRLF-only, PowerShell source is ASCII-only, and the prior v0.2 patch source is retained. Target Windows PowerShell 5.1 execution of v0.3 remains pending.

Next: extract v0.3; run option 1, then option 2 and require regression PASS; run option 4 and confirm the same Gemma RunId before typing RECOVER. Verify queue Completed=1, Pending=79, Interrupted=0; then use Workbench option 11. Do not rebuild or clear the queue.
