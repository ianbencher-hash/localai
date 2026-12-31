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
The candidate source branch is:
rpg-demo-v0.1.5-interaction-fidelity-2026-12-30

Installer and rollback use the isolated Tools\RpgResponseBudgetV016
transaction, backup and staging namespace. They are supplied for a later,
separately authorized installation operation. This source/package change
does not install or roll back files, start or stop a runtime, load a model,
change settings, mutate existing conversations or campaigns, repair target
journals, access RAG, or run inference.

Engineering review is the first gate for this exact candidate head. The
Windows PowerShell 5.1 workflow is manual-dispatch only and must not be run
until Engineering has returned PASS. PM CI/package audit and independent QC
follow in the established order.
