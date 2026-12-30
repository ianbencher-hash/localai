QWEN3.6 RPG RESPONSE BUDGET KIT — VERSION 0.1.4
====================================================

Purpose
-------
This is a separate, hash-closed source update for the Qwen3.6 interactive RPG
response-budget and progress implementation. It updates exactly seven files in
the existing Qwen35Inference module. The installed v0.1.3 package, its
Tools\RpgResponseBudget transaction history, and the accepted v0.1.2 package
history are not modified. v0.1.4 uses its own Tools\RpgResponseBudgetV014
backup/transaction namespace.

Default target
--------------
C:\LocalAI

Included changes
----------------
- Qwen3.6 default completion ceiling: 32,768 tokens, dynamically clamped to
  actual remaining context after the 384-token template reserve and 192-token
  safety margin.
- Qwen RPG requires at least 8,192 tokens of visible-response allowance. The
  thinking budget is bounded so it cannot consume that allowance.
- 128K (131,072) Qwen context profile is included as the intended complex-RPG
  target. 16K/32K/64K remain constrained/intermediate profiles, not equivalents.
- QWEN36-THINK-BASE sampler values are read from the live registry and are used directly in the production request body.
- preserve_thinking=true and bounded thinking_budget are sent explicitly.
- Streamed generation shows elapsed time and actual prefill progress when
  RustingStrata exposes it through /slots. Missing optional progress fields are safe.
- An SSE response is accepted only after a terminal finish_reason=stop and the
  [DONE] sentinel. EOF, missing finish reason and finish_reason=length are
  recorded as incomplete; partial chat text is discarded and never reused.
- Finish reason, completion usage, reasoning metadata, HTTP status, response
  hash, context/output budget and available timing telemetry are recorded.
- Empty visible output ending with finish_reason=length is rejected and
  diagnosed as completion-budget exhaustion; no automatic retry is performed.

Install
-------
Extract this ZIP to a writable folder and run Install-BaselineDemo.bat.
The installer, Rollback-BaselineDemo.ps1 and BaselineDemoFilesystem.ps1 must
remain together. The installer updates only the seven manifest-allowlisted
Qwen35Inference module files, verifies all hashes/byte counts and uses a
dedicated Tools\RpgResponseBudgetV014 backup/transaction root. It does not start
RustingStrata, load a model, change runtime settings, download anything, modify
campaign data, or access RAG.

Offline target qualification
-----------------------------
Target qualification is separate from this source/package. The Project Owner
will run it offline on the exact HP OMEN 16-n0033dx before choosing runtime
settings. The 128K profile is a target to test, not a claim that it already
fits or is qualified. Use the separate quality-first operator order:
f16 host KV if safe, then q8, q4, q2 only if justified; keep 64K as an
intermediate fallback. Preserve the current server/model/campaign until the
offline preflight and explicit target plan are ready.

Short-turn usability acceptance
-------------------------------
A representative short ordinary RPG round must remain below 20 minutes.
Progress must remain visible during preparation, prefill, generation,
validation and ledger save. This is a ceiling, not a speed optimization goal.

Rollback
--------
Run Rollback-BaselineDemo.bat from the extracted package folder. Rollback
restores only this package's own transaction under Tools\RpgResponseBudgetV014
and refuses to overwrite files changed since installation. The v0.1.2 package
uses a distinct Tools\BaselineDemo transaction namespace.

Integrity
---------
Before installation, verify the ZIP SHA-256 against the separate .sha256.txt
receipt. The installer independently verifies the manifest, all seven payload
hashes and the shared filesystem guard before making any replacement.
