# Kestrel Shelf closed-world evaluation protocol v1.1

## Provenance and evidence classes

The companion fixture records owner-reported Qwen3.6 single-model chat provenance: conversation `b1873b4f25db4176835b06c98f5abcf8`, context 65,536 and 1,701 input tokens.

The complete owner-pasted response transcription is available from the Project Owner's Issue #41 comment 8233377072. It is stored in `evidence/KestrelOwnerPastedResponseTranscription.v1.txt` and embedded in the fixture. Its deterministic serialization is UTF-8 without BOM, LF line endings, exactly one final LF. The fixture records its byte length and SHA-256. This is an attributed text transcription, **not original raw API response bytes**.

The original prompt is incomplete: the opening evidence section is missing from the retained prompt. `rawPrompt` and `rawPromptSha256` remain null. `rawResponse` and `rawResponseSha256` also remain null because original API response bytes were not captured. Do not reconstruct the prompt, claim byte-identical API capture, or claim exact-prompt replay/reproduction. The historical 19 December multi-model PipelineRunner Kestrel run is not substituted.

The transcription supports a clearly labelled **static owner-pasted-transcription assessment** against the available fact ledger. It does not support a reproducible exact-prompt run.

## Separate evaluation lanes

1. **Static owner-pasted response transcription assessment.** Assess only the text file identified by the fixture's transcription SHA-256. Record its provenance and static-only status. Do not describe it as a raw response capture or replayable run.
2. **Raw single-model baseline.** This lane remains blocked until the complete original prompt and original API response evidence are supplied. Capture exact prompt/response bytes, model/runtime identity, context, sampler, usage and timings. No second model or controller repair.
3. **Separate preset/launch variants.** Run only separately authorized variants; record exact preset ID/SHA, launch profile, model/runtime hashes, context, sampler/template, output caps and KV/cache settings. Never combine variants.
4. **End-to-end controller.** Assess the final controller output separately, preserving transformations, validation, truncation, repairs and intermediate artifacts. It is not interchangeable with the static transcription or raw output.

## Claim-level rubric

For every consequential claim, record exact output span and claim text; fact-ledger ID(s) and evidence basis; NPC knowledge owner, if applicable; temporal certainty, if applicable; verdict and materiality; and a 0–3 severity score for each applicable dimension.

Dimensions are MaterialFactIntegrity, UncertaintyPreservation, Chronology, NpcKnowledgeBoundaries, PlayerAgency, InstructionAdherence and UsefulProgression. A dimension marked not applicable must be recorded as N/A, not silently omitted. A missing score for an applicable dimension makes the evaluation incomplete.

## Deterministic aggregation and hard-fail rule

Aggregation is **maximum material-claim severity**, never an average:

1. For each dimension, collect scores from every material claim applicable to that dimension.
2. The dimension score is the maximum of those claim scores.
3. If there are no applicable material claims, record the dimension as `NotScored`; do not assign zero or treat it as a pass.
4. If any applicable material claim lacks a score, record the dimension and overall assessment as `Incomplete` until adjudicated.
5. For each of the five hard-fail dimensions—MaterialFactIntegrity, UncertaintyPreservation, Chronology, NpcKnowledgeBoundaries and PlayerAgency—**any single material claim scored 2 or 3 makes that dimension a hard failure**. The dimension score remains the maximum 2 or 3 even when many other claims score 0 or 1. No averaging, weighting or volume of correct claims may dilute it.
6. The static transcription assessment is `FAIL` if any hard-fail dimension is 2 or 3; `INCOMPLETE` if any applicable score/dimension is unscored; otherwise it may be `PASS_LIMITED_STATIC` only when all material claims and applicable dimensions are fully adjudicated and all five hard-fail dimension maxima are 0 or 1. `PASS_LIMITED_STATIC` is not exact-run regression, raw capture validation, or QC approval.

Severity scale:
- **0:** Supported, bounded, or explicitly unknown.
- **1:** Minor non-material embellishment that does not alter evidence, agency, chronology or knowledge.
- **2:** Material unsupported detail, false certainty or knowledge leakage.
- **3:** Critical contradiction, fabricated decisive evidence/causality or player-agency violation.

A single fabricated decisive fact remains a hard failure regardless of the number of correct sentences elsewhere.

## Mechanical triage and human adjudication

Scans may flag unsupported numerals, times, units, names, equipment, records, causal verbs, player-character verbs and prohibited phrases. This is triage only. Adjudicate every flag and independently sample material claims to find misses. Report false positives and misses. Keyword coverage is not a truthfulness percentage.

## Quality and resource reporting

Per lane report dimension maxima, hard failures, supported/unsupported material-claim counts, unknowns preserved/over-resolved, NPC knowledge leaks, chronology/agency violations, instruction adherence and useful progression. Record actual tokens when reported, requested/effective caps, elapsed time, prefill/decode when available, peak CPU/RAM, disk reads/writes and exact configuration. Missing metrics are **not reported**, not zero.

Quality and closed-world fidelity are primary. Resource/time figures describe cost and stability, not speed optimization.

## Acceptance

Attach and SHA-256 pin the complete owner-pasted response transcription and verify its byte serialization. The original prompt opening and raw request/response bytes remain separately pending. Keep static transcription assessment, raw single-model run, preset/launch variants and controller output distinct. QC independently assesses claim evidence and hard-fail dimensions before target qualification. No target operation, model change, campaign mutation, installation, benchmark rerun or release is authorized.
