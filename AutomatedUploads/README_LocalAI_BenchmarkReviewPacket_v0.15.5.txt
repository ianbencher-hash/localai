LOCALAI v0.15.5 - BENCHMARK REVIEW PACKET AND RELIABILITY REPAIR
================================================================

PURPOSE
-------
This consolidated update repairs reliability diagnostic Test 23, adds a deterministic
Benchmark / Pipeline Review Packet exporter to Pipeline Runner, adds a synthetic
exporter regression test, corrects version labels, and provides a corrected v0.2
manual specialist benchmark specification.

This package does not alter the active Kestrel pipeline definitions, model profiles,
GGUF files, RAG indexes, runtime profiles or compute policy. It preserves the current
Gemma validated Kestrel control, Phi/Phi specialist control and the two Nemotron
experimental variants. Existing archived pipeline definitions and run evidence are
not deleted.

INSTALLATION
------------
1. Stop active pipelines and close the LocalAI main launcher.
2. Extract the ZIP into C:\LocalAI, preserving folder structure.
3. Optional preflight-only check:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_BenchmarkReviewPacket_v0.15.5.ps1 -PreflightOnly
4. If preflight passes, run Apply_LocalAI_BenchmarkReviewPacket_v0.15.5.bat.
5. Restart Start_LocalAI.bat.
6. Open Model-Specific Generation Presets and Pipelines.
7. Run option 10 (diagnostics). Review all FAIL reports before long pipelines.
8. Use option 11 to create a compact review packet and copy its Markdown to clipboard.

WHAT CHANGED
------------
- Test 23 evaluates the four file-existence checks separately, avoiding repeated
  -LiteralPath parameter binding inside one Test-Path invocation.
- Test 23 removes its scratch directory in finally, even when a regression assertion
  fails.
- Diagnostic output folder, individual report header and summary all identify v0.15.5.
- Test 25 runs the exporter against a synthetic fixture. It checks run discovery,
  stage/request settings, pipeline discovery, both output files and prompt/output
  exclusion without starting a model or calling KoboldCpp.
- Pipeline Runner option 11 runs Launcher\Engine\Export-BenchmarkReviewPacket.ps1.
- Exporter writes JSON and Markdown under Logs\ReviewPackets\<timestamp> and copies
  the Markdown report when Set-Clipboard is available.
- The exporter includes RunIds, pipeline/model/profile/preset details, stage status,
  token and timing fields, request-level generation parameters, classifications,
  diagnostics, benchmark scene/source fingerprints, pipeline definitions, archived
  pipeline records, generation profiles, runtime launch settings, hardware metadata,
  error-event archive entries and recent runner errors. The JSON retains up to 30
  runs; the copyable Markdown summarises the 12 most recent to keep it manageable.
- Original/system/expanded/request prompt bodies, full model outputs and reasoning
  traces are excluded from the compact review packet. A sanitized excerpt of up to
  280 characters from each stage output may be included for quick review. Common
  tagged reasoning blocks and key/value or JSON-quoted credential values are filtered
  before excerpts are truncated, including long values crossing the excerpt boundary.
  Windows user-profile paths and endpoint credential strings are redacted. Inspect
  excerpts before sharing externally. The source run archives remain the full evidence record.
- Added Standalone_Specialist_Benchmark_Kit_v0.2, correcting the seven-event/six-event
  contradiction, the 10-point/20-point scoring error, and the prohibition on
  retroactive clock corrections from single later comparisons.

IMPORTANT INTERPRETATION
-----------------------
A completed pipeline status does not mean the output passed quality review. The
exporter extracts metadata deterministically; it does not grade model quality or
create trusted machine-learning training labels. Any future self-learning dataset
must distinguish verified labels, provisional hypotheses and rejected conclusions.

The exporter uses a default limit of 30 unique RunIds. It prefers the record with the
most stage entries; ties are resolved using the newest source-file modification time.
The packet reports how many unique runs were discovered and omitted by the cap. Source
paths and RunIds are included so that full evidence can be retrieved.

INSTALLER SAFETY
----------------
- Exact install/reference file allowlists and SHA-256/length checks.
- Exact payload-to-manifest inventory check; unmanifested or missing payload files
  cause preflight failure.
- Pipeline candidate parity and stage-role/profile checks are retained.
- Known current-source hashes support the v0.15.1 and v0.15.4/v0.15.2 shared-file
  baselines. Unknown modified destinations for any install payload file are not overwritten.
- All payload files are staged and hash-verified before destination backups/writes.
- Destination backups are hash-verified before the first replacement.
- Replacement uses verified same-directory temporary files and Move-Item.
- Rollback restores backups and verifies restored SHA-256 hashes.
- Installer staging files are cleaned after success and after rollback.

VALIDATION LIMITS
-----------------
The package was statically inspected and its ZIP, manifest, hashes, path allowlists,
ASCII PowerShell source files, menu wiring and diagnostic regression assertions were
checked in the build environment. This environment does not contain Windows
PowerShell 5.1 or KoboldCpp. The installer, Test 23/Test 25 execution, Set-Clipboard,
filesystem transaction, and live LocalAI behaviour must still be confirmed on the
Windows machine. Do not interpret static package validation as a successful local
runtime test.
