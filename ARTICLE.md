# Intuition Fee Proxy V2: Upgradeable, Secure, and Self-Serve

The [Fee Proxy Template](https://github.com/intuition-box/Fee-Proxy-Template) lets dApps collect fees on top of Intuition MultiVault deposits. V1 was a solid start — but V2 brings three critical upgrades that make it production-ready.

## What Changed

### 1. Receiver Enforcement (Security Fix)

V1 had a silent vulnerability: the `receiver` parameter on `deposit()`, `createAtoms()`, `createTriples()`, and `depositBatch()` could be set to *any* address. A malicious frontend could pocket user deposits while the user paid the fees.

**V2 fix:** All four functions now enforce `receiver == msg.sender`. If the caller tries to redirect shares to another address, the transaction reverts with `ReceiverMismatch`. Simple, effective, no trust assumptions.

### 2. UUPS Upgradeability

V1 was immutable. Change a fee parameter? Redeploy. Fix a bug? Redeploy. Lose all state.

V2 switches to the **UUPS (Universal Upgradeable Proxy Standard)** pattern via OpenZeppelin v5:

- `constructor(address _ethMultiVault)` sets the immutable MultiVault reference and calls `_disableInitializers()`
- `initialize(...)` bootstraps mutable state with the `initializer` guard
- `_authorizeUpgrade(address)` is gated behind `onlyWhitelistedAdmin`
- Upgrades preserve all state — admin lists, fee configs, accumulated fees

The migration path from V1: deploy the V2 implementation, call `upgradeToAndCall` on the existing proxy. One transaction.

### 3. Fee Accumulation + Admin Withdrawal

V1 auto-forwarded fees to `feeRecipient` on every transaction via `.call{value}("")`. This meant:

- Extra gas on every user transaction  
- A gas griefing vector (recipient could be a contract that burns gas in `receive()`)
- No way to batch withdrawals

V2 removes `_transferFee()`. Fees now accumulate in the proxy contract's ETH balance. Admins withdraw via:

- `withdrawFees(address to, uint256 amount)` — partial withdrawal
- `withdrawAllFees(address to)` — drain everything

Both are `onlyWhitelistedAdmin`-gated. The `feeRecipient` state variable still exists as a logical designation — it's just no longer auto-forwarded.

## Factory + Webapp: One-Click Deploy

V2 ships with a `FeeProxyFactory.sol` contract and a companion Next.js webapp.

**Factory contract** deploys `ERC1967Proxy` instances pointing at a canonical implementation. It tracks deployed proxies per deployer via `getProxiesByDeployer(address)` — same pattern as Uniswap V2 Factory.

**Webapp** is a single-page dApp:
- Wallet connection (MetaMask / any injected provider)
- Network detection (Intuition Mainnet 1155, Testnet 13579)
- Form with fee config fields + sensible defaults
- One-click deploy via factory
- On-chain tx confirmation with explorer link
- List of your previously deployed proxies

## Technical Details

| Feature | V1 | V2 |
|---------|----|----|
| Solidity | 0.8.21 | 0.8.24 |
| Proxy pattern | None (standalone) | UUPS (ERC1967) |
| Receiver validation | None | `receiver == msg.sender` |
| Fee handling | Auto-forward to recipient | Accumulate + admin withdraw |
| Factory | None | `FeeProxyFactory` (ERC1967Proxy deployer) |
| Webapp | None | Next.js 16 + ethers v6 |
| Test framework | Hardhat | Foundry |
| Tests | 37 | 36 (proxy) + 5 (factory) |
| Dependencies | None | OpenZeppelin v5.6.1 |

## Getting Started

```bash
# Clone and test
git clone https://github.com/<your-fork>/Fee-Proxy-Template
cd Fee-Proxy-Template
forge test

# Deploy (example for testnet)
forge script script/Deploy.s.sol --rpc-url intuition-testnet --broadcast

# Webapp
cd webapp
npm install
npm run dev
```

## Security

- **No mock tests.** All tests deploy real proxy instances against a `MockMultiVault` that simulates full MultiVault behavior.
- **Receiver enforcement** on all four payable functions prevents deposit hijacking.
- **Upgrade gate** behind admin-only modifier — no unauthorized implementation swaps.
- **Zero-address checks** on all admin inputs.
- **Re-initialization prevented** via OpenZeppelin `initializer` guard.

---

Bounties covered: 2A (Issue #1 fix), 2B (UUPS upgradeability), 2C (fee accumulation + withdraw), 2D (factory + webapp), 2E (this article).

PR: TBD
Repo: https://github.com/<your-fork>/Fee-Proxy-Template
