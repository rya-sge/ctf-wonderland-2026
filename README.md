# Wonderland CTF 2026 Repository

This repository collects local work for Wonderland CTF 2026: challenge sources, exploit scripts, setup notes, analysis drafts, and final writeups. The content is split between challenges that were solved during or after the event and challenges that remain unfinished.

Original challenge archives and source packages were published here:

- [defi-wonderland/ethcc-ctf-challenge-zips](https://github.com/defi-wonderland/ethcc-ctf-challenge-zips)

## Repository Layout

- `solved/`: completed challenges with working exploit material and writeups.
- `unsolved/`: partial work, notes, exploit attempts, and challenge sources for unfinished targets.
- `README.md`: top-level index for the repository.

Most challenge directories follow the same rough pattern:

- `challenge.md`, `problem.md`, `SETUP.md`: the original prompt and setup/context notes.
- `ANALYSIS.md` or `analysis.md`: reverse-engineering notes, exploit reasoning, or debugging logs.
- `WRITEUP.md` or `writeup.md`: the clearest final explanation when one exists.
- `solve.py`, `solve2.py`, `sv1.py`: exploit scripts and alternate solve variants.
- `src/`, `script/`, `test/`, `lib/`: challenge code and standard Foundry project structure.
- `Nargo.toml`, `*.nr`, `target/`: Noir/Aztec challenge material.

## Main Writeups

### Solved

- `Meridian Concordat`: EIP-7702 multi-contract mint-drain challenge. Solved by chaining several authorization and initialization flaws across delegated station implementations to mint MRC directly to the player.
  Writeup: [WRITEUP.md](./solved/meridian-concordat-0827164a-93d0-4ee0-8db3-317eac784516/WRITEUP.md), [ANALYSIS.md](./solved/meridian-concordat-0827164a-93d0-4ee0-8db3-317eac784516/ANALYSIS.md)
- `Infinity Send`: calldata-validation mismatch challenge. The validator accepted attacker-controlled out-of-bounds ABI offsets, while the downstream decoder reverted, so the exploit was malformed calldata that passes validation but makes `MoneyMoves` fail.
  Writeup: [WRITEUP.md](./solved/infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/WRITEUP.md), [ANALYSIS.md](./solved/infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/ANALYSIS.md)
- `Liquid Omens`: liquidation/signature challenge around a malformed directive. The bug was an ABI offset confusion between a custom preview parser and `abi.decode`, letting one command be signed and another be executed; the exploit swapped in `settleLot()` to drain reserves.
  Writeup: [writeup.md](./solved/liquid-omens-7064e987-d8d7-4dba-9ecf-cb1235dad6aa/writeup.md), [ANALYSIS.md](./solved/liquid-omens-7064e987-d8d7-4dba-9ecf-cb1235dad6aa/ANALYSIS.md)
- `Score`: oracle-and-gas puzzle. The exploit forced oracle rotation to `0`, reducing the challenge to a XOR linear-algebra problem over `element(i)`, then used a gas-calibrated solve call to drain the contract.
  Writeup: [WRITEUP.md](./solved/score-c6e89ce2-d1c3-4835-af1e-0641e1d459fe/WRITEUP.md), [ANALYSIS.md](./solved/score-c6e89ce2-d1c3-4835-af1e-0641e1d459fe/ANALYSIS.md)
- `UECallNFT`: NFT mint/refund challenge. The exploit combined arbitrary token burning, a user-controlled external call in `sellNft`, and a self-call-only `mintOwner` gate to mint free NFTs to the player.
  Writeup: [WRITEUP.md](./solved/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/WRITEUP.md), [ANALYSIS.md](./solved/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/ANALYSIS.md)

### Unsolved / Partial

- `EVMVM`: custom VM challenge where the apparent arbitrary copy primitive is a trap because of a second bug; the notes focus on a storage-slot pivot through corrupted `stack.length`.
  Notes: [WRITEUP.md](./unsolved/evmvm-72f8a35e-f14a-4125-96a3-2cf81755325b/WRITEUP.md), [ANALYSIS.md](./unsolved/evmvm-72f8a35e-f14a-4125-96a3-2cf81755325b/ANALYSIS.md)
- `Fixed Deposits`: linked-list settlement challenge. The main bug is stale predecessor tracking in `removeCompleted()`, which can pay matured deposits repeatedly, but the hosted environment blocks the easiest time-warp exploit path.
  Notes: [writeup.md](./unsolved/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20%281%29/writeup.md), [analysis.md](./unsolved/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20%281%29/analysis.md)
- `Lucky Guess`: Aztec/Noir private-execution challenge based on `unsafe { random() }`. Local testing suggested prover-controlled randomness could force a winning sequence, but that result was not cleanly reproduced against the event/devnet environment.
  Notes: [README.md](./unsolved/lucky_guess-fe0f55a8-580c-43b9-bdad-06b6c9a210d1/README.md)
- `Poisoned Flag`: Noir/Aztec challenge built around teardown versus app-logic revert semantics, where `seeded` can persist while `poisoned` rolls back.
  Notes: [WRITEUP.md](./unsolved/poisoned_flag-7811adfa-65ee-4145-bb52-d30da2a41353/WRITEUP.md)
- `The Scrambled Zoo`: strict `msg.sender == ZOOKEEPER` gate with no obvious Solidity bug. The notes treat it as an off-chain clue or environment puzzle rather than a direct on-chain exploit.
  Notes: [WRITEUP.md](./unsolved/the-scrambled-zoo-6c6c68a0-f78e-4ea1-be42-2e48eb6d1a98/WRITEUP.md), [analysis.md](./unsolved/the-scrambled-zoo-6c6c68a0-f78e-4ea1-be42-2e48eb6d1a98/analysis.md)

## Navigation

- Start with [solved/README.md](./solved/README.md) for finished challenges.
- Start with [unsolved/README.md](./unsolved/README.md) for ongoing or abandoned work.

## Notes On Secrets

Python exploit scripts no longer embed player private keys. When a script supports default RPC and challenge addresses, provide the key via:

```bash
export CTF_PLAYER_PRIVATE_KEY=0x...
python3 path/to/solve.py
```

or pass the key explicitly as a positional argument when the script supports it.
