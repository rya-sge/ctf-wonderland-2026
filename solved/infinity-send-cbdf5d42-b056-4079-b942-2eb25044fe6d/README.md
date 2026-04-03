# Infinity Send

Solved challenge folder for `infinity-send`.

## Analysis Summary

The challenge is solved by making the challenge contract and the downstream `MoneyMoves` contract disagree about whether the forwarded calldata is valid.

`Challenge.validateCalldata()` performs manual ABI parsing but never checks that the dynamic offsets for the recipient and amount arrays are within calldata bounds. If those offsets point out of bounds, `calldataload` returns zero, so the validator sees:

- empty recipient array
- empty amount array
- `sum == 0`
- `totalAmount == 0`

That is enough to pass validation as long as the token address and selector are correct.

The forwarded call then reaches `MoneyMoves`, which uses stricter ABI decoding and rejects the malformed offsets. That revert is the intended success condition because the challenge only needs the low-level call to fail after validation has already passed.

The exploit therefore uses a deliberately short calldata blob with:

- selector `0xa0b37b73`
- correct token address
- large out-of-bounds offsets such as `0x1000` and `0x2000`
- `totalAmount = 0`

The internal signature helper does not stop this because it reuses the same unchecked parsing pattern and ignores the `staticcall` return value.

## File Guide

- `WRITEUP.md`: final explanation of the winning exploit path.
- `ANALYSIS.md`: working notes and intermediate reasoning.
- `challenge.md`: challenge statement.
- `SETUP.md`: remote or local setup instructions.
- `solve.py`: main exploit script.
- `src/`: Solidity challenge source files.
- `foundry.toml`, `foundry.lock`: Foundry project configuration.

## Suggested Reading Order

1. `challenge.md`
2. `README.md`
3. `WRITEUP.md`
4. `solve.py`
