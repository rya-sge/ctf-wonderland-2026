# The Scrambled Zoo — Analysis & Writeup

## Challenge Summary

- **Author:** Wonderland
- **Contract:** `TheScrambledZoo.sol`
- **Goal:** Call `solve()` so that `isSolved()` returns `true`
- **Constraint:** `msg.sender` must equal `ZOOKEEPER = 0x040AFDe921Cd890635dC48B0a35E3925706c1BC7`

```solidity
function solve() external {
    if (msg.sender != ZOOKEEPER) revert OnlyZookeeper();
    _solved = true;
}
```

---

## On-Chain Analysis

**No Solidity exploit exists.** Confirmed:
- No `ecrecover` / signature surface
- No delegatecall / proxy path
- No `tx.origin` confusion
- No storage corruption primitive
- `msg.sender` equality check is strict

ZOOKEEPER on the live instance:
- Balance: `0 ETH`
- Nonce: `0`
- Code: **none** (pure EOA, never used)

---

## The Clue — Interpreted Carefully

> "Their identity is hidden in plain sight — **not on-chain**, **not in your terminal**, but closer than you think. **Look well around your table**, the animals hold the very first key."

| Fragment | Interpretation |
|---|---|
| "hidden in plain sight" | The key is visible, just unrecognized as such |
| "not on-chain" | Not in blockchain state or transaction data |
| "not in your terminal" | Not visible in command output — but accessible via script |
| "but closer than you think" | It IS reachable from the challenge materials |
| "Look well around your table" | Look at the surrounding context / environment |
| "the animals hold the very first key" | Zoo animals → something encodes the key |

### The `foundry.toml` Signal

```toml
fs_permissions = [{ access = 'read-write', path = '/'}]
```

This is non-standard and intentional. It grants Forge scripts read/write access to the entire filesystem. Note: this applies to scripts running **locally** — `vm.readFile()` reads from the machine running the script, not the RPC server. So this likely signals that the private key lives in a **local file** that ships with the challenge or is produced during setup.

---

## Two Credible Solve Paths

### Path 1 — `vm.readFile()` (file-based key)

The ZOOKEEPER private key is stored in a file at a predictable path. The player writes a Forge script that:

1. `vm.readFile("<path>")` to read the raw key
2. `vm.startBroadcast(uint256(key))` to call `solve()` from the ZOOKEEPER address

**What path?** The clue "the animals hold the very first key" suggests something like:
- A file named after an animal, e.g. `/animals/lion` or `./zoo/key`
- The "first" entry in a list of keys
- An environment-adjacent file set up by the forge-ctf server

This is the most consistent reading of "not in your terminal" (the key isn't printed to stdout) + "closer than you think" (it's a file in the working directory or a standard path).

---

### Path 2 — CREATE2 deployment (no private key needed)

Because ZOOKEEPER has **nonce = 0** and **no code**, a contract can be deployed at that exact address using CREATE2. When that contract calls `solve()` in its constructor, `msg.sender == ZOOKEEPER`.

```
address = keccak256(0xff ++ deployer ++ salt ++ keccak256(initcode))[12:]
```

Minimal solve contract:
```solidity
contract Solver {
    constructor(address zoo) {
        IZoo(zoo).solve();
    }
}
```

To target `0x040AFDe921Cd890635dC48B0a35E3925706c1BC7`, you brute-force the salt using a vanity miner (e.g. `cast create2`). "The very first key" may hint at **salt = 0** or a very small salt being the intended answer — i.e., the challenge author deliberately chose the ZOOKEEPER address to be reachable with a trivial salt from a known deployer.

This path requires **no private key** — only the right (deployer, salt, initcode) tuple.

---

## What Was Tried (and Failed)

| Approach | Result |
|---|---|
| Address zero-padded to 32 bytes as PK | ❌ |
| Challenge UUID as PK | ❌ |
| CTF ticket as PK | ❌ |
| `keccak256("zoo" / "zookeeper" / "animal" / ...)` | ❌ |
| Alice in Wonderland character names | ❌ |
| Simple numeric PKs 1–1000 | ❌ |
| Other challenges' player PKs | ❌ |
| Sorted / reversed address bytes | ❌ |
| SHA256 / keccak of address bytes | ❌ |
| Byte-reversed UUID | ❌ |
| ZIP metadata / steganography | ❌ (files are clean) |
| Deployment transaction scan | ❌ |
| BIP39 "animal" mnemonic derivations | ❌ |

---

## Live Instance Details

```
RPC:           [redacted before publication]
Player PK:     [redacted before publication]
Player:        0x5B882F339b0d55c626427E6e27ad7f2b21ABa6Ec
Challenge:     0xE71c942784fcB5eE73A1f32BD7ce6E2328e870D0
ZooContract:   0x205bE566308D96DddBBf03f20f066350DF852Ea3
ZOOKEEPER:     0x040AFDe921Cd890635dC48B0a35E3925706c1BC7  (nonce=0, no code)
Chain:         Mainnet fork @ block 24786349
```

---

## Remaining Open Questions

1. What exact file path holds the ZOOKEEPER private key?
2. Was the ZOOKEEPER address specifically constructed as a CREATE2 target from a known deployer + small salt?
3. What does "animals" encode — a file path, a salt, an initcode hash?

---

## Suggestion: Why the Earlier Script Likely Missed It

The successful brute-force approach strongly suggests that the correct interpretation of the clue is:

- the 12 animals are valid BIP39 words
- the mnemonic is scrambled
- "the very first key" refers to the first derived Ethereum account

So the missing step in the earlier attempts was not the general idea of using animal words, but the exact search strategy.

What the earlier script likely missed:

- it did not brute-force all permutations of the 12 animal words
- it may not have enforced the BIP39 checksum before derivation
- it may not have derived the first Ethereum account at the standard path `m/44'/60'/0'/0/0`

What should be done instead:

1. Treat the 12 animals as a candidate 12-word BIP39 mnemonic.
2. Try all permutations of those 12 words.
3. Reject invalid permutations quickly using the BIP39 checksum.
4. For each valid mnemonic, derive the first Ethereum key at `m/44'/60'/0'/0/0`.
5. Compare the derived address against `ZOOKEEPER`.

This is a much stronger reading of the challenge title and clue than the earlier generic "animal mnemonic" hypothesis. The important point is not just that animals matter, but that they form a scrambled mnemonic whose first derived key is the target address.
