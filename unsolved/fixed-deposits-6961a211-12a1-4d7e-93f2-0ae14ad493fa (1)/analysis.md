# Fixed Deposits Challenge Analysis

## Summary

The challenge is exploitable because `removeCompleted()` pays matured deposits while unlinking them from the linked list incorrectly. When there is a non-matured deposit followed by multiple matured deposits, only the first matured node is removed correctly. Later matured nodes are still paid, but at least one of them remains reachable in the list and can be paid again in the next settlement call.

Because `removeCompleted()` is capped at 4 calls, the intended exploit is to:

1. Create one low-value non-matured deposit for an address smaller than the player address.
2. Create several large-interest matured deposits owned by the player after that blocker node.
3. Advance time past maturity.
4. Call `removeCompleted()` up to 4 times.

This repeatedly pays the same deposits and drains the reserve from the vault.

## Root Cause

The bug is in [`src/Challenge.sol`](/home/ryan/Downloads/ctf/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20(1)/src/Challenge.sol#L213):

```solidity
function removeCompleted() external settlementAllowed {
    bytes32 currentNode  = depositsList.head;
    bytes32 previousNode = currentNode;
    ...
    while (currentNode != NULL_NODE) {
        bytes32 next = depositsList.deposits[currentNode].next;
        if (block.timestamp >= Timestamp.unwrap(depositsList.deposits[currentNode].info.maturity)) {
            ...
            deleteNode(currentNode, previousNode);
        }
        previousNode = currentNode;
        currentNode = next;
    }
}
```

After deleting `currentNode`, the code still does:

```solidity
previousNode = currentNode;
```

That is wrong. `previousNode` should stay as the last node that is still in the list. Instead, it is updated to a node that was just removed.

This becomes dangerous inside [`deleteNode()`](/home/ryan/Downloads/ctf/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20(1)/src/Challenge.sol#L194):

```solidity
function deleteNode(bytes32 depositId, bytes32 previous) internal {
    if (depositId == depositsList.head) {
        depositsList.head = depositsList.deposits[depositId].next;
    } else {
        depositsList.deposits[previous].next = depositsList.deposits[depositId].next;
    }
}
```

If `previous` is already an unlinked node, the assignment updates the `next` pointer of a detached node rather than the live list. The matured deposit is paid, but not actually removed from the active list.

## Minimal Example

Assume the list is:

- `X`: non-matured blocker
- `A`: matured, owned by player
- `B`: matured, owned by player
- `C`: matured, owned by player

List layout:

```text
X -> A -> B -> C
```

First `removeCompleted()` call:

1. `X` is skipped, so `previousNode = X`.
2. `A` is matured, gets paid, and is deleted correctly with `previous = X`.
   Live list becomes:

```text
X -> B -> C
```

3. The loop sets `previousNode = A`, even though `A` is no longer in the list.
4. `B` is matured, gets paid, and `deleteNode(B, A)` writes to `A.next`, not `X.next`.
   So `B` is still reachable from `X`.
5. Same problem continues for `C`.

Result after the first call:

- The player is paid for `A + B + C`.
- At least one matured deposit is still in the live list.

Second call:

- The remaining matured suffix is paid again.

With enough deposits, the same funds can be paid across several settlement calls.

## Why This Solves the Challenge

The vault starts with a `500,000` token reserve and the player starts with `20,000` tokens.

The challenge only checks:

```solidity
return token.balanceOf(address(vault)) < vaultInitialBalance / 2;
```

So the player does not need a clean accounting exploit. They only need to make the vault balance drop below `250,000`.

Because settlement can be repeated 4 times, the best strategy is to stack multiple player-owned deposits after one blocker deposit. Each call pays a suffix of those deposits:

- 1st call pays deposits `1..n`
- 2nd call pays deposits `2..n`
- 3rd call pays deposits `3..n`
- 4th call pays deposits `4..n`

If the player creates 4 equal deposits, total payout is effectively:

```text
4 + 3 + 2 + 1 = 10 deposit payouts
```

So the `20,000` starting balance can be split into four `5,000` deposits and paid ten times across four settlement calls.

## Interest Amplification

There is a second useful weakness in [`deposit()`](/home/ryan/Downloads/ctf/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20(1)/src/Challenge.sol#L91) and the `valid` modifier:

```solidity
require(
    Timestamp.unwrap(maturity) >= block.timestamp,
    "maturity must be at least 90 days in the future"
);
```

The comment and revert string say "at least 90 days", but the code only requires `maturity >= now`. There is no upper bound either.

That means the attacker can choose an extremely long maturity, then advance time beyond it in the challenge environment. Since interest is simple linear interest:

```solidity
(amount * RATE * duration) / (SECONDS_PER_YEAR * BPS_DENOMINATOR)
```

the payout can be made very large.

Example:

- Split `20,000` tokens into 4 deposits of `5,000`
- Use `100 years` maturity
- Each deposit pays about `5,000 + 50,000 = 55,000`
- Four settlement calls pay ten deposit suffixes total
- Approximate total payout: `10 * 55,000 = 550,000`

That is more than enough to reduce the vault below half of its initial `500,000` reserve.

## Exploit Plan

1. Approve the challenge/vault to spend the player's tokens.
2. Create a tiny blocker deposit:
   - owner: any address lower than `PLAYER` (for example `address(1)` if it sorts before the player)
   - amount: `1`
   - maturity: far in the future so it stays non-matured during settlement
3. Create 4 large deposits:
   - owner: `PLAYER`
   - total amount: remaining player balance
   - maturity: a very long timestamp to maximize interest
4. Advance time past the player deposits' maturity but not past the blocker's maturity if you want the blocker to remain in front.
5. Call `removeCompleted()` 4 times.
6. Check `isSolved()`.

## Key Invariant Being Broken

The protocol assumes:

- every matured deposit is paid once
- every paid deposit is removed from the active list

The buggy traversal breaks the second invariant. Once that happens, the first invariant also fails because subsequent settlement calls can pay the same deposit again.

## Relevant Files

- [`src/Challenge.sol`](/home/ryan/Downloads/ctf/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20(1)/src/Challenge.sol)
- [`src/DepositVault.sol`](/home/ryan/Downloads/ctf/fixed-deposits-6961a211-12a1-4d7e-93f2-0ae14ad493fa%20(1)/src/DepositVault.sol)
