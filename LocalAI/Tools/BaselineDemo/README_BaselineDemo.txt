LOCALAI BASELINE QWEN RPG DEMO KIT
==================================

Package version: 0.1.4

Purpose
-------
This is a source package for the baseline Qwen RPG demonstrator. It includes a
shared backend-neutral campaign core and TurnRequest/TurnResult contract, a Qwen
adapter, and a two-role serial legacy PipelineRunner adapter. It updates thirteen
allowlisted payload files across the Qwen35Inference module, Launcher Engine,
PipelineRunner adapter and one RPG pipeline definition. It does not install
runtime binaries, models, drivers or external dependencies.

Default target
--------------
C:\LocalAI

Install
-------
Extract this ZIP to a writable folder and run Install-BaselineDemo.bat.
The installer and BaselineDemoFilesystem.ps1 must remain together in the
extracted package directory. The installer verifies:
- package ID/version, source-commit format and the package manifest;
- the SHA-256, byte count and source-commit Git blob ID of every one of the thirteen compatibility payload files;
- the shared filesystem-guard support-file hash;
- existing Qwen module prerequisites before creating a transaction.

It then creates verified backups and staged copies before durably writing a
Prepared transaction. It changes transaction state to Installing before the
first target replacement and commits per-file progress after each replacement.
A transaction and its verified backups are retained under:

  <WorkspaceRoot>\Tools\BaselineDemo\Backups\<InstallId>


Windows PowerShell 5.1 launch compatibility
-------------------------------------------
The installer is an advanced script launched by its package BAT through
powershell.exe -File. Windows PowerShell 5.1 does not reliably populate
$PSScriptRoot while binding default values for advanced scripts invoked through
-File (PowerShell issue #4688). The PackageRoot parameter therefore has no
$PSScriptRoot-based default. After script execution begins and the installer
path has been bootstrap-validated, an omitted PackageRoot is set to that exact
installer directory. An explicitly supplied PackageRoot remains supported and
is still required to resolve to the installer and shared-guard directory.

The v0.1.4 package adds the exact Qwen InteractiveLease component to the shared RPG campaign core, common turn/result
contract, legacy two-role adapter and pipeline definition. The Qwen campaign
store and RPG path use compatibility wrappers over the shared canonical
ledger. Domain events remain backend-neutral; model, runtime, role, context,
timing and token usage are stored separately in an execution journal.

State machine
-------------
Prepared
  All required backups and staged package bytes exist and have been hash-verified.
  No target replacement has started.

Installing
  The replacement loop has started. Each target is either still exactly its
  recorded pre-install bytes or exactly its installed package bytes. A crash
  after a replacement but before its progress update is resolved by comparing
  the target's bytes/hash to those two recorded states.

Installed
  All thirteen replacements and post-install module prerequisites were verified.

RollingBack
  Recovery has preflighted all thirteen target states and all original backups.
  Restoration/removal proceeds idempotently, with durable per-file progress.

RolledBack
  Every pre-existing file is restored byte-for-byte and every file introduced
  by the package is absent. The transaction and original backups remain.

Recovery / rollback
-------------------
Run Rollback-BaselineDemo.bat. By default it discovers unresolved Prepared,
Installing or RollingBack transactions. Exactly one unresolved transaction is
recovered automatically. If multiple unresolved transactions exist, recovery
stops and requires an explicit InstallId instead of guessing.

When there is no unresolved transaction, the latest transaction is selected
only if it is Installed. Repeating recovery for the latest RolledBack transaction
is a safe no-op. To recover a specific transaction, use:

  -WorkspaceRoot "C:\LocalAI" -InstallId <32-hex InstallId>

Recovery validates the entire transaction record before reading backup bytes or
changing targets. It requires the exact package ID/version, schema, source SHA,
workspace, transaction-directory identity and thirteen unique allowlisted paths.
Backup-relative paths must exactly mirror their allowlisted target path beneath
that transaction's original directory. Every original backup is checked by
SHA-256 and byte count. Targets must be demonstrably in their recorded original
or installed state. Any third/unrecognized state stops before target mutation.

Original files are restored byte-for-byte. Files introduced by the package are
removed only when their bytes still match the installed payload. Repeated recovery
uses the durable transaction and current file hashes to avoid reapplying completed
operations. Backups are not deleted by rollback.

Filesystem protection and threat model
--------------------------------------
The installer, rollback and shared helper walk each path component from its
filesystem volume root and fail closed when an existing component is a reparse
point. This includes junctions and detectable file/directory symbolic links in
the package, workspace, backup, transaction, staging, restore and target paths.
Directories created by the installer are checked before creation and rechecked
after creation. Relevant path chains are rechecked immediately before reads and
mutations. The PowerShell/.NET path-based APIs used here cannot provide a fully
race-free guarantee against a concurrent same-user reparse-point swap between
the final check and the filesystem operation. The implementation therefore
rejects every detectable reparse component and documents the remaining
time-of-check/time-of-use race; it does not claim handle-relative or race-free
filesystem containment.

Transaction identity includes an unkeyed consistency digest over immutable
transaction identity and the exact file records. It detects accidental or
partial metadata edits. It is not a digital signature or authentication token.
A same-user actor who can rewrite both transaction metadata and backup bytes can
recompute unkeyed hashes. The enforcement property is narrower and explicit:
malformed or altered metadata cannot choose a path outside the exact thirteen-file
allowlist, another transaction directory, or another workspace, and backup
bytes must match the selected transaction's recorded values. This package does
not protect against a fully privileged or malicious same-user actor replacing
the installer, helper, transaction and backups together.

Test-only hard-interruption failpoints are unavailable during normal operation.
They require both the explicit hidden TestMode invocation and the isolated
LOCALAI_BASELINE_DEMO_TEST_MODE=ENABLED environment flag. They are exercised
only by the Windows PowerShell 5.1 CI test harness.

Scope and preservation
----------------------
No runtime is started or stopped. No inference, WFP/firewall, driver, device,
power, ACL, certificate, or target qualification operation is performed.
Open WebUI, E:\RAG, model/runtime binaries, runtime registries, benchmark
manifests, historical runs and the prepared 72-job campaign are outside the
payload. The package retains the existing Qwen runtime and chat paths and adds
the shared campaign core and adapters; the Qwen campaign store and RPG file are
compatibility layers over the shared canonical ledger.

The SHA-256 values in manifest.json and the external receipt verify byte
consistency, not publisher authenticity. Keep the external SHA-256 receipt
generated by CI alongside the downloaded ZIP. Do not use a modified or
partially extracted package.

Target qualification
--------------------
The 4K Qwen context profile is the known target-demonstrated fallback. 8K, 16K,
32K and 64K are experimental or provisional and have not been target-qualified
by this source package. 16K is the provisional RPG profile. Runtime/profile
restart and any target test require the separate PM authorization and user
readiness gate.

This source package is not a release or a claim of First-RC acceptance. The
rejected v0.1.0 artifact remains immutable historical evidence and must not be
installed.
