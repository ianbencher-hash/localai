LOCALAI v0.15.6 - BENCHMARK REVIEW PACKET PACKAGING REPAIR
=========================================================

PURPOSE
-------
This is a packaging correction for v0.15.5. It does not change the benchmark
exporter, pipeline definitions, model profiles, RAG indexes or runtime settings.

ROOT CAUSE
----------
Earlier update archives used the shared C:\LocalAI\UpdatePayload directory.
Extracting a newer ZIP over an older extraction overwrites matching files but does
not remove files that the newer package no longer contains. The v0.15.5 exact
inventory check therefore encountered stale files left by v0.15.2 and rejected
the otherwise valid new payload.

CORRECTION
----------
This package stores its files under the unique path:
  UpdatePayload\Packages\LocalAI_BenchmarkReviewPacket_v0.15.6\

The installer validates only that isolated directory. Older files in the shared
UpdatePayload directory are ignored and left untouched. Do not manually delete the
old UpdatePayload directory; this update does not require cleanup of previous files.
The installer also reports exact missing/unmanifested paths if a future inventory
mismatch occurs. Common Windows Explorer metadata files (desktop.ini, Thumbs.db and
ehthumbs.db) are ignored; all actual payload files remain subject to exact path,
length and SHA-256 checks.

INSTALLATION
------------
1. Extract this ZIP directly into C:\LocalAI, preserving folder structure.
2. Optional preflight-only check:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_BenchmarkReviewPacket_v0.15.6.ps1 -PreflightOnly
3. If preflight passes, run:
   C:\LocalAI\Apply_LocalAI_BenchmarkReviewPacket_v0.15.6.bat
4. Restart LocalAI.
5. Run Pipeline Runner option 10 and confirm Test 23 and Test 25 pass.
6. Use option 11 to generate the review packet.

SAFETY
------
The installer validates the version-specific manifest, all install/reference file
lengths and SHA-256 hashes, exact package inventory, pipeline reference parity and
known destination hashes before making workspace changes. It stages and verifies
all install files, verifies backups before replacement, and rolls back only files
marked immediately before replacement.

VALIDATION LIMITS
-----------------
The package ZIP, CRCs, allowlist, manifest, payload inventory, hashes and static
PowerShell source guards were checked during build. Windows PowerShell 5.1 runtime,
actual installer execution, diagnostics and clipboard integration were not run in
the build environment and must be checked on the target PC.
