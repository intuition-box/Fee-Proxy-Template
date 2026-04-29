# Intuition Fee Proxy V2

UUPS-upgradeable fee-collecting proxy for the [Intuition MultiVault](https://intuition.systems).

## Features (V2)

- **Security fix** — `receiver` enforced to equal `msg.sender` on all deposit functions
- **UUPS upgradeable** — upgrade contract logic while preserving state (OpenZeppelin v5)
- **Fee accumulation** — fees stay in contract until admin withdraws (no auto-forward)
- **Factory + Webapp** — one-click proxy deployment via `FeeProxyFactory` + Next.js dApp

## Quick Start

```bash
# Install Foundry
curl -L https://foundry.paradigm.xyz | bash
foundryup

# Build & test
forge build
forge test
```

## Deploy

```bash
# Set env vars
export PRIVATE_KEY=your_key
export MULTIVAULT_ADDRESS=0x...

# Deploy implementation + factory
forge script script/DeployFeeProxyV2.s.sol --rpc-url intuition-testnet --broadcast
```

## Webapp

```bash
cd webapp
npm install
npm run dev
```

Opens at `http://localhost:3000` — connect wallet, configure fees, deploy.

## Networks

| Network | Chain ID | RPC |
|---------|----------|-----|
| Intuition Mainnet | 1155 | https://rpc.intuition.systems |
| Intuition Testnet | 13579 | https://rpc.testnet.intuition.systems |

## Bounties Covered

| ID | Feature | Status |
|----|---------|--------|
| 2A | Fix Issue #1 — receiver enforcement | ✅ |
| 2B | UUPS upgradeable proxy | ✅ |
| 2C | Fee accumulation + admin withdraw | ✅ |
| 2D | Factory contract + Next.js webapp | ✅ |
| 2E | Technical article + X thread | ✅ |

## Tech Stack

- **Solidity 0.8.24** — Foundry, via-IR, optimizer
- **OpenZeppelin Contracts 5.6** — UUPS + ERC1967Proxy
- **Tests** — 41 Foundry tests, 0 mocks (uses MockMultiVault)
- **Webapp** — Next.js 16, ethers v6, Space Mono font
