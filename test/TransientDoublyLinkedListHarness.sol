// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TransientDoublyLinkedList} from "../src/TransientDoublyLinkedList.sol";

/// @dev External wrapper so Foundry tests and invariant handlers can call the library in one tx.
contract TransientDoublyLinkedListHarness {
    using TransientDoublyLinkedList for TransientDoublyLinkedList.List;

    function init(bytes32 namespace) external pure {
        TransientDoublyLinkedList.List memory list = _list(namespace);
        list.init();
    }

    function head(bytes32 namespace) external view returns (uint256) {
        return _list(namespace).head();
    }

    function tail(bytes32 namespace) external view returns (uint256) {
        return _list(namespace).tail();
    }

    function length(bytes32 namespace) external view returns (uint256) {
        return _list(namespace).length();
    }

    function nextNode(bytes32 namespace, uint256 nodeId) external view returns (uint256) {
        return _list(namespace).nextNode(nodeId);
    }

    function prevNode(bytes32 namespace, uint256 nodeId) external view returns (uint256) {
        return _list(namespace).prevNode(nodeId);
    }

    /// @dev Node id at position `index` from head (0-based). Reverts if out of range.
    function nodeAtIndex(bytes32 namespace, uint256 index) external view returns (uint256 nodeId) {
        TransientDoublyLinkedList.List memory list = _list(namespace);
        uint256 len = list.length();
        if (index >= len) revert("OOB");
        nodeId = list.head();
        for (uint256 i = 0; i < index; ) {
            nodeId = list.nextNode(nodeId);
            unchecked {
                ++i;
            }
        }
    }

    function insertAfter(bytes32 namespace, uint256 anchorAfter, uint256 value) external returns (uint256) {
        return _list(namespace).insertAfter(anchorAfter, value);
    }

    function insertBefore(bytes32 namespace, uint256 anchorBefore, uint256 value) external returns (uint256) {
        return _list(namespace).insertBefore(anchorBefore, value);
    }

    function depositAfter(bytes32 namespace, uint256 anchorAfter, uint256[] calldata values) external {
        uint256[] memory m = new uint256[](values.length);
        for (uint256 i = 0; i < values.length; i++) {
            m[i] = values[i];
        }
        _list(namespace).depositAfter(anchorAfter, m);
    }

    function depositBefore(bytes32 namespace, uint256 anchorBefore, uint256[] calldata values) external {
        uint256[] memory m = new uint256[](values.length);
        for (uint256 i = 0; i < values.length; i++) {
            m[i] = values[i];
        }
        _list(namespace).depositBefore(anchorBefore, m);
    }

    function popFront(bytes32 namespace) external returns (uint256) {
        return _list(namespace).popFront();
    }

    function popBack(bytes32 namespace) external returns (uint256) {
        return _list(namespace).popBack();
    }

    function deleteBackward(bytes32 namespace, uint256 ptr) external {
        _list(namespace).deleteBackward(ptr);
    }

    function deleteForward(bytes32 namespace, uint256 ptr) external {
        _list(namespace).deleteForward(ptr);
    }

    function toArray(bytes32 namespace) external view returns (uint256[] memory) {
        return _list(namespace).toArray();
    }

    function drainToArray(bytes32 namespace) external returns (uint256[] memory) {
        return _list(namespace).drainToArray();
    }

    function clear(bytes32 namespace) external {
        _list(namespace).clear();
    }

    function _list(bytes32 namespace) private pure returns (TransientDoublyLinkedList.List memory list) {
        list.namespace = namespace;
    }
}
