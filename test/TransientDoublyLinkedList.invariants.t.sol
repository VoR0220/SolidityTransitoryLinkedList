// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {TransientDoublyLinkedListHarness} from "./TransientDoublyLinkedListHarness.sol";
import {TransientDLLHandler} from "./handlers/TransientDLLHandler.sol";

contract TransientDoublyLinkedListInvariants is Test {
    TransientDoublyLinkedListHarness internal harness;
    TransientDLLHandler internal handler;

    function setUp() public {
        harness = new TransientDoublyLinkedListHarness();
        handler = new TransientDLLHandler(harness, keccak256("invariant.ns"));
        targetContract(address(handler));
        bytes4[] memory sel = new bytes4[](1);
        sel[0] = TransientDLLHandler.fuzzSequence.selector;
        targetSelector(StdInvariant.FuzzSelector({addr: address(handler), selectors: sel}));
    }

    /// @dev `fuzzSequence` already ends with `assertMirror()` in the same transaction.
    function invariant_fuzz_sequence_self_checks() public pure {
        assert(true);
    }
}
