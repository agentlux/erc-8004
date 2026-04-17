// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../Erc8004IdentityRegistry.sol";

contract Erc8004IdentityRegistryV2Mock is Erc8004IdentityRegistry {
    function version() external pure returns (string memory) {
        return "2.0.0";
    }
}
