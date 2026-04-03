# Poisoned Flag - Challenge Analysis

## TL;DR
The contract mixes:
- **revertible public app-logic calls** (from `enqueue(...)`), and
- a **non-revertible public teardown function** (`set_public_teardown_function(...)`).

This lets us make `seeded=true` stick while rolling back `poisoned=true`.

## Relevant code behavior
- `get_poisoned()` (private):
  - schedules teardown: `commit_poison(solver)`
  - enqueues app call: `set_poisoned(solver)`
- `commit_poison()` (public `only_self`): writes `seeded[solver] = true`
- `set_poisoned()` (public `only_self`): writes `poisoned[solver] = true`
- `verify_and_emit()` requires:
  - `seeded[solver] == true`
  - `poisoned[solver] == false`

Under normal flow, `poisoned` becomes true and is never cleared, so flag capture should be impossible.

## Bug class
**Phase-semantics abuse / state desynchronization** between public app logic and teardown.

If app-logic reverts, app writes are rolled back. But teardown still executes and can persist state changes.

## Exploit strategy
Use a first transaction that intentionally reverts app-logic after scheduling teardown:

1. `drink_poison()`
2. `get_poisoned()`
   - schedules teardown `commit_poison`
   - enqueues `set_poisoned`
3. `take_antidote()`
4. `capture_flag()`
   - enqueues `verify_and_emit`

Now app-logic contains `set_poisoned` then `verify_and_emit`.
`verify_and_emit` reverts (because `seeded` not yet committed and/or `poisoned` is true), so app-logic rolls back, including `set_poisoned`.

Teardown still runs `commit_poison`, so final state after tx1 is:
- `seeded = true`
- `poisoned = false`

Second transaction:
1. `take_antidote()`
2. `capture_flag()`

`verify_and_emit` now passes and calls `FlagEmitter.emit_flag(solver)`.

## Why this works
The contract assumes poisoning and seed-commit are effectively atomic, but they live in different execution phases with different revert behavior.

## Minimal mitigation ideas
- Do not split critical invariant updates across revertible app-logic and non-revertible teardown.
- Move `seeded` and `poisoned` writes into the same phase with identical revert semantics.
- Add explicit sequencing guards (e.g., require poisoned state in teardown, or avoid teardown for this invariant).
