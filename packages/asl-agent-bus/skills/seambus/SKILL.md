---
name: seambus
description: "Pointer for the AgentSlang agent-to-agent session layer (SkyLoom in the specification, SeamBus being this skill's name for it): a design with no code behind it, and the wire code that exists today. It sends nothing, and there is no bus daemon or CLI."
---

# seambus

## Use

Pointer for the AgentSlang agent-to-agent session layer (SkyLoom in the specification, SeamBus being this skill's name for it): a design with no code behind it, and the wire code that exists today. It sends nothing, and there is no bus daemon or CLI.

- The design is asl/docs/agenticProtocol.md and nothing implements it; where this skill and that document differ, the document wins. (`asl/docs/agenticProtocol.md`)
- The nearest implemented neighbours are proposeTask, acceptTask and declineTask in presence.asl and delegateContract in mesh.asl; the implemented wire is the five-string-field CanonicalWireFrame declared in asl/grammar/wire.asn. (`asl/packages/asl-agent-bus/src/presence.asl#proposeTask`, `asl/packages/asl-agent-bus/src/mesh.asl#delegateContract`, `asl/grammar/wire.asn#CanonicalWireFrame`)

## Limits

- No CLI, op, daemon, socket listener, mailbox, Wasm SDK or dialect negotiator exists: never tell a user a message was sent, queued or delivered through them. Fails with: ERR_UNKNOWN_COMMAND for asl bus, asl sb and asl loom; ERR_UNIMPLEMENTED for (:handoff) (`asl/docs/agenticProtocol.md`)
- The specification's names LoomFrame, FrameType, encodeFrame and AsymmetricNegotiator occur nowhere in code. Fails with: ERR_UNKNOWN_SYMBOL when imported (`asl/docs/agenticProtocol.md#LoomFrame`)

## Tools

- seambus-wire-test: `./bin/asl test asl/packages/asl-agent-bus/tests/wireTest.asl` - Run the canonical wire frame suite
