# WETH symbolic checks

Symbolic tests for a minimal WETH ([Solmate](https://github.com/transmissions11/solmate/blob/main/src/tokens/WETH.sol)), run with the symbolic backend of Foundry (`forge test --symbolic`).

## Goal

Prove that each WETH function does exactly what it should for every input and every starting state, not only for sampled values like a fuzzer. Each `check_*` in `test/Base.t.sol`:

1. starts from an arbitrary WETH storage (`vm.setArbitraryStorage`), narrowed by a few `vm.assume` preconditions;
2. calls one function with symbolic arguments and a symbolic caller;
3. asserts balances, allowances, `totalSupply` and the ETH balance of WETH after the call.

A `PASS` means no input within the bounds of `[profile.default.symbolic]` in `foundry.toml` breaks an assertion. Paths where the call reverts are dropped: a check proves what a successful call does, not that the call succeeds when it should.

## Run

Requirements: Foundry v1.10.1 (`foundryup --install v1.10.1`) and Z3 on `PATH` (`brew install z3` or `sudo apt-get install z3`).

```sh
git submodule update --init --recursive
forge test --symbolic --use solar                             # all checks, about 7 s
forge test --symbolic --use solar --match-test check_deposit  # one check
```

## Mutation results

To see whether the checks catch real bugs, we added one bug at a time to `src/WETH.sol` and reran all checks (Foundry v1.10.1, December 2026). 12 of the 14 bugs are caught. Mutations are not run in CI.

| Bug added to `src/WETH.sol` | Caught by |
| --- | --- |
| `_mint` does not increase `totalSupply` | `check_deposit` |
| `deposit` mints to `tx.origin` instead of `msg.sender` | `check_deposit` |
| `withdraw` burns but does not send the ETH | `check_withdraw` |
| `transfer` credits `amount + 1` | `check_transfer`, `check_transferSelf` |
| `transfer` reads both balances before writing them, so a self-transfer mints | `check_transferSelf` |
| `transfer` always reverts | `check_transfer`, `check_transferSelf` |
| `approve` writes `allowance[spender][owner]` | `check_approve` |
| `transferFrom` never decreases the allowance | `check_transferFrom`, `check_transferFromToSpender`, `check_transferFromByOwner`, `check_transferFromSelf` |
| `transferFrom` skips the allowance when the spender is `to` | `check_transferFromToSpender`, `check_transferFromSelf` |
| Same, only when `from != to` | `check_transferFromToSpender` |
| `transferFrom` skips the allowance when the spender is `from` | `check_transferFromByOwner`, `check_transferFromSelf` |
| Same, only when `from != to` | `check_transferFromByOwner` |
| `transfer` reverts when `amount == 7` | Not caught: only "all paths revert" is detected |
| `receive()` does nothing | Not caught: no check covers `receive()` |
