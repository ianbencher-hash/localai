QWEN3.6 RPG DEMONSTRATOR INTERACTION FIDELITY KIT — VERSION 0.1.6
=====================================================================

V0.1.6 adds identity-bound recovery for an interrupted Qwen interactive
generation lease. Recovery correlates the exact RequestId, ConversationId,
payload digest, dispatch identity, owner process identity and durable
conversation/global event evidence. It does not replay an unresolved request.
A prior successful request in the same conversation cannot satisfy terminal
evidence for a later request.

No-retry acknowledgement is a two-journal operation. The global generation
lane remains blocked until the exact conversation acknowledgement and metadata
are durable; a linked RPG campaign is reactivated only when an exact
RequestId-to-TurnId-to-PlayerTurnPrepared link exists. A foreign ordinary-chat
blocker is not attached to an unrelated RPG campaign or turn.

The package contains exactly eight allowlisted Qwen35Inference payload files,
including Qwen36BaselineInteractiveLease.ps1, which is required by module.json.
It also contains the shared filesystem guard and five versioned evidence /
review assets. Manifest entries and the external receipt bind payload/support
bytes to SHA-256 values. SHA-256 proves byte consistency, not publisher
authenticity.

V0.1.6 is based on the accepted V0.1.5 source commit:
cd80101bcf431b4874c4c7ab9a7408eb96cd5fc1
The V0.1.6 documentation-alignment branch is:
rpg-demo-v0.1.6-doc-alignment-2026-12-31

Installer and rollback use the isolated Tools\RpgResponseBudgetV016
transaction, backup and staging namespace. They are supplied for a later,
separately authorized installation operation. This source/package change
does not install or roll back files, start or stop a runtime, load a model,
change settings, mutate existing conversations or campaigns, repair target
journals, access RAG, or run inference.

The V0.1.6 Windows PowerShell 5.1 workflow declares two triggers:

- `workflow_dispatch` for manual runs. GitHub's Actions UI exposes the
  "Run workflow" control only when this workflow file exists on the
  repository's default branch. A copy present only on this candidate branch
  does not, by itself, make that UI control available.
- `push` for tags matching `v0.1.6-pm-ci-*`. A Git client push of a
  matching tag can trigger the workflow even when the tagged commit has not
  been merged into the default branch. The run checks out the commit at the
  pushed tag ref.

For the controlled PM validation path, the sequence is: Engineering returns
PASS for the exact candidate commit; PM creates a tag that points to that
commit and pushes that tag; PM then verifies that the remote tag resolves to
the approved SHA and that the Actions run uses the same tag and commit. The
workflow parses and tests the source, builds the hash-closed V0.1.6 package,
and uploads the package ZIP with its SHA-256 receipt.

A successful workflow run is CI/package evidence only. It is not a release,
does not publish a GitHub release, and does not install or operate on the
user's LocalAI target. PM separately audits the downloaded artifact and its
manifest, payload and support hashes; independent QC follows only after PM
accepts the package. Current candidate and gate status are maintained in
Issue #45:
https://github.com/ianbencher-hash/localai/issues/45
