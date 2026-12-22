LOCALAI KESTREL PIPELINE AND RECOVERY CONTEXT UPDATE v0.10.2.4
===============================================================

PURPOSE
-------
Corrects the Kestrel benchmark failure at Ornith's independent audit and the
Recovery Council's own truncation. This release does not weaken the exact
KoboldCpp tokenizer preflight or stop-on-truncation policy.

WHAT CHANGED
------------
1. The shared Pipeline Engine now supports generic workspace-relative reference
   files using placeholders such as {{reference:kestrel_audit_facts}}.
2. The Kestrel pipeline loads a compact authoritative facts reference once.
   Ornith receives that complete reference, DeepSeek's reasoning trace and the deterministic
   calculation packet, instead of receiving the entire scenario a second time.
3. Ornith's output allowance is raised to 1,450 tokens, minimum 650, with a
   concise findings-first audit contract. DeepSeek reasoning handoff is allowed
   up to 950 tokens.
4. Stheno draft/final output budgets are expanded to 1,500 tokens with explicit
   minimum useful outputs. Phi checks the actual prose and provides corrections.
5. RecoveryCase JSON continues to preserve the exact original input, full stage
   checkpoints, source path, prompt and response excerpts. The model-facing
   RecoveryPrompt is now compact: bounded excerpt, decisive stage/token metadata
   and concise previous-stage checkpoint lines. It no longer stuffs large
   checkpoint JSON and a long clipped prompt into every council stage.
6. Recovery Council Ornith stage has a 1,450-token ceiling and concise 300-450
   word audit contract. The exact tokenizer and truncation stop remain enabled.
7. Diagnostics add separate reports for Kestrel reference loading and compact
   recovery-packet/source-preservation tests.

IMPORTANT INTERPRETATION OF THE FAILED RUN
------------------------------------------
- Main Kestrel failure: Ornith received prompt=2439/4096 and output=1050/1050,
  then finish_reason=length. This establishes an output-ceiling truncation; it
  does not prove a model-switch failure or an insufficient context window.
- Recovery Council failure: Ornith received prompt=2932/4096 and output=940/940,
  then finish_reason=length. The council input also contained long, low-value
  excerpts and verbose stage checkpoint data. The new recovery prompt retains the
  original evidence in JSON but provides a compact diagnostic packet to models.

Kestrel calculation verification remains seven deterministic checks. The models
must preserve the nominal/un-calibrated distinction and must not infer causality.
The Kestrel benchmark remains closed-world: no RAG, web facts or reranker are used.

INSTALLATION
------------
1. Stop running pipelines and close the LocalAI main launcher.
2. Extract the update ZIP directly into C:\LocalAI, preserving folders.
3. Optionally run:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.4.ps1 -PreflightOnly
4. Run Apply_LocalAI_KestrelBenchmarkCouncil_v0.10.2.4.bat.
5. Restart Start_LocalAI.bat.
6. Run Pipeline Runner option 10. Review 00_Summary.txt and new reports:
   16_Kestrel_Compact_Audit_Reference.txt
   17_Recovery_Council_Compact_Packet.txt
7. Select Kestrel Shelf Benchmark. Its default input still loads automatically.

The update retains the v0.10.1.2 reasoning-only handoff and the v0.10.2.3 input
binding fix. Do not separately apply earlier v0.10.2.0-.3 Kestrel packages.

INSTALLER SAFETY
----------------
- Exact allowlist and SHA-256 manifest.
- Optional property regression checks.
- Three disposable file transaction tests (overwrite, rollback restore, new file).
- Full staging and staged-hash verification before backups or installation.
- All existing destination backups created and hash-verified before first change.
- Replacement through verified same-directory temporary files and Move-Item; no
  .NET File.Replace call.
- Rollback of touched destinations with hash verification.

VALIDATION STATUS
-----------------
Archive integrity, manifest hashes, exact allowlist, JSON syntax, reference-file
presence, stage references, prompt placeholders, Kestrel calculation plan and
static PowerShell source checks were validated during packaging. This build host
has no Windows PowerShell 5.1 runtime, so preflight execution and live model
behaviour must be confirmed on the target PC. Diagnostics do not load models,
run embeddings, perform reranking, or exercise CPU-heavy tasks.
