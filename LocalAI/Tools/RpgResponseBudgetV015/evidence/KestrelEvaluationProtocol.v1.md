# Kestrel Shelf closed-world evaluation protocol v1.0

## Provenance
Fixture records owner-reported Qwen3.6 single-model chat provenance: conversation `b1873b4f25db4176835b06c98f5abcf8`, context 65,536, input 1,701. Exact raw prompt and response were not present in the accessible implementation archive. Raw capture remains pending. The historical 19 December multi-model PipelineRunner run is not substituted; exact-run regression cannot be claimed until the owner capture is attached and hashed.

## Separate evaluation lanes
1. **Raw single-model baseline:** exact owner prompt sent once to Qwen; capture prompt/response bytes, model/runtime identity, context, sampler, token usage and timing. No second model or controller repair.
2. **Separate preset/launch variants:** only separately authorized variants; record exact preset ID/SHA, launch profile, model/runtime hashes, context, sampler/template, output caps and KV/cache. Never combine variants.
3. **End-to-end controller:** assess controller final output separately; preserve transformations, validation, truncation, repairs and intermediates. Not interchangeable with raw output.

## Claim-level rubric
For each consequential clause record output span, claim, ledger fact ID, NPC knowledge owner, time certainty and verdict. Score 0–3 for material fact integrity, uncertainty preservation, chronology, NPC knowledge boundaries, player agency, instruction adherence and useful progression. A 2 or 3 in any first-five dimension is a hard fail; record 1 as minor deviation. Cite exact output span and fact ID.

## Mechanical triage
Scans may flag unsupported numerals, times, units, names, equipment, records, causal verbs, player verbs and prohibited phrases. Triage only. Adjudicate flags and independently sample material claims for misses. Report false positives and misses. Keyword coverage is not truthfulness.

## Quality and resource reporting
Per lane report scores, hard failures, supported/unsupported claims, unknowns preserved/over-resolved, NPC leaks, chronology/agency violations, instruction adherence and useful progression. Record actual tokens when reported, requested/effective caps, elapsed time, prefill/decode, peak CPU/RAM, disk I/O and exact configuration. Missing metrics are **not reported**, not zero. Quality is primary; resources are descriptive, not a speed optimization target.

## Acceptance
Attach and SHA-256 pin the exact owner prompt/response and verify conversation/context/input metadata. Keep raw and controller result separate. QC independently assesses evidence and hard-fail dimensions before target qualification. No target operation, model change, campaign mutation, installation, benchmark rerun or release is authorized.
