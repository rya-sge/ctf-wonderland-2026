# UECallNft Analysis

## Scope

- [`src/UECallNft.sol`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/UECallNft.sol)
- [`src/Challenge.sol`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/Challenge.sol)
- [`script/Deploy.s.sol`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/script/Deploy.s.sol)

## High-Level Summary

The challenge is solvable because `sellNft` lets an arbitrary caller destroy any existing NFT and, before doing so, perform an external call that can make the NFT contract call its own `mintOwner` function. Since `mintOwner` treats `address(this)` as the owner, the contract can mint NFTs to any recipient during that self-call.

The deployment script initially mints five NFTs and transfers them away from the deployer. Those token IDs can then be burned by attackers and replaced with five fresh NFTs minted to the player, satisfying the challenge without paying mint price.

## Relevant State

- `PRICE = 0.01 ether`
- `uecsInCirculation` tracks live supply and is capped at 10 in mint paths
- `hasSold[address]` allows each caller to use `sellNft` once
- `onlyOwner` is defined as `msg.sender == address(this)`

## Primary Finding

### 1. Unauthorized burn plus privileged self-call in `sellNft`

Location:
- [`src/UECallNft.sol:26`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/UECallNft.sol#L26)
- [`src/UECallNft.sol:47`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/UECallNft.sol#L47)
- [`src/UECallNft.sol:66`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/UECallNft.sol#L66)

Issue:
- `sellNft(uint256 _id, address _recipient, bytes calldata _data)` never verifies that `msg.sender` owns `_id` or is approved to manage it.
- The function performs `_recipient.call(...)` before burning the token.
- `mintOwner(address _recipient)` is protected by `onlyOwner`, but `onlyOwner` accepts calls where `msg.sender == address(this)`.

Relevant code:

```solidity
function sellNft(uint256 _id, address _recipient, bytes calldata _data) external hasSoldCheck {
  if (address(this).balance < PRICE >> 2) revert ContractOutOfFunds();
  (bool _success,) = _recipient.call{value: PRICE >> 2}(_data);
  --uecsInCirculation;
  _burn(_id);
  if (!_success) revert CallFailure();
}

function mintOwner(address _recipient) external payable onlyOwner {
  if (++uecsInCirculation > 10) revert TooManyInCirculation();
  _safeMint(_recipient, ++id);
}

modifier onlyOwner() {
  if (msg.sender != address(this)) revert OnlyOwner();
  _;
}
```

Impact:
- Any caller can target any live token ID.
- By setting `_recipient = address(this)` and `_data = abi.encodeCall(UECallNft.mintOwner, (player))`, the contract calls itself and successfully executes `mintOwner(player)`.
- After that external call returns, `sellNft` decrements supply and burns the chosen token ID.
- Net effect: an attacker can destroy someone else’s NFT and mint a new NFT to an arbitrary recipient in the same transaction.

Why it works:
1. `sellNft` checks only whether the caller has used the sell path before.
2. The contract has enough ETH from the initial five paid mints in deployment.
3. A call from the contract to itself satisfies `onlyOwner`.
4. Burning happens after the external call, so the attacker gets the mint before state cleanup.

Exploit path against the challenge:
1. Deployment mints token IDs `1` through `5` and transfers them to fixed addresses.
2. The player uses five distinct caller addresses or helper contracts, because `hasSold` is keyed by caller.
3. Each helper calls `sellNft(id, address(nft), abi.encodeCall(UECallNft.mintOwner, (PLAYER)))`.
4. Each call burns one of IDs `1..5` and mints one fresh NFT to `PLAYER`.
5. After five calls, `balanceOf(PLAYER) >= 5` and the challenge is solved.

Severity:
- Critical for the challenge objective.
- In a real NFT contract this is a combination of unauthorized asset destruction and arbitrary privileged minting.

## Secondary Observations

### 2. `sellNft` violates checks-effects-interactions

Location:
- [`src/UECallNft.sol:26`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/UECallNft.sol#L26)

The external call is made before burning the token and before marking `hasSold[msg.sender] = true` in the modifier epilogue. This broadens the attack surface and is the reason the self-call to `mintOwner` is reachable in the same execution path.

### 3. `onlyOwner` is a misleading name

Location:
- [`src/UECallNft.sol:66`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/UECallNft.sol#L66)

This is not ownership in the usual sense. There is no externally controlled owner account. The modifier only authorizes calls originating from the contract itself, which is a dangerous pattern when any external function can trigger arbitrary self-calls.

## Recommended Remediation

1. Require `msg.sender` to own the token or be approved before allowing `sellNft`.
2. Burn first, update accounting first, and set `hasSold` before any external interaction.
3. Remove arbitrary call execution from `sellNft`; a refund function should not accept unrestricted target plus calldata.
4. Replace `onlyOwner` with standard ownership if privileged minting or withdrawals are intended.

## Conclusion

The challenge hinges on one core design flaw: `sellNft` gives users an arbitrary external call primitive while also allowing them to burn any token ID. Because the contract treats self-calls as owner-authorized, that primitive reaches `mintOwner` and lets attackers mint NFTs to the player for free. The initial five NFTs created in deployment provide exactly the inventory needed to execute the attack five times and satisfy [`src/Challenge.sol:13`](/home/ryan/Downloads/ctf/uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/src/Challenge.sol#L13).
