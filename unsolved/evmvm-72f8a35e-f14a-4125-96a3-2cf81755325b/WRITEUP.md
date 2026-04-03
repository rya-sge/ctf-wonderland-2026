# EVMVM CTF — Write-Up

## Challenge Overview

The challenge consists of two contracts:

- **`Challenge`**: Stores an immutable `PLAYER` address and deploys a fresh `EVMVM`. Solved when `evmvm.owner() == PLAYER`.
- **`EVMVM`**: A custom stack/memory VM implemented in Solidity, with per-user isolated state and several intentional bugs.

**Goal**: Write the player's address into `EVMVM` storage slot 0 (`owner`).

---

## Contract Architecture

### EVMVM Storage Layout

```
slot 0: owner          (address)
slot 1: CURRENT_USER   (address)
slot 2: total_users    (uint)
slot 3: user_data      (mapping: address => Data)
```

### Per-User Data (struct `Data`)

Each user's `Data` struct is stored at `keccak256(abi.encode(user_addr, uint256(3)))` (the mapping base slot):

```
base + 0: initialised  (bool)
base + 1: stack.length (uint)  ← stack_len_slot
base + 2: mem.length   (uint)  ← mem_len_slot
```

Dynamic array elements live at:
- Stack elements: `ds_stack + i` where `ds_stack = keccak(stack_len_slot)`
- Memory elements: `ds_mem + i` where `ds_mem = keccak(mem_len_slot)`

### Constraint

Only **one user** may ever be created (`MAX_USERS = 1`). This makes user selection critical.

---

## Opcode Reference

| Opcode | Byte | Operation |
|--------|------|-----------|
| POP    | 0x01 | Pop and discard top of stack |
| PUSH   | 0x02 | Push next 32 bytes as value |
| ADD–XOR | 0x03–0x11 | Arithmetic / bitwise ops |
| DUP    | 0x12 | Duplicate top |
| SHL/SHR | 0x13–0x14 | Shifts |
| ALLOC  | 0x15 | Grow `mem.length` by popped value |
| DEALLOC| 0x16 | **Bug: calls `_alloc()` instead of `_dealloc()`** |
| READ   | 0x17 | `push(mem[pop()])` |
| WRITE  | 0x18 | `mem[pop()] = pop()` |
| COPY   | 0x19 | **Bug: loop never runs** |

---

## Bugs

### Bug 1: `_pop3()` — wrong variable assignment (High)

```solidity
function _pop3() private returns (bytes32 v1, bytes32 v2, bytes32 v3) {
    v1 = _pop();
    v2 = _pop();
    v2 = _pop();   // ← should be v3 = _pop()
}
```

`v3` is never assigned; it returns as `0`. This silently breaks every opcode that uses three operands.

### Bug 2: `OPCODE_COPY` — loop never runs (Critical, but neutralised by Bug 1)

```solidity
function _copy() private {
    (, bytes32 ds, uint256 len) = _memSlot();
    (bytes32 p, bytes32 q, bytes32 r) = _pop3();   // r is always 0
    for (uint i = 0; i < uint(r); i++) {            // 0 < 0 → never runs
        assembly { sstore(add(q, i), sload(add(p, i))) }
    }
}
```

`_copy` would be a fully arbitrary storage read/write primitive (no bounds on `p` or `q`). Writing slot 0 with `q=0, p=<player-slot>, r=1` would trivially solve the challenge. However Bug 1 forces `r=0`, so the loop body is dead.

This was confirmed via EVM bytecode disassembly:
```
JUMPDEST   ← loop header
DUP2       ← r (= 0)
PUSH0
SAR        ← no-op
DUP2       ← i (= 0)
LT         ← 0 < 0 → false
ISZERO
PUSH2 exit
JUMPI      ← exits immediately, loop body unreachable
```

### Bug 3: `OPCODE_DEALLOC` dispatches to `_alloc()` (High)

```solidity
} else if (input[ptr] == OPCODE_DEALLOC) {
    _alloc();   // ← calls _alloc, not _dealloc
}
```

Memory can only grow, never shrink through the DEALLOC opcode.

### Bug 4: `_write()` uses raw unchecked assembly (Critical — exploitable)

```solidity
function _write() private {
    (, bytes32 ds, uint256 len) = _memSlot();
    (bytes32 p, bytes32 q) = _pop2();
    require(uint(p) < len, "UNAUTHORIZED");
    assembly { sstore(add(ds, p), q) }   // ds + p, no overflow check
}
```

`_write` stores `q` at `ds_mem + p`. The bounds check only enforces `p < mem.length`; it does not verify that `ds_mem + p` stays within the user's intended memory region. Any storage slot reachable from `ds_mem` by adding a valid index is fair game — including slots that belong to other users or VM internals like `stack_len_slot`.

### Bug 5: `_peek()` has no empty-stack guard (Medium)

```solidity
function _peek() private returns (bytes32 v) {
    (bytes32 s, bytes32 ds, uint256 len) = _stackSlot();
    assembly { v := sload(add(ds, sub(len, 0x1))) }   // sub underflows when len=0
}
```

On an empty stack, `sub(len, 1)` wraps to `2^256 - 1`, reading from `ds_stack - 1` — an adjacent and potentially sensitive storage slot.

### Bug 6: `run_for` — replayable signatures (Medium)

```solidity
function _hash_input(bytes calldata input) private returns (bytes32) {
    return keccak256(abi.encodePacked(address(this), "runFor(bytes,bytes)", input));
}
```

The signed digest has no nonce, no deadline, and no EIP-712 domain separator. Any valid `(input, sig)` pair is replayable forever against the same contract. If a keeper or relayer ever signs a payload that reaches a storage-write primitive, that signature can be replayed by anyone at any time.

---

## Design Constraint: Why Direct Slot-0 Write via `_write` is Blocked

`_alloc` has a Solidity 0.8 checked arithmetic guard:

```solidity
require(uint(ds) + len + uint(v) > uint(ds), "NO_INCREASE");
```

This reverts on overflow, preventing `mem.length` from growing to a value where `ds_mem + p` could directly wrap around to slot 0. As a result, `_write` cannot reach slot 0 in one step — the exploit must instead target `stack_len_slot` (a reachable intermediate slot) and forge `stack.length` to route the final PUSH there.

---

## Exploit Path: Stack-Length Forgery via `_write`

Since `COPY` is dead and direct overflow is blocked, the only viable path exploits `_write` indirectly — by using it to overwrite `stack.length` itself, then leveraging the forged length to push a value into slot 0.

### Key Insight

`_push(v)` stores `v` at `ds_stack + stack.length`, then increments `stack.length`. If `stack.length` is forged to `-ds_stack mod 2^256`, then `ds_stack + stack.length ≡ 0 (mod 2^256)`, and the next PUSH writes directly to slot 0 (`owner`).

### Geometry Requirement

To overwrite `stack_len_slot` via `_write(ds_mem + p)`:

```
p = stack_len_slot - ds_mem  (mod 2^256)
```

For the write to be permitted, we need `p < mem.length ≤ MAX_MEM_LEN = 2^224 - 1`.

This means `p` must be less than `2^224`. Since `stack_len_slot` and `ds_mem` are both keccak outputs (uniformly distributed 256-bit values), the probability that their difference is less than `2^224` is:

```
2^224 / 2^256 = 1 / 2^32  ≈  1 in 4.3 billion
```

The user's specific address must be **ground** to satisfy this condition.

### Exploit Program

Once a suitable address is found, the VM program is:

```
PUSH alloc_len    ; alloc_len = offset + 1
ALLOC             ; grow mem.length to alloc_len, making p a valid write target
PUSH forged_len   ; forged_len = (2^256 - ds_stack) mod 2^256
PUSH offset       ; p = stack_len_slot - ds_mem
WRITE             ; mem[offset] = forged_len  →  overwrites stack.length
PUSH player_addr  ; _push writes to ds_stack + forged_len ≡ slot 0
```

After execution:
- `stack.length` = `forged_len` = `-ds_stack mod 2^256`
- The final PUSH writes `player_addr` to `ds_stack + forged_len = 0`
- `owner` (slot 0) = `player_addr`
- `isSolved()` returns `true`

---

## Two Grinding Strategies

### Strategy A: EOA Key Grinding (`solve.py`)

Generate random private keys, derive the address via secp256k1 elliptic curve, and check geometry. Requires EC point multiplication per candidate — slow (~9,000 checks/sec single-threaded in Python, ~65,000/sec with 8 cores). Expected time: ~18 hours.

### Strategy B: CREATE2 Salt Grinding (`solve2.py`)

Deploy a `Factory` contract (deterministic address from player nonce 0). Grind random 32-byte salts. The CREATE2 address requires only keccak hashing (no EC) — ~45,000 checks/sec single-threaded in Python, ~360,000/sec with 8 cores. Expected time: ~3.3 hours.

An `Exploit` contract is deployed via CREATE2 at the found address. Its constructor self-computes the geometry from `address(this)`, calls `create_user()`, then runs the exploit payload — atomically in a single transaction.

**For sub-minute grinding, a Rust implementation is recommended** (can achieve ~100M–1B keccak ops/sec, solving in seconds).

---

## Why `COPY` is the "Intended" Path

The challenge is structured so that fixing the single line in `_pop3()` (`v2 = _pop()` → `v3 = _pop()`) immediately enables the deterministic `COPY` exploit:

```
PUSH player_addr  ; stores player_addr at ds_stack + 0 (inside EVMVM storage)
PUSH ds_stack     ; p = the slot where player_addr was just stored
PUSH 0            ; q = slot 0 (owner)
PUSH 1            ; r = 1
COPY              ; sstore(0, sload(ds_stack)) = player_addr
```

Note: `_copy` uses `sload`/`sstore` within EVMVM's own storage context — it cannot reach slots in the `Challenge` contract. The player address must first be pushed onto the VM stack (which stores it in EVMVM storage at `ds_stack`), then copied from there to slot 0.

No grinding required. The `_pop3` bug appears to be intentional to block this path and force the probabilistic geometry approach.

---

## Summary of All Bugs

| # | Severity | Bug | Effect |
|---|----------|-----|--------|
| 1 | High | `_pop3` assigns third pop to `v2` twice | `v3` always 0 |
| 2 | Critical | `_copy` — loop never runs (`r=0`) | Blocks intended arbitrary-write path |
| 3 | High | `OPCODE_DEALLOC` calls `_alloc()` | Memory can never shrink |
| 4 | Critical | `_write` uses unchecked `ds + p` | Storage outside mem region reachable |
| 5 | Medium | `_peek` no empty-stack guard | Reads adjacent storage on underflow |
| 6 | Medium | `run_for` has no nonce/deadline | Signatures replayable forever |

---

## Files

| File | Purpose |
|------|---------|
| `src/EVMVM.sol` | VM implementation (intentionally buggy) |
| `src/Challenge.sol` | Win condition wrapper |
| `src/Factory.sol` | Minimal CREATE2 deployer |
| `src/Exploit.sol` | Self-computing exploit contract |
| `solve.py` | EOA-grinding solver (Strategy A) |
| `solve2.py` | CREATE2-grinding solver (Strategy B) |
