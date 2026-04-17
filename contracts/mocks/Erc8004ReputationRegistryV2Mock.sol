// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../Erc8004ReputationRegistry.sol";

contract Erc8004ReputationRegistryV2Mock is Erc8004ReputationRegistry {
    function version() external pure returns (string memory) {
        return "2.0.0";
    }
}
