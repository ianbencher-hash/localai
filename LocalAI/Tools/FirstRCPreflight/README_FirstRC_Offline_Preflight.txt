LOCALAI FIRST-RC STAGE 0 — READ-ONLY OFFLINE PREFLIGHT
=====================================================

Status
------
Source candidate for PM Decision 31 / FRC-IMPL-001.
This is a Stage 0 inventory utility, not a target-validation or release
acceptance tool. It must not be run on the user's workstation until a separate
PM target-validation order and user readiness authorize that operation.

Files
-----
FirstRC_OfflinePreflight.bat
    User-facing launcher. No PowerShell typing is required.

FirstRC_OfflinePreflight.ps1
    Windows PowerShell 5.1 read-only collector.

FirstRC_OfflineArtifactManifest.json
    Exact allowlist for repository-local adapters, configuration files and
    optional sidecar candidates. Qwen model/runtime pins are checked against
    the PM31 expected identities in the collector.

Tests/Test-FirstRC-Preflight.ps1
    Disposable Windows CI tests. Never run against C:\LocalAI.

Output
------
The collector writes timestamped JSON, TXT and LOG files below:
%LOCALAPPDATA%\LocalAI\FirstRC-Preflight-Reports

The output directory is checked to be outside the LocalAI workspace before
it is created. The collector never writes reports into C:\LocalAI.

Status meanings
---------------
Verified:
    The file exists and its SHA-256 matches an explicit expected hash.

Missing:
    The exact allowlisted path is absent.

Mismatch:
    A pinned hash, registry identity, path constraint or required record
    failed validation. Stop and preserve the report.

Unverified:
    The file exists but no accepted expected hash is pinned, or the relevant
    identity/qualification information cannot safely be established.

Not applicable:
    The item is explicitly outside the selected route's dependency set. The
    Qwen3.6 text-only registry entry declares no separate external mmproj/PLE
    sidecar, so that dependency is represented as Not applicable rather than
    guessed from unrelated projector files.

Important distinctions
----------------------
- The Qwen3.6 model expected SHA-256 is
  96b9c0af5c77a4ecaabe3983175112b5ece763261c1ece12b2494b692a70dad7.
- RustingStrata v1.8.9 expected SHA-256 is
  a5947afc4747dee51e3dd86ab2dfbcb212ec3aba84a6e8c799a03814d6ae38a6.
- Only the exact Qwen3.6 filename and the exact RustingStrata 1.8.9 binary
  are verified against those pins. Qwen4 is not included.
- The installed KoboldCpp executable hash/version is recorded as observed
  information. It is not accepted as a baseline without a matching historical
  qualification record.
- The active/historical KoboldCpp model candidate is read only from the
  exact Launcher\State\koboldcpp-port-{configured port}.json record.
  The profile path is derived using the same filename rule as the existing
  KoboldCpp launcher. No model library crawl is performed.
- A state/profile file is evidence of a candidate, not proof that a model is
  presently loaded or qualified.
- Explicit profile template/preset fields are reported only when present.
  GGUF embedded tokenizer/template metadata is not parsed.
- The pinned Qwen3.6 registry declares no separate projector/PLE sidecar for
  the selected text-model candidate. The two known projector paths are
  optional inventory entries only.
- No Qwen4/PLE path is enumerated or inspected.

No-change guarantee
-------------------
The collector:
- reads exact files named in the manifest, the exact config/registry/state/
  profile paths derived from those files, and selected Windows system metadata;
- computes SHA-256 using read-only file handles;
- queries listener metadata for the configured KoboldCpp/Open WebUI endpoints
  and the Qwen runtime endpoint;
- records process identity metadata for exact LocalAI runtime image names and
  processes owning those expected listener ports;
- does not collect process command lines or usernames;
- does not use network APIs or attempt downloads;
- does not start/stop/restart services, processes, runtimes or models;
- does not call KoboldCpp/RustingStrata/LocalAI runtime APIs;
- does not load weights, perform inference or read runtime health endpoints;
- does not change firewall, WFP, ACL, CNG, TPM, power or driver settings;
- does not create/install packages or write into the LocalAI workspace;
- does not inspect Open WebUI databases/data or external RAG data;
- does not inspect or alter the prepared 72-job campaign.

Windows telemetry
-----------------
The collector records Windows build, PowerShell/.NET availability, CPU,
memory, C:/E: capacity/free-space summaries, GPU name/driver/PNP identifiers,
registered Vulkan ICD manifest paths, and availability of Windows GPU counter
sets. It does not sample GPU/CPU temperature or live utilization and does not
start a vendor telemetry client. An unavailable telemetry source is reported
as unavailable/unverified, never interpreted as zero activity.

Readiness
---------
ArtifactAssessment can report Blocked, Setup required, Unverified or Ready
for the narrow file-inventory scope. OverallFirstRcReadiness is deliberately
never promoted to Ready by this collector alone. HGC/P6-A, Broker containment,
WFP ALE no-bypass enforcement, runtime cancellation/lifecycle, semantic
qualification and the 72-hour no-network demonstration require separate
evidence and authorization.

User-facing steps
-----------------
1. Do not run this candidate on the target until PM separately authorizes it.
2. When target use is authorized, extract the kit into the LocalAI workspace's
   Tools\FirstRCPreflight folder.
3. Double-click FirstRC_OfflinePreflight.bat.
4. Wait for visible file-hash progress. Hashing a large GGUF can take time.
5. Keep the report folder intact. Share only after reviewing/redacting any
   locally identifying process SID or path information.
6. Do not treat Unverified as Passed or Ready.


CI kit packaging
----------------
The Windows CI workflow packages the four user-facing files into
FirstRC_Offline_Preflight_Kit.zip. The ZIP contains KIT_CONTENTS_SHA256.json,
which records the byte size and SHA-256 of each of the six payload files.
FirstRC_Offline_Preflight_Kit.sha256.txt is a separate SHA-256/size/source-commit
receipt for the complete ZIP.

When target execution is separately authorized, extract the ZIP's contents
directly into C:\LocalAI\Tools\FirstRCPreflight (or the actual verified LocalAI
workspace's Tools\FirstRCPreflight directory). Do not nest the kit inside an
extra directory: the BAT and its manifest must remain side by side.


Additional Stage 0 records
--------------------------
FirstRC_OfflineInventory_Report_Schema.json:
    JSON Schema for the timestamped preflight report. It defines the
    Verified, Missing, Mismatch, Unverified and Not applicable artifact states,
    plus the no-change guarantee fields.

KNOWN_UNVERIFIED_DEPENDENCIES.txt:
    Source-based record of required target facts that have not yet been
    collected. It explicitly distinguishes unverified from missing and
    lists the later HGC/Gateway/Broker, no-bypass, qualification and full
    offline-bundle dependencies that Stage 0 does not claim to satisfy.
