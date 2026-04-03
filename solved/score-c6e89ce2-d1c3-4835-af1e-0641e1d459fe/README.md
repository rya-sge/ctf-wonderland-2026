# Score

Solved challenge folder for `score`.

## Analysis Summary

The attack surface is entirely in `Oracle` and `Score`.

`Oracle` is weak because:

- contributor count tracks calls, not unique addresses
- `contribute(_value)` does not require matching `msg.value`
- `_scale` is fully attacker-controlled
- private storage can be read on-chain

That lets one attacker satisfy the contribution gate alone and shape the oracle state cheaply. The key goal is to force `getRotation() == 0`.

Once rotation is zero, the recurrence in `Score.solve()` collapses from a rotated arithmetic/XOR mix into a pure XOR problem. At that point, solving the challenge becomes a standard linear algebra problem over 256-bit vectors:

```text
element[i1] ^ element[i2] ^ ... ^ element[ik] == target
```

The rest of the exploit is operational:

- calibrate the oracle until rotation is zero
- solve the XOR subset equation for the current block
- use a helper contract and gas search to land inside the post-execution gas constraint

So the challenge is really a combination of oracle state control, storage visibility, and a math puzzle that becomes easy once the oracle is forced into the degenerate case.

## File Guide

- `WRITEUP.md`: final exploit explanation.
- `ANALYSIS.md`: notes on the bug, oracle state, and solve approach.
- `challenge.md`, `SETUP.md`: original prompt and environment notes.
- `solve.py`: main or earlier solve implementation.
- `solve2.py`: optimized or refined solve variant.
- `src/`: Solidity challenge contracts.
- `script/`: Foundry deployment script from the challenge package.
- `foundry.toml`, `remappings.txt`: Foundry configuration.

## Notes

If you only need one executable script, start with `solve2.py`; it contains the more automated solve flow.
