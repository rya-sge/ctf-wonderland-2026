# Score challenge analysis

## Overview

The challenge deploys:

- `Oracle` funded with `1.337 ether`
- `Score` funded with `10 ether`

The instance is solved when `Score.isSolved()` returns true, which is just:

```solidity
return address(this).balance == 0;
```

So the real goal is to make `Score.solve(...)` pass and drain the contract.

## Relevant code paths

### `Challenge.sol`

`Challenge` only wires the instance together:

- stores the player address
- deploys `Oracle`
- deploys `Score`
- exposes `isSolved()`

There is no logic bug here. The attack surface is entirely in `Oracle` and `Score`.

### `Oracle.sol`

Important properties:

1. `contributorCount` counts calls, not unique addresses.
2. `contribute(uint256 _value)` does **not** require `msg.value == _value`.
3. `_scale` is the sum of user-controlled `_value`s.
4. `getRotation()` only requires `contributorCount >= 3`.

That means one address can call `contribute()` three times with arbitrary large `_value`s for free and satisfy the gate.

The rotation is:

```solidity
rotation = base % 128;
```

where `base` is derived from:

- current `_entropy`
- `contributorCount`
- `selfbalance()`
- `_scale`

The key simplification is this line:

```solidity
let _reconstructed := xor(mul(div(selfbalance(), _s), _s), mod(selfbalance(), _s))
```

If `_scale > selfbalance()`, then:

- `div(selfbalance(), _scale) == 0`
- `mod(selfbalance(), _scale) == selfbalance()`
- therefore `_reconstructed == selfbalance()`

Since the oracle balance starts at `1.337 ether`, and:

```text
1337000000000000000 mod 128 == 0
```

the low 7 bits of `_reconstructed` are zero once `_scale > balance`.

So after making `_scale` large enough, the rotation is effectively controlled only by the hashed `_entropy` path, and each new `contribute()` / `poke()` gives another shot at making:

```text
getRotation() == 0
```

Expected cost is low: a random 7-bit target should hit `0` in about `128` attempts on average.

### `Score.sol`

The solve function does:

1. compute `target = keccak256(seed, block.number)`
2. fetch `r = oracle.getRotation()`
3. fold all chosen elements into an accumulator
4. require `accumulator == target`
5. transfer all ETH to `PLAYER`
6. require remaining gas to be below a block-dependent threshold

The main recurrence is:

```solidity
mask := (1 << r) - 1
temp := accumulator + (element & mask)
temp := rotl(temp, r)
accumulator := temp ^ element
```

## Main weakness

If `r == 0`, the assembly collapses to:

```solidity
mask = 0
temp = accumulator
accumulator = accumulator ^ element
```

So the entire puzzle becomes:

```text
element[i1] ^ element[i2] ^ ... ^ element[ik] == target
```

This is now a standard linear algebra problem over `GF(2)`:

- each `bytes32` is a 256-bit vector
- generate many `element(i)` values for a fixed block
- solve for a subset whose XOR equals `target`

Because there is no bounds check on `_indices`, you can take as many indices as you want. In practice, using a few hundred indices is enough to get a full-rank system with high probability.

## Details: why this is linear algebra over `GF(2)`

Once `r == 0`, the challenge stops being an arithmetic puzzle and becomes a XOR subset problem.

In `GF(2)`, every bit is a value in `{0,1}` and addition is XOR:

- `0 + 0 = 0`
- `0 + 1 = 1`
- `1 + 0 = 1`
- `1 + 1 = 0`

So a `bytes32` value can be viewed as a 256-dimensional bit vector:

- bit `0` is one coordinate
- bit `1` is one coordinate
- ...
- bit `255` is one coordinate

If the solve condition is:

```text
element(i1) ^ element(i2) ^ ... ^ element(ik) == target
```

then we can rewrite it as a linear system. For every candidate `element(i)`, define a selector bit `x_i`:

- `x_i = 1` means include `element(i)`
- `x_i = 0` means do not include it

Then the equation becomes:

```text
x0 * element(0) ^ x1 * element(1) ^ ... ^ xn * element(n) = target
```

Over `GF(2)`, this is exactly a linear combination.

### Matrix view

Think of each `element(i)` as a 256-bit column vector and put them side by side in a matrix `A`. Then the problem is:

```text
A * x = target
```

where:

- `A` is a `256 x n` binary matrix
- `x` is an `n`-bit vector telling us which indices to include
- `target` is the 256-bit target vector

This can be solved with Gaussian elimination, except the arithmetic is done over bits rather than normal integers.

### Why a few hundred indices are enough

To solve arbitrary 256-bit targets, the candidate vectors need to span the full 256-dimensional space. That means the matrix should have rank `256`.

If the `element(i)` values behave like random 256-bit values, then:

- using too few candidates often gives rank below `256`
- once you use a bit more than `256` candidates, full rank becomes very likely

That is why a solver usually tries a few hundred candidates rather than exactly `256`, for example:

- `280`
- `320`
- `384`

More candidates increase the chance that:

- the matrix has full rank
- the target lies in the span of the collected vectors

### What “full rank” means here

Rank `256` means the candidate vectors are rich enough to generate any 256-bit target by XORing some subset of them.

If the rank is lower, for example `250`, then only a 250-dimensional subspace is reachable, and many targets will be impossible no matter how we choose the subset.

### Practical solve method

The practical workflow is:

1. Fix a block number `B`
2. Compute many candidate vectors `element(i) = keccak256(seed, i, B)`
3. Build a XOR basis with Gaussian elimination over `GF(2)`
4. Reduce `target = keccak256(seed, B)` against that basis
5. If the reduction reaches zero, reconstruct which indices were used

Those reconstructed indices are exactly the subset to pass to `_indices`.

### Why the missing bounds check matters

This approach only works well because the contract lets the attacker use many indices. If `_indices` were tightly limited, for example to a small fixed array, there would usually not be enough vectors to span the 256-bit space.

So the missing bounds check is not the core mathematical bug, but it is what makes the linear algebra attack practical on-chain.

## Important observations

### 1. Same address can satisfy the oracle gate

`contributorCount++` happens on every contribution, regardless of sender uniqueness.

### 2. Contributions are free

`_value` is only an input to the entropy/scale logic. It is not tied to `msg.value`.

### 3. Rotation can be calibrated

After three large contributions, repeatedly:

- call `getRotation()`
- if not zero, call `contribute(newValue)` or `poke()`
- repeat until `getRotation() == 0`

Using `contribute()` is cleaner because it changes entropy asymmetrically and can be checked off-chain between transactions.

### 4. The gas check is after the payout

This is not a reentrancy bug, because a revert still undoes the transfer. But it means the final exploit must control the gas supplied to `solve()`.

The gas threshold is:

```solidity
gasLimit = uint256(keccak256(abi.encodePacked(seed, block.number))) % 40000 + 10000;
```

This is the same hash as `generateTarget()`, so for the current block:

```text
gasLimit = uint256(target) % 40000 + 10000
```

A helper contract can compute this on-chain in the same transaction and make a subcall to `solve()` with a carefully chosen gas stipend.

## Likely solve path

### Step 1. Calibrate the oracle to rotation `0`

From the player account:

1. call `contribute(very_large_value)` three times, with no ETH
2. check `getRotation()`
3. if non-zero, keep calling `contribute(random_large_value)` until it becomes zero

Because the output space is only 7 bits, this should converge quickly.

### Step 2. Pick a target block and solve the XOR system

For a chosen block number `B`:

1. read `seed`
2. compute `target = keccak256(seed, B)`
3. compute many vectors `element(i) = keccak256(seed, i, B)`
4. run Gaussian elimination over `GF(2)`
5. recover a subset of indices whose XOR is exactly `target`

This can be done fully off-chain.

### Step 3. Handle the block-number dependency

This is the main operational annoyance:

- both `target` and every `element(i)` depend on `block.number`
- the block used in your off-chain solve must match the block that executes `solve()`

Practical ways to handle it:

- solve for the expected next block and submit immediately
- if it lands in a different block, recompute and retry
- use private transaction submission if the environment allows it

This is not a cryptographic obstacle, just a synchronization problem.

### Step 4. Call `solve()` with controlled gas

Use an exploit helper contract that:

1. computes the current block's `target`
2. derives the gas threshold from that same hash
3. calls `score.solve(indices)` with a tuned gas amount

The call gas should be:

```text
solve_execution_cost + small_margin + gasLimit
```

You would determine the constant overhead empirically in local testing.

## Why this challenge is solvable

The intended structure appears to be:

1. notice the oracle can be manipulated cheaply
2. force the rotation into the trivial case `r = 0`
3. reduce the puzzle to a subset-XOR / linear algebra solve
4. deal with the gas gate operationally

Without `r = 0`, the accumulator update is nonlinear because of the addition and rotation, and solving it directly would be much less practical. The oracle is therefore the real entry point.

## Short exploit idea

The most promising exploit is:

1. use free `contribute()` calls to make `_scale > oracle.balance`
2. keep perturbing entropy until `oracle.getRotation() == 0`
3. for the exact execution block, solve `XOR(element(i)) = target`
4. call `solve(indices)` from a helper contract with calibrated gas

## Risks / unknowns

- The block-number synchronization must be handled carefully.
- The final gas stipend probably needs one local calibration pass.
- If too few indices are used, the generated matrix may not have full rank. Use a few hundred.

## Bottom line

I do not see a direct memory corruption or reentrancy bug. The challenge looks like a controlled-parameter crypto puzzle:

- `Oracle` lets you force a favorable rotation
- `Score` then becomes a linear XOR system for that block
- the final gas check is an execution-detail hurdle, not the core difficulty

That is the clearest path to a solve.
