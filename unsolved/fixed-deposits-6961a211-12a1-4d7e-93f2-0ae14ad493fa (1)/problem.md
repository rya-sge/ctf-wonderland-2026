# Problem Encountered

## Summary

The challenge logic appears solvable locally, but the hosted instance introduces an execution constraint that blocks the exploit path.

## What Was Found

The main bug in the challenge is the stale linked-list deletion in `removeCompleted()`. This allows repeated settlement of matured deposits across up to 4 settlement calls.

On its own, repeated settlement of principal is not enough to solve the challenge. The exploit needs large accrued interest, which requires:

1. creating long-duration deposits
2. advancing time past maturity
3. calling `removeCompleted()` repeatedly

## Difficulty Met

The hosted RPC endpoint forbids all common timestamp-control JSON-RPC methods, including:

- `evm_setNextBlockTimestamp`
- `anvil_setNextBlockTimestamp`
- `hardhat_setNextBlockTimestamp`
- `evm_increaseTime`
- `anvil_increaseTime`
- `hardhat_increaseTime`
- `anvil_setBlockTimestampInterval`

The RPC returns:

```text
{'code': -32600, 'message': 'forbidden jsonrpc method'}
```

for each of these methods.

## Why This Matters

Without time advancement:

- the duplicated-settlement bug can still repay principal multiple times
- but the total extractable amount is too small to reduce the vault below the solve threshold

Given a `20,000` player balance split across 4 deposits, the repeated suffix payouts only produce about `50,000` total payout, which is not enough to drain a `500,000` reserve below half.

## Practical Impact

This means the current `solve.py` exploit path cannot complete successfully against the hosted instance through the public RPC, even though the contract bug exists.

## Current Status

- `analysis.md` documents the linked-list settlement bug and the intended exploit path
- `solve.py` was patched to:
  - recover funds after failed attempts with `withdrawAll()`
  - detect missing warp support before creating new deposits
  - fail early instead of leaving the instance in a bad state

## Conclusion

The main difficulty is not identifying the vulnerability. The difficulty is that the hosted environment blocks the timestamp manipulation needed to turn that vulnerability into a successful solve through the public RPC interface.
