LOCALAI v0.15.7 - BENCHMARK REVIEW PACKET PREFLIGHT REPAIR
=========================================================

PURPOSE
-------
Repairs the v0.15.6 installer preflight. The v0.15.6 exporter already contained
privacy sanitization and clipboard handling, but the installer searched for a
verbatim explanatory sentence that was not present in the exporter source. This
was a false-negative validation failure, not evidence that those functions were
missing.

CORRECTION
----------
The installer now validates the actual implementation:
- sanitization helper and output-excerpt helper exist;
- JSON-quoted and ordinary credential patterns are present;
- credential redaction occurs before excerpt truncation;
- tagged reasoning is removed or treated as private through end-of-output;
- the clipboard command is guarded by command availability and has a fallback.
The separate Test 25 synthetic fixture remains the behavioral regression test for
privacy filtering and bounded output excerpts.

STAGING POLICY
--------------
This update and future patches use their own package-specific staging directory:
  UpdatePayload\Packages\LocalAI_BenchmarkReviewPacket_v0.15.7\
Do not extract multiple package versions into a shared payload directory. Older
package folders may remain beside the current package and are not enumerated by
this installer. The installer validates its own exact manifest inventory.

INSTALLATION
------------
1. Extract the ZIP directly into C:\LocalAI, preserving folder structure.
2. Run preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_BenchmarkReviewPacket_v0.15.7.ps1 -PreflightOnly
3. Install only if preflight passes, using:
   C:\LocalAI\Apply_LocalAI_BenchmarkReviewPacket_v0.15.7.bat
4. Restart LocalAI.
5. Run Pipeline Runner option 10; confirm Test 23 and Test 25 pass.
6. Run option 11 and inspect the Markdown and JSON review packets.

INSTALLER SAFETY
----------------
The installer validates package identity, exact manifest inventory, file lengths,
SHA-256 hashes, reference pipeline parity and known destination hashes before
modifying the workspace. It stages and verifies installation copies, verifies
backups, marks each destination before replacement, and rolls back only marked
destinations in reverse order.

VALIDATION LIMITS
-----------------
ZIP CRC, exact inventory, manifest hashes, source-level implementation checks,
and synthetic stale-package fixtures were validated during build. Windows
PowerShell 5.1 execution, real installation, diagnostics and clipboard integration
were not executed in the build environment.
