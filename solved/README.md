# Solved Challenges

This directory contains challenges with a completed exploit path, working local scripts, and at least one writeup or analysis file.

## Challenge Index

- `infinity-send-cbdf5d42-b056-4079-b942-2eb25044fe6d/`: calldata-validation mismatch challenge. Vulnerability: manual ABI parsing accepts out-of-bounds offsets. Exploit: send malformed calldata that passes local checks but reverts in the downstream contract.
- `liquid-omens-7064e987-d8d7-4dba-9ecf-cb1235dad6aa/`: liquidation/signature challenge. Vulnerability: parser mismatch between a fixed-offset preview hash and standard ABI decoding. Exploit: get a benign command signed, then execute `settleLot()` instead.
- `meridian-concordat-0827164a-93d0-4ee0-8db3-317eac784516/`: multi-contract EIP-7702 reserve-station challenge. Vulnerabilities: several broken initialization and authorization assumptions across delegated implementations. Exploit: chain those flaws to transfer mint capacity and mint MRC directly to the player.
- `score-c6e89ce2-d1c3-4835-af1e-0641e1d459fe/`: oracle/gas puzzle. Vulnerability: attacker-controlled oracle calibration and readable private state collapse the solve condition into XOR linear algebra. Exploit: force rotation to zero, solve the subset equation, then hit the narrow gas window.
- `uecallnft-99e2ebec-b000-47df-8234-c3ede936ba97/`: NFT mint challenge. Vulnerabilities: arbitrary burn in `sellNft`, user-controlled external call, and a self-call-only owner check. Exploit: use `sellNft` as a call primitive to reach `mintOwner` and mint free NFTs.

## Common Files

- `WRITEUP.md` or `writeup.md`: final exploit explanation.
- `ANALYSIS.md`: rougher notes or intermediate reasoning.
- `challenge.md`, `SETUP.md`: challenge prompt and setup instructions.
- `solve*.py`: exploit implementations or alternate solve strategies.
