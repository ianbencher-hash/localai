# C:\LocalAI inventory snapshot

**Snapshot time:** 2026-12-26T14:05:10+00:00  
**Inventory schema:** 0.2.0  
**Source root:** `C:\LocalAI`  
**Repository branch:** `uploaderworkaround`  
**File records:** 543  
**Skipped entries:** 65  
**Aggregate size of inventoried files:** 6,580,009 bytes  
**File modification-time range:** 2026-12-17T17:50:21+00:00 to 2026-12-26T03:27:29+00:00

## Snapshot files

- `LocalAI_C-LocalAI_inventory_2026-12-26_140510Z.json` is the complete inventory manifest, including all 543 file records and all 65 skip records.
- The JSON was read completely, validated, and reserialized as canonical indented JSON for archival. It preserves the parsed inventory data but is not a byte-for-byte copy of the uploaded JSON formatting.
- Original uploaded file: `inventory_20261226_150510_336371.json`, 261,135 bytes, SHA-256 `15451bc31c00478a83ec8082f267b2a5846213c5252777e027abbb91be9d89fb`.
- Git object ID for the archived JSON blob: `6d030fe7468504473929429ab0394154eead9394`.

## What the manifest records

Each file record includes its relative path, size, last-modified timestamp, extension, SHA-256, Git blob SHA-1, comparison status, warning, and selection source. The skip list records the relative path and reason each entry was omitted.

The 543 file records are all marked `not-compared`. This is a point-in-time local inventory, **not a comparison against the repository** and not evidence that local files are current, stale, or safe to replace.

## Scan scope

The collector explicitly included:

- `Launcher/State`
- `Launcher/Modules/ExecutionCampaign`
- `Launcher/Modules/KoboldCpp`
- `Launcher/Modules/PipelineRunner`
- `Launcher/Modules/Qwen35Inference`
- `Launcher/Modules/RuntimeManager`
- `Logs/Benchmarks/InferenceRuntimes`
- `Logs/Benchmarks/InferenceRuntimes/2026-12-26`
- `Logs/Benchmarks/TaskScaleDrift`
- `Logs/Benchmarks/TaskScaleDrift/Checkpoints`

The collector also performed its default scan. The explicit include list does not mean the entire workspace was captured. Skipped entries include excluded directories (including `Config`, `Models`, `Backups`, `Data`, `Applications`, `Temp` and other project/runtime areas), selected archive files (`*.zip`), log files (`*.log`) and token-named files. See the JSON skip records for the exact paths and reasons.

**Important limitations:** this is a metadata inventory, not a file-content archive or complete workspace backup. It does not include the contents of the inventoried files, and paths omitted by the collector are not proven absent from the machine. `E:\RAG` is outside the scan.

## Protected Standalone Workbench v0.17.0 pair observed

The inventory contains both protected pair files with these local SHA-256 values:

| File | SHA-256 |
|---|---|
| `Launcher/Modules/StandaloneBenchmarks/run.ps1` | `2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d` |
| `Launcher/Modules/StandaloneBenchmarks/module.json` | `c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad` |

These match the exact v0.17.0 pair identities already recorded in the Execution Campaign installer policy. This is identity evidence at snapshot time only; it does not authorize changes to either file.

## Handling rules

Treat this as read-only archival evidence. Use it to drive a later path-by-path reconciliation. Preserve configuration, state, logs, benchmark evidence, runtime installations, and user data unless separately reviewed and approved. Do not use this manifest to replace or restore the whole `C:\LocalAI` directory, and do not infer that an omitted path is absent.
