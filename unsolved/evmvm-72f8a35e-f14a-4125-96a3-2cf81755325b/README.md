# EVMVM

Unsolved challenge folder for `evmvm`, but it already contains substantial exploit work.

## Analysis Summary

This challenge centers on a custom VM with per-user stack and memory state stored directly in contract storage. The obvious bug is `_copy`, which looks like an unrestricted raw storage copy primitive capable of overwriting `owner` directly.

The catch is that another bug, `_pop3`, makes the copy length effectively zero in normal execution. That means the apparent one-shot arbitrary write path is mostly a trap.

The analysis then shifts to the real viable direction:

- `WRITE` stores into raw memory-backed storage derived from the user’s dynamic array layout
- if the attacker can corrupt their own `stack.length` slot first
- a later `PUSH` can pivot writes into unrelated storage, including slot `0`

Other important implementation bugs noted in the analysis:

- `DEALLOC` dispatches to `_alloc()`
- `_peek` can read unintended storage on empty stack
- `run_for` has weak signing design

So the challenge is less about finding “a bug” and more about recognizing that the obvious critical primitive is partially neutralized, then using storage-layout math to build a secondary pivot instead.

## File Guide

- `WRITEUP.md`: partial or draft writeup.
- `ANALYSIS.md`: primary notes for the challenge.
- `solve.md`: extra solve-specific reasoning.
- `challenge.md`, `problem.md`: prompt and local challenge notes.
- `solve.py`: EOA-based exploit attempt with optional key grinding.
- `solve2.py`: CREATE2-based exploit attempt.
- `src/`: Solidity challenge source files.
- `script/`: Foundry deployment script from the challenge package.
- `foundry.toml`, `remappings.txt`: Foundry project config.

## Notes

The two solver scripts target different exploitation strategies. Read `ANALYSIS.md` before either script.
