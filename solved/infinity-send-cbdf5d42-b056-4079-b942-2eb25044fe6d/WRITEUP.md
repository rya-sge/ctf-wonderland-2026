# Infinity Send Write-up

## Summary

This challenge is built around a mismatch between what the `Challenge` contract validates and what the downstream `MoneyMoves` contract is expected to do with the forwarded calldata.

The objective is:

1. Pass `Challenge.validateCalldata(bytes)`.
2. Make the low-level call to `MoneyMoves` return `false`.
3. Avoid changing the `MoneyMoves` state checked by `_postcheck`.

If that happens, `Challenge` sets `solved = true`.

## Relevant contract behavior

The challenge contract is in [src/Challenge.sol](/home/ryan/Downloads/ctf/infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/src/Challenge.sol).

The key flow is:

```solidity
function sendMoney(bytes calldata data) external {
    if (!validateCalldata(data)) revert Challenge__InvalidCalldata();

    (uint256 v, uint256 n, uint256 t) = _preflight();

    TOKEN.approve(MONEY_MOVES, STARTING_MONEY);
    (bool resp,) = MONEY_MOVES.call(data);

    _postcheck(resp, v, n, t);

    TOKEN.resetBalance();
}
```

The validator checks:

- selector must match `sendMoney(address,address[],uint256[],uint256)`
- token address must equal `TOKEN`
- recipient array length must equal amount array length
- wrapped sum of all amounts must be `<= 1000e18`
- wrapped sum must equal `totalAmount`

Important details:

- `validateCalldata()` manually parses the ABI in assembly.
- `_validateSignature()` performs a `staticcall` into `MoneyMoves` but discards the result.
- `_postcheck()` only compares a few read-only state values before and after the forwarded call.
- `solved` is set only when `resp == false`.

## Selector notes

The checked selector is:

```text
0xa0b37b73
```

This corresponds to:

```text
sendMoney(address,address[],uint256[],uint256)
```

Also confirmed during analysis:

```text
0x0d8e6e2c = getVersion()
```

## Main observations

### 1. The validator is weaker than a normal ABI decoder

`validateCalldata()` trusts attacker-controlled offsets and lengths.

For example:

```solidity
let arr1Pos := add(cd, off1)
let arr2Pos := add(cd, off2)
let arr1Len := calldataload(arr1Pos)
let arr2Len := calldataload(arr2Pos)
```

This is a classic place to look for an ABI-decoding mismatch.

### 2. The sum check uses wrapping arithmetic

The validator sums amounts in raw assembly:

```solidity
sum := add(sum, calldataload(...))
```

That means the sum is computed modulo `2^256`, not with Solidity checked arithmetic.

So values such as:

- `[type(uint256).max, 1]` with `totalAmount = 0`

can pass `validateCalldata()`.

### 3. The recipient values are not validated

The challenge checks array lengths and total amount, but it does not check:

- whether recipients are nonzero
- whether recipients are duplicates
- whether recipients are otherwise acceptable to `MoneyMoves`

So recipient-level validation remains a plausible source of a downstream revert.

## Exploit ideas tested

The following payload classes were implemented in [solve.py](/home/ryan/Downloads/ctf/infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/solve.py):

1. Out-of-bounds ABI offsets
2. Dirty high bits in recipient words
3. Dirty high bits in the token word
4. Zero-address recipients
5. Overflowed amount sums

Examples:

- zero recipient with `amount = 0`
- zero recipient with `amount = 1`
- wrapped sum `[MAX_UINT256, 1]` with `totalAmount = 0`
- wrapped sum `[MAX_UINT256, 1000e18, 1]` with `totalAmount = 1000e18`

## What the runs proved

The important result from the instrumented runs was:

- `validateCalldata(payload)` returned `true` for all candidate payloads tested
- `eth_call` on `Challenge.sendMoney(payload)` also returned successfully for those same payloads

That matters because it rules out the initial assumption that those payloads were making the challenge logic revert.

The earlier transaction failures were likely caused by an insufficient hardcoded gas limit in the script, not by a successful exploit path.

After that, the script was updated to:

- use gas estimation instead of fixed gas
- print payload diagnostics
- add `eth_call` instrumentation
- prepare `debug_traceCall` support

## Current status

At this point, the challenge is **not yet solved**.

What is known:

- the easy malformed-calldata candidates pass `validateCalldata()`
- those same candidates do not obviously trigger a revert during `eth_call`
- the previous transaction reverts were not enough evidence of a real exploit

## Most promising remaining direction

The strongest unresolved lead is still a mismatch between:

- the challenge's manual parsing and weak semantic checks
- the real per-recipient or per-amount behavior of `MoneyMoves`

The best next step is not broad guessing, but execution-level inspection of a successful `eth_call` path to determine:

- whether `MoneyMoves` silently succeeds for the tested payloads
- whether `resp` remains `true`
- whether there is a recipient/amount pattern that makes `MoneyMoves` return `false` without modifying guarded state

In practice, the next useful artifact is a clean call trace for `Challenge.sendMoney(payload)`.

## Files produced during analysis

- [ANALYSIS.md](/home/ryan/Downloads/ctf/infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/ANALYSIS.md)
- [solve.py](/home/ryan/Downloads/ctf/infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/solve.py)

## Conclusion

This challenge is not a straightforward calldata-format bypass.

The contract clearly invites a parser mismatch, but the tested candidates were not sufficient. The investigation narrowed the space substantially:

- selector derivation is correct
- validator wrapping arithmetic is real
- loose recipient validation is real
- several plausible malformed payloads are not enough on their own

So the remaining work is focused and technical: identify the exact downstream condition in `MoneyMoves` that can be triggered while still satisfying the challenge-side validator.
