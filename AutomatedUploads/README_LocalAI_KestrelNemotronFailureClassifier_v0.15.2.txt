LOCALAI v0.15.2 - PIPELINE ERROR EVENT ARCHIVE
=============================================

This is a small engineering update. It preserves all existing model-role and
benchmark pipeline definitions. It adds unique error-event JSON/TXT archives,
attaches event paths to failed run records, and improves the actionable preflight
message when a Runtime Manager launch profile is absent or mismatched.

Install into C:\LocalAI, preserving folders, then run:
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.2.ps1 -PreflightOnly
  C:\LocalAI\Apply_LocalAI_KestrelNemotronFailureClassifier_v0.15.2.bat

No models are loaded and no new benchmark is run by this update. Existing control,
Phi/Nemotron benchmark definitions, run logs, and archived pipeline definitions
remain unchanged.
