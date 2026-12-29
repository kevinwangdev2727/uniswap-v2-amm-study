# Uniswap V2 Mini AMM Study

Learning how an automated market maker works by building a mini AMM from
scratch, following the design of Uniswap V2 and reimplementing it in
Solidity 0.8 with Foundry.

This is a study project, not production code. The original Uniswap V2
contracts are written in Solidity 0.5.16; this repository reimplements the
same ideas in Solidity 0.8 to understand each piece by writing and testing
it directly.

## Roadmap

- [x] Stage 0 — Project setup (Foundry, Solidity 0.8.24)
- [x] Stage 1 — LP token: ERC-20 with EIP-2612 permit
- [ ] Stage 2 — Pair: mint and burn liquidity
- [ ] Stage 3 — Pair: swap, flash swap callback, reentrancy lock
- [ ] Stage 4 — Pair: skim, sync, TWAP cumulative prices
- [ ] Stage 5 — Factory and CREATE2 pair address derivation
- [ ] Stage 6 — Router: add/remove liquidity, swap, slippage and deadline
- [ ] Stage 7 — Unit and fuzz tests
- [ ] Stage 8 — Edge-case lab (donations, fee-on-transfer tokens, ...)
- [ ] Stage 9 — Deploy to Anvil and Sepolia, verify

## Stage 1: MiniERC20

`src/MiniERC20.sol` is the LP share token the Pair will inherit. It is an
abstract contract: it records who holds how many pool shares, and the Pair
decides when shares are issued or redeemed.

Implemented by hand, without OpenZeppelin:

- ERC-20 ledger: `transfer`, `approve`, `transferFrom`, with custom errors
  instead of revert strings
- Infinite allowance (`type(uint256).max`) is not decremented in
  `transferFrom`
- EIP-2612 `permit`: EIP-712 domain separator, per-owner nonces, deadline,
  and rejection of malleable signatures (high `s` values)
- Internal `_mint` / `_burn` for the Pair to call after its own checks;
  `_mint` deliberately allows the zero address because the minimum
  liquidity is locked there

Tests in `test/MiniERC20Test.t.sol` cover the ledger, allowances, and the
permit paths: replay, expiry, wrong signer, tampered amount, zero-address
owner, and malleable signature. 23 tests, all passing.

## What I learned in Stage 1

- External functions fix the actor to `msg.sender`, so shared ledger logic
  belongs in internal functions. `permit` is submitted by a third party, so
  it cannot reuse the public `approve`.
- `private` functions are invisible to child contracts. `_mint` and `_burn`
  must be `internal` for the Pair to call them.
- `ecrecover` returns the zero address on failure instead of reverting, so
  the recovered signer must be checked against both the zero address and
  the expected owner.
- In Foundry, `vm.expectRevert(selector)` requires the revert data to be
  exactly those 4 bytes. Checking only the selector of an error that
  carries arguments needs `vm.expectPartialRevert(selector)`.

## Usage

```bash
forge build
forge test
```

## References

- [Uniswap V2 core](https://github.com/Uniswap/v2-core)
- [Uniswap V2 periphery](https://github.com/Uniswap/v2-periphery)
- [EIP-2612: Permit Extension for EIP-20](https://eips.ethereum.org/EIPS/eip-2612)