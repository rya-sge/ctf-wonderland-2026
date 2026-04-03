# The Scrambled Zoo

Unsolved Solidity challenge folder with partial analysis and writeup material.

## Analysis Summary

The on-chain contract surface appears intentionally minimal. `solve()` only succeeds when `msg.sender == ZOOKEEPER`, where `ZOOKEEPER` is a fixed hardcoded address.

The review recorded in `analysis.md` did not find any meaningful Solidity exploit surface:

- no signature verification flow
- no delegatecall or proxy confusion
- no `tx.origin` misuse
- no storage corruption primitive
- no external-call hook that could spoof the sender

That is why the notes frame this as an off-chain or environment puzzle rather than a smart-contract exploit. If the challenge is solvable, the likely path is recovering the zookeeper credential or reproducing the target address from external context, not breaking the Solidity code directly.

## File Guide

- `WRITEUP.md`: main writeup draft.
- `analysis.md`: detailed notes.
- `challenge.md`, `SETUP.md`: challenge and setup instructions.
- `src/`: Solidity challenge contracts.
- `script/`: deployment script from the original package.
- `foundry.toml`, `remappings.txt`: Foundry project config.
