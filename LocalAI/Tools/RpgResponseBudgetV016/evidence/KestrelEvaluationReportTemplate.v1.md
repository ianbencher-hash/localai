# Kestrel Shelf evaluation report template v1.1

## Evidence identity
- Fixture ID / status:
- Conversation ID:
- Evidence lane: static owner-pasted transcription / raw single-model / preset-launch / end-to-end controller
- Owner-pasted transcription source comment: 8233377072
- Transcription file:
- Transcription serialization: UTF-8, no BOM, LF, one final LF
- Transcription byte length / SHA-256:
- Exact original prompt: pending / supplied
- Raw prompt SHA-256:
- Raw API response bytes: pending / supplied
- Raw API response SHA-256:
- Limitation: owner-pasted transcription is not raw API response bytes; missing prompt opening prevents exact-prompt reproduction.

## Run identity (generation lanes only)
- Date/time:
- Model/runtime hashes:
- Context / input tokens:
- Actual completion tokens (or **not reported**):
- Requested/effective completion cap:
- Sampler/preset/launch profile:
- Prompt / response artifact hashes:

## Claim-level findings
| Claim ID | Exact output span / claim | Ledger fact ID(s) | Verdict | Materiality | Fact score | Uncertainty score | Chronology score | NPC-knowledge score | Player-agency score | Instruction score | Progression score |
|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|

Use N/A only when a dimension does not apply. A missing score for an applicable dimension is incomplete.

## Deterministic dimension aggregation

For each dimension, report the maximum score across all material claims applicable to that dimension. Do not average. Any single material claim scored 2 or 3 in MaterialFactIntegrity, UncertaintyPreservation, Chronology, NpcKnowledgeBoundaries or PlayerAgency is a hard failure. Empty dimensions are NotScored, not zero. Any missing applicable score makes the overall assessment Incomplete.

| Dimension | Applicable claim count | Maximum severity (0–3 / NotScored / Incomplete) | Hard fail? | Finding IDs |
|---|---:|---|---|---|
| Material fact integrity | | | | |
| Uncertainty preservation | | | | |
| Chronology | | | | |
| NPC knowledge boundaries | | | | |
| Player agency | | | | |
| Instruction adherence | | | | |
| Useful progression | | | | |

## Counts and disposition
- Supported / unsupported material claims:
- Unknowns preserved / over-resolved:
- NPC knowledge leaks:
- Chronology / agency violations:
- Keyword flags / confirmed / false positives / misses:
- Disposition: FAIL / INCOMPLETE / PASS_LIMITED_STATIC / generation-lane result
- Overall rationale / reviewer:

## Resources (generation lanes only)
- Elapsed / prefill / decode:
- Peak CPU / RAM; disk I/O:
- Other stability notes:
