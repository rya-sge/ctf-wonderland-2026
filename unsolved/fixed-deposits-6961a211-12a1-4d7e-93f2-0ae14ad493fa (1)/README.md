# Fixed Deposits

Unsolved challenge folder for `fixed-deposits`.

## Analysis Summary

The core bug is in `removeCompleted()`, which traverses a linked list of deposits and deletes matured nodes while tracking a `previousNode` pointer. After deleting a matured node, the code still updates `previousNode` to that now-detached node.

That breaks list integrity:

- the current matured deposit is paid
- but later deletions may update the `next` pointer of an already detached node
- at least part of the matured suffix remains reachable from the real list head

The result is repeated settlement. A player can arrange one non-matured blocker deposit followed by several matured player deposits, then call `removeCompleted()` multiple times and get paid again on deposits that should already have been removed.

The analysis also points out a second issue: the maturity validation does not actually enforce the “at least 90 days” rule described in the revert string. That makes it possible to choose very long maturities and amplify interest heavily if the environment allows time travel.

Why this folder is still unsolved:

- the exploit theory is clear
- local reasoning supports repeated payout
- but the hosted RPC blocked timestamp control methods, which made the large-interest solve path hard or impossible through the public endpoint

So this README now carries the main vulnerability, while `analysis.md` still holds the fuller walk-through and numeric examples.

## File Guide

- `writeup.md`: draft writeup.
- `analysis.md`: exploit notes and observations.
- `challenge.md`, `problem.md`, `SETUP.md`: challenge description and setup material.
- `solve.py`: exploit path that assumes time-warp support from the RPC.
- `solve2.py`: no-warp exploit path using an exploit contract.
- `src/`: Solidity contracts, including the vault and exploit contract.
- `script/`: deployment script from the challenge package.
- `foundry.toml`, `remappings.txt`: Foundry configuration.

## Notes

The directory name includes `(1)` because the challenge package appears to have been extracted more than once.
