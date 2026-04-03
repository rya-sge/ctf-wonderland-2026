# EVMVM: Different Ways to Solve the Protocol

This document lists multiple attack paths against the challenge protocol (`Challenge` + `EVMVM`), including practical and conditional variants.

## Target Condition
`Challenge.isSolved()` returns true iff:
- `evmvm.owner() == PLAYER`

So every solve path is about writing `PLAYER` into `EVMVM` storage slot `0` (`owner`).

## Key Bugs Used
- `OPCODE_COPY` (`0x19`) performs raw storage copy with no bounds checks.
- `OPCODE_DEALLOC` (`0x16`) is miswired to `_alloc()`.
- `_pop3()` is broken (third pop assigned to `v2` again), making `_copy` length argument zero.
- `run_for()` uses replayable non-EIP712 signatures (no nonce/deadline).

---

## Way 1 (Intended-Class / Conditional): Arbitrary storage write via `COPY`

### Why it works
`_copy()` does:
- `sstore(add(q, i), sload(add(p, i)))`
with no checks that `p`, `q`, `r` are inside VM memory.

If attacker controls:
- `p`: source slot
- `q`: destination slot
- `r`: number of slots

then attacker can copy any storage slot to any other storage slot.

### Solve outline
1. Create user (`create_user`).
2. Use VM instructions to place:
- `p = slot containing PLAYER value`
- `q = 0` (owner slot)
- `r = 1`
3. Execute `COPY`.
4. `owner` becomes `PLAYER`, challenge solved.

### Constraint in this exact source
In this exact repo, `_pop3()` bug forces `r = 0`, so `COPY` loop does not run. This path is the canonical exploit class but requires `_pop3` to be fixed (or otherwise bypassed).

---

## Way 2 (Probabilistic): Direct owner overwrite using `ALLOC` + `WRITE` with favorable address geometry

### Why it can work
`_write()` writes to `sstore(ds + p, q)`, where:
- `ds = keccak256(mem_length_slot_of_user)`
- `p < mem.length`

`_alloc()` allows very large `mem.length` (up to `2^224 - 1`).

If for your controlled user address the computed `ds` is such that:
- `0 = ds + p`
for some `p < 2^224`, then `WRITE` can hit slot `0` and set `owner = PLAYER`.

### Practicality
- This is a low-probability vanity condition (~`2^-32` scale for random address shape).
- Usually impractical unless deployment/player-address selection allows grinding many candidate addresses.

### Solve outline
1. Choose/grind a player/user address with favorable `ds` offset.
2. `create_user()` with that address.
3. `ALLOC` memory to include `p`.
4. Push `p` and `PLAYER`, run `WRITE`.
5. Owner slot overwritten.

---

## Way 3 (Environment-Assisted): Reuse of privileged `run_for` signature + storage-write primitive

### Why it can work
`run_for()` hash has no nonce/deadline and no typed-domain protection. Any leaked or previously used valid signature for a useful payload is replayable forever on that instance.

If environment leakage provides a signature over payload that reaches a storage write primitive (Way 1 or Way 2 primitives), attacker can replay and solve.

### Solve outline
1. Obtain any valid `run_for` signature for target signer/payload.
2. Replay via `run_for(input, sig)`.
3. Trigger owner-slot write through included payload.

### Notes
This is scenario-dependent (infra/opsec issue), not guaranteed from source alone.

---

## Way 4 (Patch-Diff Solve): One-line bug fix unlocks deterministic exploit

This is useful for local verification and understanding intended challenge shape.

### Minimal patch
Fix `_pop3()`:
- Replace third assignment `v2 = _pop();` with `v3 = _pop();`

Then Way 1 becomes deterministic and straightforward.

---

## Recommended Attack Order in Practice
1. Check if challenge instance is unpatched and whether `_pop3` behavior can be influenced (usually no).
2. If not, test address-geometry feasibility for Way 2.
3. Probe for any leaked/replayable `run_for` signatures in deployment artifacts, logs, or relayer systems.
4. If working locally for research, patch `_pop3` to validate intended `COPY` exploit mechanics.

---

## Defensive Fixes
- Route `OPCODE_DEALLOC` to `_dealloc()`.
- Fix `_pop3()` third return assignment.
- Rebuild `_copy()` to use bounded VM memory offsets (`ds + p`, `ds + q`) with strict range checks.
- Add stack-underflow guards to `_peek()`.
- Replace ad-hoc `run_for` signing with EIP-712 + per-user nonce + deadline.
