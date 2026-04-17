// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/interfaces/IERC1271.sol";
import "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

contract MockSmartWallet is IERC1271, ERC1155Holder {
    using ECDSA for bytes32;

    address public owner;

    constructor(address owner_) {
        owner = owner_;
    }

    function isValidSignature(
        bytes32 hash,
        bytes memory signature
    ) external view override returns (bytes4) {
        address recovered = hash.recover(signature);
        if (recovered == owner) {
            return 0x1626ba7e;
        }
        return 0xffffffff;
    }

    function supportsInterface(
        bytes4 interfaceId
    ) public view override(ERC1155Holder) returns (bool) {
        return interfaceId == type(IERC1271).interfaceId || super.supportsInterface(interfaceId);
    }
}
