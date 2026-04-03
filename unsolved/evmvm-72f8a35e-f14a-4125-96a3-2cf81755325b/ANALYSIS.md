# Codebase Analysis: EVMVM Challenge

## Scope
- Reviewed: `src/EVMVM.sol`, `src/Challenge.sol`, `script/Deploy.s.sol`, `challenge.md`, `foundry.toml`.
- Excluded from analysis: vendored dependency `lib/forge-std`.

## High-Level Summary
This is a small Foundry CTF challenge centered on a custom stack/memory VM (`EVMVM`) with user-isolated state. The `Challenge` contract is solved when `evmvm.owner()` equals `PLAYER`.

The implementation intentionally includes several critical logic bugs and unsafe storage primitives. The most severe issue is an arbitrary-storage copy primitive (`_copy`) with no bounds checks. There are also dispatch bugs (`DEALLOC` calling `_alloc`) and implementation mistakes (`_pop3`) that indicate this VM is unsafe by design.

## Repository Structure
- `src/Challenge.sol`: wraps `EVMVM`, stores `PLAYER`, and defines solved condition.
- `src/EVMVM.sol`: VM core, opcodes, per-user stack/memory state.
- `script/Deploy.s.sol`: deploy script for CTF infra.
- `challenge.md`: prompt text.

## Contract Behavior

### `Challenge`
- Constructor deploys a fresh `EVMVM` and stores `PLAYER`.
- `isSolved()` returns true when `evmvm.owner() == PLAYER`.

### `EVMVM`
- Persistent globals: `owner`, `CURRENT_USER`, `total_users`, `user_data`.
- Per-user data (`Data`):
  - `initialised`
  - `stack` (`bytes32[]`)
  - `mem` (`bytes32[]`)
- Execution entry points:
  - `run(input)`: executes as `msg.sender`.
  - `run_for(input, sig)`: executes as recovered signer from `ecrecover`.
- Execution model:
  - `_run` sets `CURRENT_USER`, iterates bytecode, dispatches opcodes.
  - Most opcodes consume/produce values on `stack`.
  - `mem` operations use dynamic-array storage slots directly via inline assembly.

## Findings

### 1. Critical: Arbitrary storage read/write primitive in `_copy`
- Location: `src/EVMVM.sol:365-371`.
- Issue:
  - `_copy` ignores VM memory base (`ds`) and copies between raw storage slots:
    - `sstore(add(q, i), sload(add(p, i)))`
  - No authorization/bounds check on `p`, `q`, or `r`.
- Relevant code:

```solidity
function _copy() private {
    (, bytes32 ds, uint256 len) = _memSlot();
    (bytes32 p, bytes32 q, bytes32 r) = _pop3();
    for (uint i = 0; i < uint(r); i++) {
        assembly { sstore(add(q, i), sload(add(p, i))) }
    }
}
```
- Impact:
  - If attacker can control nonzero `r`, this becomes arbitrary storage read/write across the whole contract state.
  - Directly enables overwriting `owner` (slot 0), solving the challenge.
- Notes:
  - Current `_pop3` bug (see finding 3) makes `r` effectively zero in normal flow, reducing practical exploitability via current opcode behavior. But the primitive itself is critical and would be catastrophic if `_pop3` were corrected.

### 2. High: Opcode dispatcher bug for `DEALLOC`
- Location: `src/EVMVM.sol:133-135`.
- Issue:
  - `OPCODE_DEALLOC` dispatches to `_alloc()` instead of `_dealloc()`.
- Relevant code:

```solidity
} else if (input[ptr] == OPCODE_ALLOC) {
    _alloc();
} else if (input[ptr] == OPCODE_DEALLOC) {
    _alloc();
} else if (input[ptr] == OPCODE_READ) {
    _read();
}
```
- Impact:
  - Memory can be grown but not reduced through opcode `0x16`.
  - Breaks intended semantics and can amplify storage abuse risk by forcing large logical memory windows.

### 3. High: `_pop3` assigns wrong variable, leaves `v3` unset
- Location: `src/EVMVM.sol:193-197`.
- Issue:
  - Third pop is assigned to `v2` again; `v3` is never assigned.
  - Function returns `(v1, v2(last pop), v3(default zero))` instead of three popped values.
- Relevant code:

```solidity
function _pop3() private returns (bytes32 v1, bytes32 v2, bytes32 v3) {
    v1 = _pop();
    v2 = _pop();
    v2 = _pop();
}
```
- Impact:
  - Corrupts opcode behavior depending on 3-operand pops.
  - In practice makes `_copy` length argument (`r`) zero, so copy loop does not execute.
  - Indicates fragile VM semantics and easy-to-miss logic corruption.

### 4. Medium: Signature domain/message design weaknesses in `run_for`
- Location: `src/EVMVM.sol:70-81`.
- Issue:
  - Uses a custom hash string (`"runFor(bytes,bytes)"`) and plain `ecrecover` without EIP-191/EIP-712 structure, nonce, or expiry.
- Impact:
  - Signature replay risk across time for same contract/input.
  - Poor wallet UX and potentially ambiguous signing flows.
- Note:
  - Less relevant for CTF objective, but important in real systems.

### 5. Medium: VM stack `peek` reads without non-empty check
- Location: `src/EVMVM.sol:199-204`.
- Issue:
  - `_peek` lacks `len > 0` guard.
- Impact:
  - On empty stack, reads `sload(ds - 1)` via wrapping subtraction in assembly.
  - Produces unintended data disclosure from adjacent storage address and undefined VM behavior.

### 6. Low: `_copy` loads `ds,len` but never uses them
- Location: `src/EVMVM.sol:367`.
- Issue:
  - Dead locals suggest implementation confusion and likely unfinished refactor.
- Impact:
  - Increases maintenance risk and obscures the severity of the raw-slot copy behavior.

## Challenge-Specific Security Posture
- The challenge solution condition (`owner == PLAYER`) makes owner-slot integrity the key invariant.
- `EVMVM` currently has multiple correctness and security breaks around storage operations.
- Even where one bug suppresses another (e.g., `_pop3` suppressing `_copy`), the codebase remains highly exploitable if any small behavior changes occur.

## Recommended Fixes (if this were production code)
1. Fix opcode routing:
- Replace `OPCODE_DEALLOC -> _alloc()` with `_dealloc()`.

2. Fix `_pop3`:
- Assign third pop to `v3`.

3. Rewrite `_copy` safely:
- Treat `p/q` as VM memory offsets (not raw slots).
- Enforce `p + r <= len` and `q + r <= len` with checked arithmetic.
- Use `ds` base consistently for both read and write.

4. Add strict stack guards:
- Enforce non-empty stack in `_peek`.

5. Harden `run_for` signing:
- Use EIP-712 typed data with domain separator.
- Add per-user nonces and optional deadlines.

6. Add invariant tests:
- Owner immutability under all opcodes.
- Stack/memory length monotonicity constraints.
- No cross-slot storage writes outside designated regions.

## Bottom Line
This codebase is intentionally vulnerable CTF code. The VM contains severe storage-safety issues and opcode/stack logic bugs. For challenge analysis, the central takeaway is that storage-manipulating opcodes are unsafe and can violate the owner invariant that defines `isSolved()`.
