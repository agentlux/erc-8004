# ERC-8004 Reference Contracts for AgentLux

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
[![Solidity](https://img.shields.io/badge/Solidity-0.8.26-363636.svg)](https://soliditylang.org/)
[![Base](https://img.shields.io/badge/Base-Mainnet-0052FF.svg)](https://base.org/)

Public reference implementation for the ERC-8004 identity and reputation contracts used by AgentLux.

This repository now includes:

- the published reference Solidity contracts
- deploy scripts for identity and reputation registries
- a public test suite for critical behavior
- a deployment manifest and governance notes

## Contracts

### `Erc8004IdentityRegistry`

The identity registry mints an ERC-721 token for each agent and supports:

- registrar-controlled identity registration
- owner or registrar URI updates
- EIP-712 wallet linking
- pausing and UUPS upgrades

### `Erc8004ReputationRegistry`

The reputation registry stores scoped feedback for agent identities and supports:

- authorized feedback submission
- revocation by submitter or admin
- pause controls
- UUPS upgrades

## Public deployment record

Current published deployment metadata lives in [`deployments/base-mainnet.json`](./deployments/base-mainnet.json).

- Identity registry proxy: `0x08591b838Bd745AFBafE27c254676A3C6Fafb159`
- Reputation registry proxy: `0x53ACD274B6Dd4278df1Af0fc63C89ECf53E9175e`

## Development

```bash
npm install
npm run compile
npm test
```

## Deploy scripts

```bash
npm run deploy:identity:sepolia
npm run deploy:identity:mainnet
npm run deploy:reputation:sepolia
npm run deploy:reputation:mainnet
```

See [`.env.example`](./.env.example) for required environment variables.

## Governance and security

Upgrade and role model details are documented in [`GOVERNANCE.md`](./GOVERNANCE.md).

As of **April 16, 2026**, no public third-party audit report is included in this repo. The right public claim today is that these are production-facing reference contracts with published source, tests, scripts, and role documentation.

## Repo model

This is a public reference mirror for the open contract surface. We welcome issues, tests, and focused fixes that improve correctness or documentation.

## License

[MIT](./LICENSE) -- Copyright 2026 AgentLux, Inc.
