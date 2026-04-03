# Liquid Omens

Solved challenge folder for `liquid-omens`.

## Analysis Summary

The core bug is a parser mismatch between the code that verifies the signed liquidation preview and the code that executes the liquidation command.

`DirectivePreviewLib.load()` assumes the embedded command bytes always start at a fixed offset and hashes the bytes found at `0x60`. But `LiquidationVenue.executeDirective()` uses normal `abi.decode`, which honors the attacker-controlled dynamic offset field at `0x20`.

That means one directive can contain:

- one command at the fixed preview location, used for signature verification
- another command at the ABI-decoded location, used for execution

The exploit sets the preview bytes to a benign 4-byte command that matches the keeper signature, while the actual decoded command is `settleLot()`. Once the venue executes `settleLot()` in its own context, it transfers the staged quote reserve to the active beneficiary, which is enough to satisfy the solve condition.

The interesting part of this challenge is not signature forgery. It is that the signature is valid for one byte sequence while a different byte sequence is actually executed.

## File Guide

- `writeup.md`: final exploit explanation.
- `ANALYSIS.md`: exploit notes and reasoning.
- `challenge.md`, `problem.md`: original prompt and local notes.
- `solve.py`: main solve script.
- `src/`: Solidity contracts for the challenge.
- `lib/`: vendored Foundry dependencies used by the local project.
- `foundry.toml`, `remappings.txt`: Foundry configuration.

## Notes

This is the most self-contained local Foundry project in the repository because it includes `lib/` dependencies directly in-tree.
