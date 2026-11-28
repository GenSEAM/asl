---
name: asl-gateway
description: "Usage guide for asl/packages/asl-gateway (package aslGateway), the model gateway that routes chat calls over provider chains, limits and a node hub, and for the client side in asl-agent that calls it. Use when configuring providers and limits, wiring a client to the hub, or reading a gateway error code."
---

# asl-gateway

## Use

Usage guide for asl/packages/asl-gateway (package aslGateway), the model gateway that routes chat calls over provider chains, limits and a node hub, and for the client side in asl-agent that calls it. Use when configuring providers and limits, wiring a client to the hub, or reading a gateway error code.

## Prefer

- Declare the hub socket of a node in HOME/.asl/hub.asn as :sock. Instead of: An environment variable or a per-call setting. Why: The client reads the hub transport only from hub.asn in the home of the gateway config; calls then carry X-Asl-Class and X-Asl-Unit and wait out a refused or busy hub. (`asl/packages/asl-agent/src/providers.asl#hubAsnPath`, `asl/packages/asl-agent/tests/providersHubTest.asl`)
- Give a provider a :secret row in the secrets file, or list key files under (:gateway :keyFiles). Instead of: Relying on the key variable of the caller's shell. Why: A :secret wins over :keyEnv, key files are read before the process environment, and a secret missing from the file is ERR_SECRET_MISSING that names the id and never falls back to the environment. (`asl/packages/asl-gateway/src/config.asl#resolveProviderCredential!`, `asl/packages/asl-gateway/tests/configSecretsTest.asl`)
- Put aliases that share one plan quota into a (:group) row and limit them with :scope group. Instead of: One :model limit per alias. Why: The listed aliases of one provider draw from the same budget, so a plan quota or a free-tier daily count is counted once across them. (`asl/packages/asl-gateway/src/config.asl#GatewayGroup`, `asl/packages/asl-gateway/src/config.asl#GatewayLimit`)
- Name :firstByteSec on a model row whose non-stream answers legitimately take longer than the default. Instead of: Raising the caller timeout. Why: The default cuts a silent non-stream attempt at 900 s so the cascade can move on; a row that needs longer must say so. (`asl/packages/asl-gateway/src/config.asl#defaultNonStreamFirstByteSec`, `asl/packages/asl-gateway/tests/providerWaitTest.asl`)

## Fast

- Mark a model row :stream true when its answers are slow, so a silent attempt is cut early. Cost: a stream row is cut at 90 s without a first byte and 60 s idle after it, a non-stream row at 900 s; the 900 s default comes from node2 successful non-stream calls over the 72 h to 2026-11-21 (synGlm53 p99 533 s, max 540 s, read from gatewayCalls.asn) (`asl/packages/asl-gateway/src/config.asl#defaultStreamFirstByteSec`, `asl/packages/asl-gateway/src/config.asl#defaultStreamIdleSec`, `asl/packages/asl-gateway/tests/providerWaitTest.asl`)

## Limits

- The gateway cannot be reached: the transport call exits non-zero, with a hint to start it. Fails with: ERR_GATEWAY_OFFLINE, treated as transient by the retry layers (`asl/packages/asl-agent/src/providers.asl#readCurl`, `asl/packages/asl-agent/src/retry.asl`, `asl/packages/asl-agent/tests/providersHubTest.asl`)
- A hub socket that keeps refusing connections past :downAfterMs, with no :fallback inProcess declared in hub.asn. Fails with: ERR_GATEWAY_DOWN naming the socket and the milliseconds waited (`asl/packages/asl-agent/src/providers.asl#hubPost!`, `asl/packages/asl-agent/tests/hubRetryTest.asl`)
- An in-process gateway config must sit at HOME/.asl/gateway.asn, because the secrets, ledger and sessions live beside it. Fails with: ERR_CONFIG_PATH with the path it got (`asl/packages/asl-agent/src/providers.asl#configPathRefusal`)
- A provider limit scope counts calls, tokens or usd over a window; a call parked behind a full :concurrency limit asks again every 250 ms by default and a held slot is lost after 600 s by default. Fails with: the call waits up to its queue budget before it is refused (`asl/packages/asl-gateway/src/config.asl#GatewayLimit`)

## Tools

- gateway-provider-wait-test: `./bin/asl test asl/packages/asl-gateway/tests/providerWaitTest.asl` - Run the first-byte and idle default suite
- gateway-secrets-test: `./bin/asl test asl/packages/asl-gateway/tests/configSecretsTest.asl` - Run the secrets and key file suite
- gateway-hub-client-test: `./bin/asl test asl/packages/asl-agent/tests/providersHubTest.asl` - Run the hub client suite
