---
name: agent-bus
description: "Usage notes for asl/packages/asl-agent-bus, the pure AgentSlang library of agent-bus values (message envelopes, SSE event text, priority queues, routing tables, swarm presence, task contracts, canonical wire frames and newline-delimited ASN). The package performs no I/O, so it cannot by itself send a message between running agents, and there is no bus daemon or CLI."
---

# agent-bus

## Use

Usage notes for asl/packages/asl-agent-bus, the pure AgentSlang library of agent-bus values (message envelopes, SSE event text, priority queues, routing tables, swarm presence, task contracts, canonical wire frames and newline-delimited ASN). The package performs no I/O, so it cannot by itself send a message between running agents, and there is no bus daemon or CLI.

- Every module is pure: its functions build, validate, encode and filter values, and none opens a socket, starts a server or touches shared memory. dispatchBusEvent only returns a receipt record, and the transport names (Unix socket, SSE, stdio, HTTP) name text encodings, not live connections. (`asl/packages/asl-agent-bus/src/bus.asl#dispatchBusEvent`, `asl/packages/asl-agent-bus/src/wire.asl#validateWireFrame`)

## Limits

- There is no asl bus or asl sb command and no bus op in (:tools); asl mesh is a different tool. Fails with: ERR_UNKNOWN_COMMAND (`asl/tools/mesh/cmd.asl`, `asl/packages/asl-agent-bus/manifest.asn`)
- The session-layer protocol (dialects, handoff frames, error codes 1001 to 1010) is a design with no code behind it. Fails with: no error: the names exist only in the specification (`asl/docs/agenticProtocol.md`)
- asnlRingTest.asl shells out to ./bin/asl check, so it fails on a checkout that has no bin/asl (seen 2026-10-14). Fails with: ERR_ASSERT (`asl/packages/asl-agent-bus/tests/asnlRingTest.asl`)

## Tools

- agent-bus-test: `./bin/asl test asl/packages/asl-agent-bus/tests/busTest.asl` - Run the bus value suite from the workspace root
- agent-bus-wire-test: `./bin/asl test asl/packages/asl-agent-bus/tests/wireTest.asl` - Run the canonical wire frame suite
