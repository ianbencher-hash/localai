LOCALAI v0.15.8 - BENCHMARK REVIEW EXPORTER CARDINALITY REPAIR
================================================================

PURPOSE
-------
Fixes the first real-workspace failure from v0.15.7 option 11 and diagnostic Test
25. Windows PowerShell 5.1 did not expose Count on the exporter value's
PSObject.Properties collection in the way the code assumed.

CORRECTION
----------
- Adds Get-ReviewPropertyCount, which explicitly enumerates PSObject.Properties.
- Records GenerationParameterCount in each stage record.
- Uses the explicit counter for MetadataCoverage.GenerationParameters.
- Extends the synthetic exporter fixture to exercise 0, 1 and multiple generation
  parameters in one run.
- Keeps the raw source logs unchanged and retains the existing privacy protections.
- Option 11 and Test 25 now include the failing exporter source line and stack in error reports.

AUTOMATIC PREFLIGHT
-------------------
The BAT now performs two steps in one invocation:
1. Runs the PowerShell installer with -PreflightOnly.
2. Starts installation only if preflight exits with code 0.

The installer repeats all preflight checks again immediately before staging and
replacing workspace files. This second check protects against state changes between
the BAT's first check and the actual transaction.

INSTALLATION
------------
1. Extract the ZIP directly into C:\LocalAI, preserving folder structure.
2. Run Apply_LocalAI_BenchmarkReviewPacket_v0.15.8.bat.
3. Confirm the automatic preflight passes before installation begins.
4. Restart LocalAI.
5. Run Pipeline Runner option 10. Confirm Test 25 passes.
6. Run option 11 and confirm Markdown and JSON packets are produced.
7. Then run the Kestrel benchmark. Its run record should appear in a new review
   packet even when a model stage fails early.

UPGRADE SAFETY
--------------
- Version-specific payload directory:
  UpdatePayload\Packages\LocalAI_BenchmarkReviewPacket_v0.15.8\
- Exact package inventory, lengths and SHA-256 hashes are checked.
- Existing v0.15.7 hashes for modified destinations are explicitly accepted.
- Reference pipeline files are checked but not overwritten.
- Staging and verified backups occur before destination replacement.
- Rollback visits only destinations marked immediately before replacement.

VALIDATION LIMITS
-----------------
Build-time checks include exact archive inventory, ZIP CRC, manifest consistency,
source-level PowerShell checks, BAT gate checks and the zero/one/many regression
fixture inspection. Windows PowerShell 5.1 runtime execution and live installer,
diagnostic and clipboard execution are not available in this build environment.
