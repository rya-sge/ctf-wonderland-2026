// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract Factory {
    event Deployed(address addr);

    function deploy(bytes32 salt, bytes memory initcode) external returns (address addr) {
        assembly {
            addr := create2(0, add(initcode, 0x20), mload(initcode), salt)
        }
        require(addr != address(0), "create2 failed");
        emit Deployed(addr);
    }

    function predict(bytes32 salt, bytes32 initcodeHash) external view returns (address) {
        return address(uint160(uint256(keccak256(abi.encodePacked(
            bytes1(0xff),
            address(this),
            salt,
            initcodeHash
        )))));
    }
}
