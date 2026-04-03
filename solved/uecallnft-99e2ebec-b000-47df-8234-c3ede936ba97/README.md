# UECallNFT

Solved challenge folder for `uecallnft`.

## Analysis Summary

The challenge is won by combining three flaws in `UECallNft.sol`.

First, `sellNft` can burn arbitrary token IDs because it never checks whether the caller owns the NFT being sold. Second, `sellNft` performs an attacker-controlled external call before it burns the NFT and before the sell path is fully finalized. Third, `mintOwner` is guarded by a misleading `onlyOwner` modifier that actually accepts calls when `msg.sender == address(this)`.

Those flaws compose cleanly:

- pick one of the five pre-minted live token IDs
- call `sellNft` on it
- set the recipient to the NFT contract itself
- encode a self-call to `mintOwner(PLAYER)`

The contract then calls itself, satisfies its own `onlyOwner` check, mints a fresh NFT to the player, and only afterwards burns the original target token. Repeating this with multiple helper callers bypasses the one-sell-per-caller restriction and yields the five NFTs needed to solve the challenge.

The important design lesson from the analysis is that `sellNft` is not just an unsafe burn path. It is also a generic privileged call primitive because of the self-call owner model.

## File Guide

- `WRITEUP.md`: final solution writeup.
- `ANALYSIS.md`: reasoning and exploit notes.
- `challenge.md`, `SETUP.md`: challenge prompt and setup instructions.
- `solve.py`: exploit script.
- `src/`: Solidity contracts and interfaces.
- `script/`: Foundry deployment script.
- `foundry.toml`, `remappings.txt`: Foundry project config.
