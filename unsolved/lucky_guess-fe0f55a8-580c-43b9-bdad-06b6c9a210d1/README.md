# Lucky Guess

Unsolved Aztec/Noir challenge folder for `LuckyGuess`.

## Challenge Idea

The contract asks the player to win five rounds of rock-paper-scissors against the Cheshire Cat inside a private function:

- `0 = Rock`
- `1 = Paper`
- `2 = Scissors`

The key logic is in [main.nr](/home/ryan/Downloads/ctf/ctf-wonderland-2026/unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/lucky_guess/src/main.nr). Each round computes the cat move from:

```rust
let fate = unsafe { random() };
let fate_bytes: [u8; 32] = fate.to_le_bytes();
let cat_move: u8 = fate_bytes[0] % 3;
```

## Main Hypothesis Tried

The working hypothesis was that `unsafe { random() }` inside a private Aztec function is prover-controlled rather than truly unpredictable. If the PXE / execution oracle supplies the witness for `random()`, then a patched local prover can bias the game outcome.

The local exploit target was:

- force `random()` to always return `Fr(0)`
- make `cat_move = 0 % 3 = 0` every round
- submit `[1, 1, 1, 1, 1]` so the player always chooses Paper
- win all 5 rounds because Paper beats Rock

## What Was Tried

### 1. Local TXE / PXE patching

Two Dockerfiles were used to patch Aztec internals:

- [Dockerfile.txe-patch](/home/ryan/Downloads/ctf/ctf-wonderland-2026/unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/Dockerfile.txe-patch)
- [Dockerfile.txe-patch-v4](/home/ryan/Downloads/ctf/ctf-wonderland-2026/unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/Dockerfile.txe-patch-v4)

The important patch changes Aztec’s random-field oracle to:

```js
return new Fr(0n);
```

The newer patch also updates the utility execution oracle used during private execution and fixes a TXE artifact path issue.

### 2. Local exploit test inside the Noir contract

[main.nr](/home/ryan/Downloads/ctf/ctf-wonderland-2026/unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/lucky_guess/src/main.nr) already contains an exploit-style test:

- deploy `FlagEmitter`
- deploy `LuckyGuess`
- call `capture_flag([1, 1, 1, 1, 1])`

That test is explicitly documented as relying on patched randomness and was treated as the local proof that the exploit idea worked in a controlled environment.

### 3. CLI-based solve attempt

[solve.sh](/home/ryan/Downloads/ctf/ctf-wonderland-2026/unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/solve.sh) automates the practical flow:

- start from a patched Aztec container
- register the sponsored fee payment contract
- create or reuse a Schnorr account
- deploy `LuckyGuess`
- call `capture_flag([1,1,1,1,1])`

This script is effectively the operationalized version of the local patched-randomness exploit.
The repository version no longer hardcodes the sensitive runtime values; it expects them through environment variables.

### 4. JS wallet / PXE solve attempt

[exploit.mjs](/home/ryan/Downloads/ctf/ctf-wonderland-2026/unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/exploit.mjs) is a more direct JavaScript attempt to do the same thing:

- connect to Aztec node
- create a local PXE that is assumed to be patched
- deploy a player account
- deploy `LuckyGuess`
- call `capture_flag([1,1,1,1,1])`

This script is best read as a proof-of-concept runner for the same exploit theory, not as a polished final solver.

## Current Conclusion

The challenge appears to have been solved locally under a patched TXE / PXE setup, where the prover-side randomness source was intentionally forced to a known value.

The part that did **not** cleanly land was reproducing that result against the real Aztec devnet / event environment.

So the current state of this folder is:

- local exploit theory: strong
- patched local validation: yes
- clean solve against the actual Aztec event setup: not confirmed here

That is why the challenge is still kept under `unsolved/` even though the local environment strongly suggested the randomness assumption was exploitable.

## File Guide

- `lucky_guess/src/main.nr`: main Noir contract plus local exploit test.
- `solve.sh`: shell-based exploit workflow using a patched Aztec container.
- `exploit.mjs`: JS/PXE-based exploit attempt.
- `Dockerfile.txe-patch`, `Dockerfile.txe-patch-v4`: local Aztec image patches used to force deterministic randomness.
- `lucky_guess/`: nested Noir project with manifest, source, and compiled output.
