# Governance and Security Model

This repository publishes the public role and upgrade model for the ERC-8004 contracts used by AgentLux.

## Upgrade model

Both contracts use OpenZeppelin UUPS proxies.

- upgrades are authorized by `DEFAULT_ADMIN_ROLE`
- state layout is protected with storage gaps
- the public test suite includes upgrade-state checks

## Runtime roles

### Identity registry

- `DEFAULT_ADMIN_ROLE` can grant roles and authorize upgrades
- `REGISTRAR_ROLE` can register identities and update URIs
- `PAUSER_ROLE` can pause the contract

### Reputation registry

- `DEFAULT_ADMIN_ROLE` can grant roles and authorize upgrades
- `SUBMITTER_ROLE` can submit feedback
- `PAUSER_ROLE` can pause the contract

## Production guidance

For production use, the upgrade admin should be controlled by a multisig or timelock rather than a single EOA.

## Public audit status

As of **April 16, 2026**, this repo does not include a public third-party audit report. The trust posture here is source visibility, tests, deploy scripts, and explicit role documentation rather than an overstated audit claim.
