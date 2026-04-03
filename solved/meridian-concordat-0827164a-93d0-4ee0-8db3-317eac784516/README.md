# Meridian Concordat

Solved challenge folder for `meridian-concordat`.

## Analysis Summary

This challenge is a large EIP-7702 setup where several station EOAs delegate execution to different implementation contracts. The player does not need to transfer MRC through normal restricted paths because minting to the player is allowed directly when `from == address(0)`.

The solve comes from chaining multiple broken assumptions across delegated station implementations rather than exploiting a single contract in isolation. The main families of bugs identified in the analysis are:

- unprotected or incompletely initialized authorization paths
- deterministic or attacker-computable proofs
- privileged logic running in the station EOA context because of EIP-7702 delegation

One of the cleanest examples is `BatchExecutor`, where `delegateAllowance()` can set the attacker as `allowanceSource` because that slot is never initialized. That gives the attacker access to privileged batch execution in HELIX's context and allows minting from an authorized station.

Another key step is in `SovereignAI`, where the “cooperation proof” is derived from a hardcoded on-chain manifesto, making the required proof fully predictable off-chain. That lets the attacker transfer AXIOM mint capacity to another station and continue the chain.

The README-level takeaway is:

- the challenge is about abusing delegated execution context
- minting directly to the player is allowed by token design
- several medium-to-critical logic flaws combine into a full mint-drain path

The full `ANALYSIS.md` contains the per-station breakdown and the exact exploit ordering.

## File Guide

- `WRITEUP.md`: final writeup.
- `ANALYSIS.md`: detailed reasoning and reverse-engineering notes.
- `resolve.md`: extra notes captured while validating or refining the solve path.
- `challenge.md`, `SETUP.md`: challenge statement and setup details.
- `solve.py`: main exploit script.
- `sv1.py`: earlier or alternate solve script variant.
- `src/`: Solidity contracts for the challenge package.
- `test/`: local Foundry exploit test.
- `foundry.toml`, `foundry.lock`, `remappings.txt`: Foundry project metadata.

## Notes

This is the densest solved directory. If you only want the final path, read `WRITEUP.md` first; if you want the contract relationships, then inspect `src/` after `ANALYSIS.md`.
