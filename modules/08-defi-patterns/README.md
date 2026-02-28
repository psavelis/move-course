# Module 08 — DeFi Patterns

Production DeFi contracts built with Move. Each pattern demonstrates how Move's type system provides structural guarantees that would require complex runtime checks in Solidity.

## Stablecoin

A managed stablecoin with mint/burn authority, pause mechanism, and deny list — the standard pattern for USDC-style tokens on Move chains.

Key Move advantages over EVM stablecoins:
- `TreasuryCap` is a capability object — mint authority is an on-chain asset, not an address check.
- Pause and deny list are enforced at the shared-state level.
- `Coin<STABLECOIN>` cannot be duplicated or lost — compiler guarantee.

See [`sources/stablecoin.move`](sources/stablecoin.move).

## Escrow

A time-locked escrow that holds funds until a deadline. Demonstrates shared objects, clock-based conditions, and multi-party transactions.

In Solidity, escrows rely on `block.timestamp` comparisons and `msg.sender` checks. In Move:
- The `Clock` object provides verifiable time.
- Object ownership replaces `msg.sender` checks for sender-owned objects.
- Shared escrow objects enable multi-party access with consensus.

See [`sources/escrow.move`](sources/escrow.move).

## Flash Loans

The hot-potato pattern applied to flash lending. A `FlashReceipt` struct with **no abilities** forces the borrower to repay within the same transaction.

This is where Move shines brightest compared to Solidity:
- In Solidity, flash loans check `balanceOf(this) >= previousBalance` at the end of the callback. A bug in the balance check means funds are lost.
- In Move, the `FlashReceipt` **cannot be dropped** — the transaction physically cannot complete without consuming it via `repay()`.

See [`sources/flash_loan.move`](sources/flash_loan.move).

## AMM (Automated Market Maker)

A constant-product AMM (`x * y = k`) with typed liquidity pools and LP tokens.

Move's phantom generics ensure:
- `Pool<SUI, USDC>` is a distinct type from `Pool<SUI, ETH>`.
- LP tokens are typed: `LPCoin<SUI, USDC>` cannot be redeemed against `Pool<SUI, ETH>`.
- All token operations are type-checked at compile time.

See [`sources/amm.move`](sources/amm.move).

## Source Code

| File | Pattern | Key Concepts |
|------|---------|-------------|
| [`stablecoin.move`](sources/stablecoin.move) | Managed stablecoin | `TreasuryCap`, pause, deny list |
| [`escrow.move`](sources/escrow.move) | Time-locked escrow | Shared objects, `Clock`, multi-party |
| [`flash_loan.move`](sources/flash_loan.move) | Flash loans | Hot potato, `FlashReceipt` |
| [`amm.move`](sources/amm.move) | AMM / DEX | Phantom generics, LP tokens, `Balance<T>` |

## References

- [Sui DeFi Examples](https://github.com/MystenLabs/sui/tree/main/examples/move)
- [Move Security Guidelines — Business Logic](https://aptos.dev/en/build/smart-contracts/move-security-guidelines)
- [Zellic — Move Fast Break Things](https://www.zellic.io/blog/move-fast-break-things-part-1/)
- [The Move Book — Hot Potato](https://move-book.com/programmability/hot-potato-pattern.html)

---

← [Module 07 — Token Standards](../07-token-standards/) · [Module 09 — Security →](../09-security/)
