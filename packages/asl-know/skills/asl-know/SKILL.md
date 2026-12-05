---
name: asl-know
description: "Usage notes for asl/packages/asl-know, the tiered knowledge surface for models: generated cards per package, symbol rows and an index, queried by intent within a token budget."
---

# asl-know

## Use

Usage notes for asl/packages/asl-know, the tiered knowledge surface for models: generated cards per package, symbol rows and an index, queried by intent within a token budget.

- Ask for knowledge with know! root query budget: it returns the best matching cards and symbol rows that fit the token budget, not whole files. (`asl/packages/asl-know/src/know.asl#know!`)
- Cards under asl/packages/asl-know/cards are generated; regenerate them with writeCards! and never edit them by hand, staleFiles! lists the cards that differ from the source. (`asl/packages/asl-know/src/know.asl#writeCards!`, `asl/packages/asl-know/src/know.asl#staleFiles!`)

## Limits

- A card is only as current as the last writeCards!; a merged change to a package signature leaves its card stale until the cards are regenerated. Fails with: staleFiles! returns the stale card paths and the cards test is red (`asl/packages/asl-know/src/know.asl#staleFiles!`)

## Tools

- asl-know-cards-test: `./bin/asl test asl/packages/asl-know/tests/knowCardsTest.asl` - Check that every card matches what writeCards! would generate
- asl-know-pack-test: `./bin/asl test asl/packages/asl-know/tests/packTest.asl` - Run the knowledge pack predicate and budget fill suite
