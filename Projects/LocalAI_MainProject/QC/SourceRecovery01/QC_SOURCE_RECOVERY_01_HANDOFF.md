# QC Source Recovery 01 — shared handoff

**Prepared:** 2026-12-27  
**Owner:** Quality Control  
**Source workstation:** `C:\\LocalAI`  
**Collection mode:** read-only source collection  
**Branch containing this handoff:** `qc-source-inventory-2026-12-27`  
**Base snapshot:** `uploaderworkaround` at `78f12ed0ecf0d39652a8d175ca1055a05d916875`

## 1. Why this handoff exists

This handoff gives PM and Executioner a shared, machine-readable list of the exact source files selected by QC Source Recovery 01, including their original local paths, sizes, last-write timestamps, SHA-256 checksums and collection reasons.

Use `source_inventory.csv` when checking whether an installer/package whitelist refers to the same local file version. A path match is not enough: compare SHA-256 as well. A hash mismatch means the local file bytes differ from the recorded snapshot, even if the file name and path are identical.

## 2. Important scope limitation

**This is a targeted source-recovery inventory, not a complete inventory of every file under `C:\\LocalAI`.**

The collector selected 241 source/configuration/backup files relevant to the current QC investigation. It examined 478 backup files as candidates and copied no oversized files. The 241 collected entries comprise:

| Top-level source directory | Files |
|---|---:|
| `Backups` | 179 |
| `Config` | 52 |
| `Launcher` | 10 |
| **Total** | **241** |

It intentionally excludes raw benchmark outputs, Logs, model weights, runtime executables, RAG data, credentials and unrelated workspace content. Do not use this CSV as a complete workspace manifest or as evidence that an unlisted file is absent.

The original collector archive contained 243 entries: its README, its original full-detail `source_inventory.csv`, and the 241 selected source files. The CSV published here is a compact derived copy of that inventory. The collector's original `source_inventory.csv` SHA-256 was `8babec33a1897924d5d6d8e53322434cff429e0f42b35c244ac5ad5324379b97` (122,966 bytes). The compact published CSV SHA-256 is `ed44d5cfc7aed71c969c1a717d80ab2bd81dcbc2bba5491a506c013acf626b7e` (70,106 bytes).

## 3. Confirmed exact source recoveries

The collector found all five requested exact SHA-256 targets:

| Source | Recovered local path | SHA-256 |
|---|---|---|
| Earlier TaskScale scene | `C:\\LocalAI\\Backups\\LocalAI_ExecutionCampaign_v0.5\\20261227-081834-259\\Config\\Benchmarks\\TaskScaleDrift\\Scenes\\TaskScaleLadder.json` | `93b15c535c8fd9665a411a45da4f002bd0d420c097c2737b143b5559ea2afb22` |
| Later TaskScale scene | `C:\\LocalAI\\Config\\Benchmarks\\TaskScaleDrift\\Scenes\\TaskScaleLadder.json` | `c75f00b4fdcc98233fb42068d3c6898ec59a58cdff549b5b05decb11e650b504` |
| Earlier SequentialDrift scene | `C:\\LocalAI\\Backups\\LocalAI_ExecutionCampaign_v0.5\\20261227-081834-259\\Config\\Benchmarks\\TaskScaleDrift\\Scenes\\SequentialRpgDrift.json` | `b0c8da82391a4b38c4a5ba591f869224f715f840c11170e147bf38a3fef67908` |
| Later SequentialDrift scene | `C:\\LocalAI\\Config\\Benchmarks\\TaskScaleDrift\\Scenes\\SequentialRpgDrift.json` | `14c0a5b263d27b5de06ab2a626a997a5cfb3d86b010e2a195e8ece1cda53c170` |
| Phi generation profile | `C:\\LocalAI\\Config\\GenerationProfiles\\KoboldCpp\\Phi-4-mini-instruct_PENDING.json` | `71a9c922dd4f03ec78c27a0d016c8cdc338ce324f8899fd1edf282aafd97b070` |

The earlier/later TaskScale and SequentialDrift scene JSON objects are structurally identical. Their whole-file hash differences are attributable to line endings (LF versus CRLF), not different JSON content. Preserve both raw file hashes for provenance; canonicalize line endings or compare parsed JSON when checking semantic scene identity.

The recovered Phi generation profile deliberately defines four separately named preset IDs with identical sampler settings, including `temperature: 0.0`. Its descriptions state that intended behavioural differences come from task/stage prompts rather than different sampler settings. Do not present those four labels as four distinct sampler-condition experiments.

## 4. Confirmed Campaign Center caller/callee mismatch

The local collector recorded:

| File | Local SHA-256 | Relevant behaviour |
|---|---|---|
| `C:\\LocalAI\\Launcher\\Modules\\BenchmarkCampaigns\\run.ps1` | `8542774611a71f8ff8957b3f171f543fce9c2d01ff89a504cbe4c60fce3d38f0` | Calls PipelineRunner using `-OpenBenchmarkCampaign` |
| `C:\\LocalAI\\Launcher\\Modules\\PipelineRunner\\run.ps1` | `60b554cc85080cf876bf7e2a221b0f218400e72af85710d08bdeaf7b512ba8d3` | Declares `-CampaignOnly`; campaign dispatch checks `$CampaignOnly` |

This is a concrete installed caller/callee interface mismatch and is consistent with the reported parameter exception. The earlier inspected PR #16 source pair was not the same source pair as the installed local files. This is a source-lineage mismatch, not proof that the current PR #16 code is itself broken.

The local wrapper invokes `-OpenBenchmarkCampaign`, while the local PipelineRunner does not declare that parameter. The caller/callee pair needs to be reconciled as a single versioned package before installation. This handoff does not authorize an implementation patch.

## 5. Mandatory processor-ceiling requirement for benchmark execution

**Owner requirement recorded from the user (2026-12-27): every benchmark execution path in the next release must apply the temporary 80% maximum processor-performance ceiling. It must not be optional or omitted from a menu/entry path.**

Reason supplied by the user: this HP OMEN configuration has previously reached approximately 100–103°C during demanding workloads, including a prior benchmark workload; the user reports that the 80% ceiling and idle/cooldown pacing have since kept observed temperatures in the low 80s. This temperature history is user-reported, not independently measured by the benchmark archive.

The ceiling is a Windows maximum processor-performance percentage, **not** a wattage/TDP limit and not a processor-utilization percentage. It is primarily a resource/thermal safety policy. It should not be treated as a semantic-quality variable. Record the actual applied AC/DC values and execution telemetry, but assess output quality primarily against equivalent model/runtime/prompt/context/effective-generation settings.

### Implementation requirement for Design and Engineering

The first-release UI/menu may be redesigned, but all benchmark paths must converge on a shared execution boundary that enforces the ceiling. Do not scatter optional per-menu checkboxes or rely on each menu author remembering to invoke the helper. Every supported single-module run, generated campaign and pipeline campaign must pass through the same enforced policy before inference begins.

Minimum behaviour to preserve:
- Read the exact active power-scheme identity and original AC/DC maximum-performance values.
- Apply the requested ceiling (80% default requirement) without relaxing any stricter pre-existing ceiling.
- Persist a recovery journal before changing system settings.
- Read back and verify the applied values.
- Restore and verify the exact original AC/DC values after success and failure; retain safe recovery information if the process exits or crashes.
- Do not overwrite settings that another process/user changed after LocalAI applied its temporary cap.
- Fail closed if an earlier transaction cannot be recovered safely.
- Record requested cap, actual applied values, start/end and restoration outcome with the campaign/run metadata.

The user explicitly leaves the concrete UI and implementation design to the forthcoming UI/Design and Engineering departments. This section records a binding product-owner requirement, not a finished implementation specification.

## 6. Current shared helper

The user uploaded the current helper at:

`https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/TemporaryProcessorCeiling.ps1`

At the time of QC review:
- Branch: `uploaderworkaround`
- Git blob SHA: `351415dc2074b4e32caf4adae11b3fb8fc0c48c2`
- File size: 19,749 bytes

Static source review shows the helper:
- Reads/writes the Windows processor maximum-performance AC/DC indexes.
- Uses an exclusive lock file.
- Writes and reads back a transaction journal before applying changes.
- Preserves any stricter pre-existing AC/DC limit.
- Verifies application and restoration.
- Avoids overwriting settings that changed externally.
- Keeps recovery state when restoration cannot safely complete.

It calls `Write-LocalAIJsonAtomically` when writing the journal. The actual sourcing/reachability of that dependency must be verified in each future execution host before integration. This source review is not Windows runtime validation.

## 7. Existing source paths where ceiling behaviour differs

The scoped local inventory and collector search hits show the current/collected legacy routes are inconsistent:

- StandaloneBenchmarks option 3 invokes jobs without the ceiling.
- StandaloneBenchmarks option 4 uses a user-selected ceiling.
- StandaloneBenchmarks option 11 applies 80% for its nightly path.
- ExecutionCampaign applies the manifest's 80% ceiling and restores it around the campaign invocation.
- The current BenchmarkCampaigns wrapper has no independent ceiling handling.
- TaskScale/SequentialDrift does not itself modify Windows power-plan settings.

These are findings about the collected legacy paths, not a request to preserve their menus. The next release should enforce the policy centrally in the new execution architecture.

## 8. Communication convention for cross-department handoffs

To reduce disagreements caused by unstated assumptions, use explicit labels:

- **Assumption:** something provisionally believed but not yet established.
- **Evidence:** directly observed source, hash, run record, test or user report (identify which).
- **Inference:** interpretation derived from evidence, with the reasoning stated.
- **Unknown:** information not currently available.
- **Requirement:** an explicit owner/PM constraint or accepted project requirement.
- **Recommendation:** QC's proposed handling, not an authorization.
- **Decision:** an explicitly authorized resolution and its authority.

When QC and PM differ on a QC finding, retain both evidence-backed positions for user resolution. PM coordinates consolidated project decisions; the user may also correct or overrule direction after discussion to prevent scope drift.

## 9. Recommended use

- PM: use the handoff to update project context, the source-lineage issue and the next-release requirement set.
- Executioner: use the CSV to compare actual local source hashes with package/installer allowlists and to identify the exact caller/callee versions. Do not treat the inventory as a complete workspace manifest.
- UI/Design and Engineering, when onboarded: preserve the universal processor-ceiling requirement in the new navigation and execution architecture.
- QC: retain the inventory as evidence for Source Recovery 01; later changes require a new dated inventory rather than silently editing these historical checksums.

No local files were changed by this publication. No installer, runtime, benchmark or inference operation was executed.
