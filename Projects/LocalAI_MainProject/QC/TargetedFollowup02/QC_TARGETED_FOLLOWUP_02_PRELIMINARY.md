# QC Targeted Follow-up 02 — Preliminary findings and recovery request

**Date:** 2026-12-27  
**Owner:** Quality Control  
**Status:** Preliminary source-lineage review; target follow-up still required  
**Repository reference:** uploaderworkaround at commit 78f12ed0ecf0d39652a8d175ca1055a05d916875  
**Related QC master register:** ../QC_MASTER_REGISTER.md

## 1. Why this pass is bounded

This is a targeted follow-up requested by PM. It is not another broad workstation scan and it does not recertify the old menu. It focuses on:
1. launcher and dispatch entry points;
2. Qwen35Inference source lineage and Qwen4 lifecycle dependencies;
3. ExecutionCampaign manifest/state identity;
4. where Write-LocalAIJsonAtomically is defined and loaded.

Source Recovery 01 was a targeted scan of 241 selected files, not a complete C:\LocalAI inventory. The user has not yet told PM how that collection was produced and intends to explain that in the next PM communication. QC must not imply PM already knows.

## 2. Launcher and dispatch chain

### 2.1 Current repository snapshot

Evidence at uploaderworkaround commit 78f12ed0ecf0d39652a8d175ca1055a05d916875:

| File | Git blob SHA | Size | Finding |
|---|---|---:|---|
| LocalAI/Start_LocalAI.bat | a4a828eb45f80d87d1ef9a8c3b16411caf5a8ef1 | 673 | Starts powershell.exe with Launcher/Core/Launcher.ps1. |
| LocalAI/Launcher/Core/Launcher.ps1 | eed682bfc9f564fae95204145f4e55776704accf | 11,123 | Dynamic module discovery via folders containing module.json; verifies EntryPoint and RequiredPaths, then invokes selected module entry point with WorkspaceRoot and ModuleRoot. |

The launcher checks RequiredPaths for existence to show module readiness. That check is not a PowerShell dot-source/import and does not load functions from those paths.

### 2.2 Confirmed local Campaign Center mismatch from Source Recovery 01

| Local file | SHA-256 | Actual interface |
|---|---|---|
| Launcher/Modules/BenchmarkCampaigns/run.ps1 | 8542774611a71f8ff8957b3f171f543fce9c2d01ff89a504cbe4c60fce3d38f0 | Calls PipelineRunner using -OpenBenchmarkCampaign. |
| Launcher/Modules/PipelineRunner/run.ps1 | 60b554cc85080cf876bf7e2a221b0f218400e72af85710d08bdeaf7b512ba8d3 | Declares and dispatches -CampaignOnly. |

**Finding:** This exact local caller/callee pair has a parameter mismatch and explains the user's reported parameter exception. The earlier inspected PR #16 source pair was different. This is a source-lineage mismatch; it is not evidence that the newer GitHub source pair has the same defect.

### 2.3 Current GitHub branch has a different contract

At uploaderworkaround commit 78f12ed0ecf0d39652a8d175ca1055a05d916875, LocalAI/Launcher/Modules/PipelineRunner/run.ps1 has Git blob SHA 051e11eac46103b1a7178900c2cee48fc639bc4b and declares -OpenBenchmarkCampaign, then dispatches to Invoke-PipelineBenchmarkCampaign when that switch is true.

**Inference:** The current branch source and the recovered installed/local source are different revisions. The exact local launcher/module sources are requested again in Targeted Follow-up 02 so this relationship can be reconciled without relying on branch assumptions.

## 3. Qwen35Inference source lineage

### 3.1 uploaderworkaround snapshot

Current Qwen35Inference directory at the same branch/commit contains:

| File | Git blob SHA |
|---|---|
| module.json | 889c4259d796c6583d90e1e39043929911cd2c8e |
| run.ps1 | 660e65680824c610f0f5d0442fec9eae7c1457ea |
| RustingStrataLifecycle.ps1 | 0761f2eec4de65fef431e3ca79fccd8c2fa161e9 |
| Qwen36SemanticCampaign.ps1 | 4116a94cb71368f3f516ead4fc065d894a622d45 |
| Hash_Qwen36Model.ps1 | c6043eede92ab2eaf6c4108baf9e0d8808d692c5 |
| Start_Qwen36SemanticPilot.bat | cfb12fd519bd3f71a578e10748f33ae59fe4d352 |

The module manifest is version 0.2.9 and declares dependencies including Qwen3.6 semantic campaign support, ResourceSampling and Build_RustingStrataExperimental.ps1. The entry point dot-sources RustingStrataLifecycle.ps1.

The run.ps1 source exposes 21 menu options in this repository snapshot. It contains:
- RustingStrata 1.8.8 stable operations;
- separate experimental RustingStrata build/qualification/start/stop/benchmark actions;
- RustingStrata 1.8.9 download/qualification/start/API-smoke/unload/benchmark operations;
- optional llama.cpp routes and status checks.

This is a source observation, not proof that the target workspace has the same 21-option menu.

The branch's active Qwen35Inference directory does not contain Qwen4RustingStrataLifecycle.ps1. A historical local backup recovered in Source Recovery 01 does contain that adapter (local backup SHA-256 9f1dcecc67eab0d21faa76a39b3938ce1c08a35ec3e12c92f03ba22a3b7e73a9), but this is not proof of the current installed file.

### 3.2 What remains unknown

Source Recovery 01 did not collect the active local Qwen35Inference module files. It contains dated backup copies, including a Qwen35Inference run.ps1 with SHA-256 bed63d37a91b642ee320bfb7d26b1d4aaaff2a332cfc644f7b29efa280dc82b2 and a Qwen4 lifecycle adapter from that backup.

The active target module's exact version, menu, Qwen4 lifecycle file and installer/build dependencies remain unknown.

**Next action:** Targeted Follow-up 02 collects the active Qwen module manifest, run.ps1, RustingStrataLifecycle, Qwen4RustingStrataLifecycle, semantic campaign helper, model hash helper, plus Qwen runtime registry and download/experimental build scripts.

**Scope note:** QC should evaluate the runtime/lifecycle mechanics needed by the next architecture. It should not spend effort certifying legacy menu numbers that the redesign will replace.

## 4. ExecutionCampaign manifest and state identity

The Source Recovery 01 current manifest was:

- Path: Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json
- SHA-256: adc84d11fde704bbc909cd4fcf4d3433f5618b9a4e6c8dfb05d1e62c8c5c727c
- SchemaVersion: 1
- CampaignId: LocalAI_Execution_Campaign_v0.5
- CampaignVersion: 0.5.0
- Status: Staged_NotApproved
- ExecutionPolicy records ProcessorMaximumPerformanceCeilingPercent = 80, RestoreExactPriorProcessorCeiling = true, serial execution, fresh requests, and per-job checkpoints.

The recovered dated backup of ExecutionCampaignEngine.ps1 has SHA-256 bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5. It uses:
- manifest: Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json;
- state: Launcher/State/ExecutionCampaign_v0.5.json;
- comparison fields: SchemaVersion, CampaignId and ManifestSHA256.

When any of those identity fields differ from the loaded manifest, it throws:
“Existing execution campaign state belongs to a different manifest version. It was not overwritten.”

**Unknown:** The actual Launcher/State/ExecutionCampaign_v0.5.json was not in Source Recovery 01. We therefore do not know its SHA-256, SchemaVersion, CampaignId, stored ManifestSHA256 or RunnerSHA256. The exact reason for the user's state mismatch cannot be proven without that state file and the current active engine.

Targeted Follow-up 02 collects the exact state JSON privately and emits only selected identity fields/hash into its report. The original state must not be reset or modified during collection.

## 5. Atomic JSON dependency load trace

### 5.1 Definition and known caller

The current uploaderworkaround source defines function Write-LocalAIJsonAtomically in:

LocalAI/Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1

Git blob SHA: 4e75a7de153a998c44c3967e577c90d4e0f2a7a5  
Definition line: 184

The TemporaryProcessorCeiling.ps1 source linked by the user:
- URL: https://github.com/ianbencher-hash/localai/blob/uploaderworkaround/TemporaryProcessorCeiling.ps1
- Git blob SHA: 351415dc2074b4e32caf4adae11b3fb8fc0c48c2

calls Write-LocalAIJsonAtomically when writing the processor-ceiling recovery journal.

### 5.2 Proven StandaloneBenchmarks load chain

LocalAI/Launcher/Modules/StandaloneBenchmarks/run.ps1:
- checks that StandaloneBenchmarkUtilities.ps1 exists;
- dot-sources PipelineEngine.ps1;
- dot-sources StandaloneBenchmarkUtilities.ps1;
- dot-sources TemporaryProcessorCeiling.ps1;
- then dot-sources RuntimeManager.

Therefore StandaloneBenchmarks has an explicit load path for the atomic writer before using the processor-ceiling helper.

### 5.3 ExecutionCampaign load chain recovered so far

The local ExecutionCampaign/module.json collected in Source Recovery 01 lists StandaloneBenchmarkUtilities.ps1 under RequiredPaths. That property only asks the launcher to check path presence; it does not load the utility.

The local ExecutionCampaign/run.ps1 (SHA-256 81ba347fa2561adb8fbc83855160b927b0cc76c3a4900502f359d0601c1b7840) dot-sources ExecutionCampaignEngine.ps1 with WorkspaceRoot.

The recovered dated backup of ExecutionCampaignEngine.ps1:
- dot-sources PipelineEngine.ps1;
- dot-sources RuntimeManager/run.ps1;
- dot-sources TemporaryProcessorCeiling.ps1 if present;
- dot-sources ThermalPacing.ps1;
- does not dot-source StandaloneBenchmarkUtilities.ps1;
- defines a separate Write-ECJson function for campaign state, but that is not Write-LocalAIJsonAtomically.

Inspected PipelineEngine and RuntimeManager backup candidates did not define Write-LocalAIJsonAtomically.

### 5.4 Preliminary conclusion

**Inference:** The recovered ExecutionCampaign load chain does not prove that Write-LocalAIJsonAtomically is loaded before TemporaryProcessorCeiling.ps1 is used. RequiredPaths presence alone does not satisfy this dependency. If the active engine matches the recovered backup, the processor-ceiling helper may reach an undefined function when it tries to write the recovery journal.

**Unknown:** The active local ExecutionCampaignEngine.ps1 was not included in Source Recovery 01. This prevents a definitive statement about the active target load chain.

**Next action:** Targeted Follow-up 02 captures the active engine, helper, StandaloneBenchmarkUtilities, PipelineEngine, RuntimeManager and ExecutionCampaign module. QC will inspect all definition sites and dot-source/import paths and then report whether this is a confirmed missing dependency or whether the active engine contains a different loader.

## 6. Targeted Follow-up 02 collector

The collector uses a fixed allowlist of relevant source/configuration/state paths. It does not recursively scan C:\LocalAI, execute any collected source, start runtimes, load models, run inference, run benchmarks or alter power settings.

Expected outputs:
- QC_TARGETED_FOLLOWUP_02_REPORT.md — source text bundle, missing-path list and selected state identity summaries;
- source_inventory.csv — requested path, presence, size, last-write UTC and SHA-256;
- private ZIP — exact selected source files and runtime-state JSON files.

The ZIP may contain process IDs, machine-local paths, campaign RunIds and operational metadata. It must remain private unless separately reviewed. The Markdown report should also be reviewed before any public GitHub upload.

## 7. Current disposition

- Campaign Center parameter mismatch: local pair confirmed; current GitHub branch has a different compatible interface.
- ExecutionCampaign state identity: not established; awaiting exact local state JSON.
- Atomic writer load chain: StandaloneBenchmarks proven; ExecutionCampaign chain appears incomplete in dated backup but active engine still required.
- Qwen35Inference target source lineage: awaiting exact active local files.
- Qwen4 experimental/stable lifecycle question: awaiting exact active local dependencies and state.

No implementation, target modification, state reset, runtime operation, model inference, benchmark execution or PR merge was performed in this follow-up.
