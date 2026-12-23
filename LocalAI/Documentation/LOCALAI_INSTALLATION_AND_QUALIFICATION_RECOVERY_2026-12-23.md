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
