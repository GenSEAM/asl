---
name: asl-contracts
description: "Usage notes for asl/packages/asl-contracts, an experimental pure AgentSlang package of contract records and validation functions (a state-transition sketch, pipeline stage contracts, and tool descriptors with scopes and secret masking). It has no SMT or Z3 proofs, no Wasm Stylus or CosmWasm ABI and no chain connection."
---

# asl-contracts

## Use

Usage notes for asl/packages/asl-contracts, an experimental pure AgentSlang package of contract records and validation functions (a state-transition sketch, pipeline stage contracts, and tool descriptors with scopes and secret masking). It has no SMT or Z3 proofs, no Wasm Stylus or CosmWasm ABI and no chain connection.

- Transitions are pure functions returning a TransitionResult built by transitionSuccess or transitionRevert. (`asl/packages/asl-contracts/src/spec.asl#transitionSuccess`, `asl/packages/asl-contracts/src/spec.asl#transitionRevert`)
- Amounts are I64 and validateNonNegativeBalance only rejects a negative amount; nothing proves balance conservation. (`asl/packages/asl-contracts/src/spec.asl#validateNonNegativeBalance`)

## Limits

- SMT-LIB2 proofs and a Wasm Stylus or CosmWasm ABI are plans named in manifest.asn; no code in the package implements them. Fails with: no error: nothing is emitted or proved (`asl/packages/asl-contracts/manifest.asn`)

## Tools

- asl-contracts-spec-test: `./bin/asl test asl/packages/asl-contracts/tests/specTest.asl` - Run the state-transition sketch suite from the workspace root
- asl-contracts-stage-test: `./bin/asl test asl/packages/asl-contracts/tests/stageTest.asl` - Run the pipeline stage contract suite
- asl-contracts-toolplane-test: `./bin/asl test asl/packages/asl-contracts/tests/toolPlaneTest.asl` - Run the tool descriptor suite
