# QC Targeted Follow-up 02 — Final source reconciliation

**Document ID:** QC-TF02-01  
**Status:** Authoritative QC assessment of the collected report; private ZIP payload not independently inspected  
**Owner:** Quality Control  
**Last reviewed:** 2026-12-27  
**Source revision:** uploaderworkaround report blob 504bbb9ceab73843f27d5ebeb651c084528444a5  
**Related record:** QC_MASTER_REGISTER.md

## 1. Scope and collection provenance

The user ran the fixed-path, read-only QC Targeted Follow-up 02 collector. Its report states:
- Collected UTC: 2026-12-27T18:40:51.9353040Z
- Workspace: C:\LocalAI
- 26 source files and 2 runtime-state files collected.
- 3 requested paths absent.
- No recursive workspace scan was performed.

This is a targeted collection, not a complete workspace inventory. Source Recovery 01 was also targeted (241 selected files, 478 backup candidates examined), not a complete C:\LocalAI file census. The user has not yet informed PM of the Source Recovery 01 scan method and intends to do so; do not imply that PM already knows.

The published report embeds the selected source text and prints state identity metadata. The accompanying private ZIP contains the full selected payload. QC has not independently inspected that ZIP in this cycle; conclusions below are based on the report text, report metadata and previously published Source Recovery 01 inventory.

## 2. Campaign state and manifest identity

### 2.1 Actual target state

Launcher\State\ExecutionCampaign_v0.5.json:
- Size: 150,795 bytes
- SHA-256: dacae5f3181ff6d107c7417d361c3b45a064374f00139e4a752962d52301fd71
- SchemaVersion: 1
- CampaignId: LocalAI_Execution_Campaign_v0.5
- CampaignVersion: 0.5.0
- Status: Prepared
- JobsCount: 72
- Stored ManifestSHA256: 644de90c5cbf8c664638dde25a79501f911794c6f98b9ecd6a496df20dfbc894
- Stored RunnerSHA256: bd459e3727fca0e07eb98372ab2dc38dee8b2c35ecd0620eca6eec184da9b1d5
- CreatedAt: 2026-12-26T04:24:47.9935514+01:00
- UpdatedAt: 2026-12-26T04:24:47.9946143+01:00

### 2.2 Stored hash is a historical manifest, not the current one

The Source Recovery 01 inventory identifies 644de90c... as the SHA-256 of the historical backup:

C:\LocalAI\Backups\LocalAI_ExecutionCampaign_v0.5\20261227-081834-259\Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json

The same inventory identifies the active installed manifest:

C:\LocalAI\Config\Benchmarks\ExecutionCampaign\ExecutionCampaign_v0.5.json

with SHA-256:

adc84d11fde704bbc909cd4fcf4d3433f5618b9a4e6c8dfb05d1e62c8c5c727c

The active manifest's recorded last-write time is 2026-12-27T07:18:21.8727908Z. The stored state was created on December 26. The stored RunnerSHA also matches the earlier engine backup, supporting that the state was created against the previous source/manifest snapshot.

The active engine recomputes the current manifest SHA and checks it against the stored ManifestSHA256. The rejection is therefore expected and protective.

**QC conclusion:** The mismatch root cause is identified: the state is stale relative to the current manifest revision. This is not evidence of a defective identity check. The correct recovery decision is still open. Preserve the state as historical evidence. Do not reset, overwrite or migrate it without PM/user authorization.

## 3. Atomic JSON dependency load path

The active collected Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1 performs this sequence at startup:

1. Computes ECJsonUtilityPath pointing to Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1.
2. Verifies that the utility file exists.
3. Dot-sources the utility.
4. Verifies Get-Command Write-LocalAIJsonAtomically -CommandType Function succeeds.
5. Loads the manifest and other execution dependencies.
6. Later dot-sources TemporaryProcessorCeiling.ps1.

The processor-ceiling helper's journal-write function calls Write-LocalAIJsonAtomically.

The older dated ExecutionCampaignEngine backup recovered during Source Recovery 01 did not contain this explicit utility load. That older backup generated the false-positive suspicion. The active collected engine contains the required dependency path and function check.

**QC conclusion:** Close the suspected missing atomic-writer dependency as a defect in the active target source. Retain this explicit source-and-function check in any future execution host. Target installation and runtime use of the collected version remain separate evidence stages; this static load-path review does not itself prove successful target execution.

## 4. Qwen35Inference and Qwen4 route

### 4.1 Actual target module

The collected target Qwen35Inference/module.json identifies version 0.2.10. It explicitly lists Qwen4RustingStrataLifecycle.ps1 as a required path. The collected run.ps1 explicitly dot-sources both the Qwen3.6 and Qwen4 lifecycle adapters.

The current module source is therefore materially different from the uploaderworkaround repository snapshot v0.2.9 that QC examined earlier.

### 4.2 Preferred Qwen4 first-feasibility route

The active target source defines the preferred runtime as:

RustingStrata-1.8.9-Vulkan

The Qwen4 model-definition resolver checks:
- Exactly one Swift Qwen4 campaign definition.
- Registry preferred runtime identity and unique runtime candidate.
- Runtime executable relative path and expected SHA-256.
- Both split-GGUF shard identities and first-shard size/hash.
- External PLE path, size and SHA-256 against the runtime registry and initial-pilot profile.
- Initial context 4096, Q8 KV cache, four CPU threads, one parallel request, disk PLE rows and port 8081.

Menu option 22 performs the Qwen4 1.8.9 technical qualification, explicitly including model load, three technical API smoke requests, unload and stop of the exact owned process. Option 23 is the recovery/stop route. The source explicitly marks Qwen4 as unqualified on target pending this work.

**QC conclusion:** A dedicated Qwen4 + RustingStrata 1.8.9 path already exists in the target source. It is the preferred first feasibility route. Its presence is not proof that the target qualification passed.

### 4.3 Separate routes which should not be conflated

- Qwen3.6 experimental RustingStrata build/qualification/start/stop options are a separate Qwen3.6 runtime experiment.
- Qwen4 option 24 prepares PolyStrata v0.2.20-poly.16 for a separate AMD HIP comparison route.
- Qwen4 option 25 runs that separate PolyStrata comparison benchmark.

The PolyStrata route entails a separate toolchain/build/dependency path. It is not a prerequisite for using the Qwen4 1.8.9 lifecycle adapter.

**Inference:** The user's confusion is consistent with the menu presenting several runtime experiments without sufficiently strong separation. The underlying Qwen4 1.8.9 path is already present; the interface and workflow need better distinction.

### 4.4 Missing requested paths

The collector reported these missing paths:
- Launcher\Modules\ExecutionCampaignCenter\module.json
- Launcher\Modules\ExecutionCampaignCenter\run.ps1
- Launcher\Modules\Qwen35Inference\Qwen36SemanticCampaign.ps1

The collected target source instead contains BenchmarkCampaigns and ExecutionCampaign modules. Qwen35Inference v0.2.10 does not list Qwen36SemanticCampaign.ps1 as a RequiredPath and its entry point uses the lifecycle adapters it does contain.

**QC conclusion:** These three collector misses are not established runtime defects. The first two appear to be stale module-name/path assumptions; the third is an obsolete optional file request. Do not create replacement files merely to satisfy a stale collector path list. If the new UI needs these capabilities, specify them by function, not by preserving old folder names.

## 5. Campaign Center caller/callee mismatch remains separate

Source Recovery 01 confirmed that the exact local BenchmarkCampaigns/run.ps1 SHA 8542774611a71f8ff8957b3f171f543fce9c2d01ff89a504cbe4c60fce3d38f0 calls local PipelineRunner with -OpenBenchmarkCampaign, while the paired local PipelineRunner SHA 60b554cc85080cf876bf7e2a221b0f218400e72af85710d08bdeaf7b512ba8d3 declares -CampaignOnly.

This remains a real local caller/callee mismatch for that specific installed pair. It is separate from the ExecutionCampaign engine and Qwen4 lifecycle findings. Do not conflate it with the absent ExecutionCampaignCenter collector paths or use the current repository branch as proof of the installed pair.

For the new release, QC's priority is the shared dispatcher/runner contract and reusable campaign mechanics, not preservation of the old UI menu.

## 6. Updated finding disposition

| QC item | Updated disposition |
|---|---|
| QC-01 Campaign Center caller/callee | Confirmed local source-pair defect; legacy UI path, not a broad runner defect. |
| QC-02 ExecutionCampaign manifest/state | Stale historical state identity confirmed; fail-closed check behaves as intended; migration/reinitialization requires PM/user decision. |
| QC-03 Atomic JSON dependency | Resolved in active collected source; older backup lacked the import. |
| QC-04 Qwen35Inference lineage | Actual target module v0.2.10 recovered in report. |
| QC-05 Qwen4 preparation | Preferred Qwen4 + RustingStrata 1.8.9 path exists; separate PolyStrata AMD HIP comparison is optional; target qualification remains pending. |

## 7. Cross-department implications

1. The new UI should present Qwen4 + RustingStrata 1.8.9 as a distinct unqualified feasibility path, and PolyStrata as a separate optional comparison. Qwen3.6 experimental runtime options should not be visually mixed with Qwen4's default path.
2. The campaign state mismatch is a source/manifest revision transition requiring a controlled archival or migration decision, not an invitation to delete state.
3. Future module dependency manifests should be supplemented by runtime function-presence checks for dependencies that must be dot-sourced.
4. New-release validation must label source presence, CI, target install, runtime verification and semantic qualification separately.

No target files were modified. No state was reset. No installer, runtime, inference or benchmark was executed. No implementation is authorized by this assessment.
