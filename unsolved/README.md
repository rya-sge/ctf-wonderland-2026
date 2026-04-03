# Unsolved Challenges

This directory contains unfinished challenge work: exploit attempts, partial writeups, extracted artifacts, and source trees kept for later review.

## Challenge Index

- `evmvm-72f8a35e-f14a-4125-96a3-2cf81755325b/`: custom storage-backed VM challenge. The notes focus on a non-obvious storage pivot after the obvious arbitrary-copy bug is neutralized by another implementation bug.
- `fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa (1)/`: deposit-vault linked-list challenge. The bug appears to be repeated payout of matured deposits due to stale predecessor tracking, but hosted RPC constraints complicate exploitation.
- `flag_emitter/`: very small Noir project stub, likely just a helper or dependency for Aztec-oriented challenge work.
- `lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/`: Noir challenge workspace centered on environment patching and JS/shell exploit experimentation.
- `poisoned_flag-7811adfa-65ee-4145-bb52-d30da2a41353/`: Noir/Aztec challenge where teardown and app-logic phase semantics appear to be the key bug.
- `the-scrambled-zoo-6c6c68a0-f78e-4ea1-be42-2e48eb6d1a98/`: Solidity challenge with a strict hardcoded sender gate; current notes suggest the real solution depends on off-chain clues or environment context, not a contract bug.

## Common Files

- `analysis.md` or `ANALYSIS.md`: notes and exploit hypotheses.
- `WRITEUP.md` or `writeup.md`: partial or final reasoning, even when the challenge is still grouped as unsolved.
- `solve*.py`, `solve.sh`, `exploit.mjs`: local exploitation attempts.
- `src/`, `script/`, `target/`, `lucky_guess/`, `poisoned_flag*/`: source or build directories preserved from the original challenge package.
