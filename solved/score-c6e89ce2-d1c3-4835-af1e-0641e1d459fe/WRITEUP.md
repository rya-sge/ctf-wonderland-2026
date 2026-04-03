# Score write-up

Flag: `WCTF{x0r_l1n34r1ty_g0es_brrrr}`

## Challenge overview

The instance deploys:

- an `Oracle` funded with `1.337 ether`
- a `Score` contract funded with `10 ether`

The challenge is solved when `Score` is drained:

```solidity
function isSolved() external view returns (bool _result) {
    assembly {
        _result := iszero(selfbalance())
    }
}
```

So the job is to make `Score.solve(...)` accept our input and send all ETH to the player.

## Contracts

### `Oracle`

The useful bugs are:

1. `contributorCount` counts calls, not unique addresses.
2. `contribute(uint256 _value)` does not require `msg.value == _value`.
3. `_scale` is fully attacker-controlled through `_value`.
4. Private storage is readable on-chain with `eth_getStorageAt`.

This means we can:

- satisfy the `MIN_CONTRIBUTORS = 3` gate alone
- grow `_scale` for free
- read the current private `_entropy` directly from storage slot `0`

### `Score`

`solve()` does:

1. compute `target = keccak256(seed, block.number)`
2. fetch `r = oracle.getRotation()`
3. fold attacker-chosen `element(i)` values into an accumulator
4. require accumulator equals target
5. pay the whole balance to the player
6. enforce a post-execution gas check

The fold logic is:

```solidity
mask := (1 << r) - 1
temp := accumulator + (element & mask)
temp := or(shl(r, temp), shr(sub(256, r), temp))
accumulator := xor(temp, element)
```

## Core insight: force `rotation = 0`

If `r == 0`, the whole recurrence collapses to:

```text
accumulator = accumulator ^ element
```

because:

- `mask = 0`
- the rotation by `0` is a no-op

So the puzzle becomes:

```text
element[i1] ^ element[i2] ^ ... ^ element[ik] == target
```

That is just linear algebra over `GF(2)`.

## How to force `r = 0`

`Oracle.getRotation()` depends on `_entropy`, `_scale`, `contributorCount`, and `selfbalance()`.

The useful simplification is:

```solidity
let _reconstructed := xor(mul(div(selfbalance(), _s), _s), mod(selfbalance(), _s))
```

If `_scale > selfbalance()`, then:

- `div(balance, scale) == 0`
- `mod(balance, scale) == balance`
- `_reconstructed == balance`

Since the oracle balance is fixed at `1.337 ether`, we can make the `scale` condition true with free fake contributions.

The slow approach is to brute-force repeated `contribute()` calls until `getRotation() == 0`.

The better approach is what we used in `solve2.py`:

1. read live `_entropy`, `_scale`, and `contributorCount` from storage slots `0`, `1`, `2`
2. if needed, add the minimal number of contributions to satisfy `contributorCount >= 3`
3. if needed, add enough fake contribution value so `_scale > selfbalance()`
4. simulate the exact next entropy updates off-chain
5. search for a contribution value that makes the next rotation equal `0`
6. send that deterministic contribution sequence

This avoids dozens or hundreds of mined calibration transactions.

## Solving the XOR system

Once `rotation = 0`, for a chosen block `B`:

- `target = keccak256(seed, B)`
- `element(i) = keccak256(seed, i, B)`

We generate a few hundred `element(i)` values and solve:

```text
XOR(subset of elements) = target
```

using Gaussian elimination over `GF(2)` on 256-bit vectors.

This gives a subset of indices that should satisfy `Score.solve(indices)` for that exact block.

## Final obstacle: the gas gate

After paying out, `Score.solve()` checks:

```solidity
gasLimit = uint256(keccak256(abi.encodePacked(seed, block.number))) % 40000 + 10000;
if gt(gas(), gasLimit) revert
```

Important detail:

- the same `keccak256(seed, block.number)` expression also defines `target`
- so the final call must happen with a carefully chosen gas stipend

The solution was to deploy a helper contract that does:

```solidity
score.call{gas: callGas}(abi.encodeWithSignature("solve(uint256[])", indices));
```

Then:

1. use `eth_call` against the helper in the `pending` or `latest` block context
2. probe different inner `callGas` values
3. find one that makes the subcall succeed
4. send the real transaction with that same gas choice

The important synchronization constraint is that the chosen `indices` are valid only for the exact block number used to build `target`. If the final transaction lands in a different block, the subset-XOR solution must be recomputed.

## Practical exploit flow

1. Connect to the private RPC from the challenge launcher.
2. Read `ORACLE` and `SCORE` addresses from `Challenge`.
3. Read oracle storage directly and deterministically compute the minimal contribution sequence that sets `rotation = 0`.
4. Send the minimal required oracle contribution(s).
5. Read `seed` from `Score`.
6. For the current/pending block, solve the XOR subset equation.
7. Use the helper contract to search for a working inner gas value.
8. Send the real solve call through the helper.
9. Verify `Challenge.isSolved() == true`.
10. Retrieve the flag.

## Why the challenge works

The intended idea is that the oracle converts a nonlinear accumulator puzzle into a linear one. Once rotation is zero, the challenge stops being about clever algebraic manipulation inside the loop and becomes:

- control a bad randomness source
- reduce to subset-XOR
- solve the linear system
- manage execution gas precisely

That matches the final flag:

`WCTF{x0r_l1n34r1ty_g0es_brrrr}`
