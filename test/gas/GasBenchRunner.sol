// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TransientDoublyLinkedList} from "../../src/TransientDoublyLinkedList.sol";
import {DoubleEndedQueue} from "@openzeppelin/contracts/utils/structs/DoubleEndedQueue.sol";

/// @dev Isolated contract so storage deque and transient DLL each have a stable context.
contract GasBenchRunner {
    using TransientDoublyLinkedList for TransientDoublyLinkedList.List;
    using DoubleEndedQueue for DoubleEndedQueue.Bytes32Deque;

    DoubleEndedQueue.Bytes32Deque internal _deque;
    bytes32 internal immutable _dllNs;

    constructor() {
        _dllNs = keccak256("gas.bench.runner");
    }

    function ozPushPopClear(uint256 n) external {
        for (uint256 i = 0; i < n; i++) {
            _deque.pushBack(bytes32(i));
        }
        for (uint256 i = 0; i < n; i++) {
            _deque.popBack();
        }
        _deque.clear();
    }

    function dllPushPopClear(uint256 n) external {
        TransientDoublyLinkedList.List memory list;
        list.namespace = _dllNs;
        list.clear();
        for (uint256 i = 0; i < n; i++) {
            list.pushBack(i);
        }
        for (uint256 i = 0; i < n; i++) {
            list.popBack();
        }
        list.clear();
    }

    /// @dev DLL-only: build `n` nodes, bulk-insert 4 values after the middle node, then clear.
    function dllDepositMiddleClear(uint256 n) external {
        TransientDoublyLinkedList.List memory list;
        list.namespace = _dllNs;
        list.clear();
        for (uint256 i = 0; i < n; i++) {
            list.pushBack(i);
        }
        uint256 mid = n / 2;
        uint256 anchor = _nodeAtIndex(list, mid);
        uint256[] memory chunk = new uint256[](4);
        chunk[0] = 1001;
        chunk[1] = 1002;
        chunk[2] = 1003;
        chunk[3] = 1004;
        list.depositAfter(anchor, chunk);
        list.clear();
    }

    function dllToArrayClear(uint256 n) external {
        TransientDoublyLinkedList.List memory list;
        list.namespace = _dllNs;
        list.clear();
        for (uint256 i = 0; i < n; i++) {
            list.pushBack(i);
        }
        list.toArray();
        list.clear();
    }

    /// @dev OZ: walk `at` then `clear` (mapping slots are not wiped — see OZ NatSpec).
    function ozScanAtClear(uint256 n) external {
        for (uint256 i = 0; i < n; i++) {
            _deque.pushBack(bytes32(i));
        }
        for (uint256 i = 0; i < n; i++) {
            _deque.at(i);
        }
        _deque.clear();
    }

    function _nodeAtIndex(TransientDoublyLinkedList.List memory list, uint256 index)
        internal
        view
        returns (uint256 nodeId)
    {
        uint256 len = list.length();
        require(index < len, "oob");
        nodeId = list.head();
        for (uint256 i = 0; i < index; i++) {
            nodeId = list.nextNode(nodeId);
        }
    }
}
