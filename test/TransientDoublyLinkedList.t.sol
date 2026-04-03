// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {TransientDoublyLinkedList} from "../src/TransientDoublyLinkedList.sol";
import {TransientDoublyLinkedListHarness} from "./TransientDoublyLinkedListHarness.sol";

contract TransientDoublyLinkedListTest is Test {
    using TransientDoublyLinkedList for TransientDoublyLinkedList.List;

    TransientDoublyLinkedListHarness internal harness;
    bytes32 internal constant NS = keccak256("test.list");

    function setUp() public {
        harness = new TransientDoublyLinkedListHarness();
    }

    function test_RevertZeroNamespaceView() public {
        TransientDoublyLinkedList.List memory list;
        vm.expectRevert(TransientDoublyLinkedList.InvalidNamespace.selector);
        this.externalLength(list);
    }

    function externalLength(TransientDoublyLinkedList.List memory list) external view returns (uint256) {
        return list.length();
    }

    function test_EmptyPopsRevert() public {
        vm.expectRevert(TransientDoublyLinkedList.Empty.selector);
        harness.popFront(NS);
        vm.expectRevert(TransientDoublyLinkedList.Empty.selector);
        harness.popBack(NS);
    }

    function test_SingleInsertAfterZero() public {
        harness.insertAfter(NS, 0, 42);
        assertEq(harness.length(NS), 1);
        uint256[] memory a = harness.toArray(NS);
        assertEq(a.length, 1);
        assertEq(a[0], 42);
    }

    function test_DepositAfterHead() public {
        harness.insertAfter(NS, 0, 1);
        uint256[] memory bulk = new uint256[](3);
        bulk[0] = 2;
        bulk[1] = 3;
        bulk[2] = 4;
        harness.depositAfter(NS, 0, bulk);
        uint256[] memory a = harness.toArray(NS);
        assertEq(a.length, 4);
        assertEq(a[0], 2);
        assertEq(a[1], 3);
        assertEq(a[2], 4);
        assertEq(a[3], 1);
    }

    function test_DepositBeforeTail() public {
        harness.insertAfter(NS, 0, 1);
        uint256[] memory bulk = new uint256[](2);
        bulk[0] = 10;
        bulk[1] = 11;
        harness.depositBefore(NS, 0, bulk);
        uint256[] memory a = harness.toArray(NS);
        assertEq(a.length, 3);
        assertEq(a[0], 1);
        assertEq(a[1], 10);
        assertEq(a[2], 11);
    }

    function test_DepositBeforeMiddle() public {
        harness.insertAfter(NS, 0, 1);
        harness.insertBefore(NS, 0, 3);
        uint256 mid = harness.nodeAtIndex(NS, 1);
        uint256[] memory bulk = new uint256[](2);
        bulk[0] = 20;
        bulk[1] = 21;
        harness.depositBefore(NS, mid, bulk);
        assertEq(harness.toArray(NS), _arr4(1, 20, 21, 3));
    }

    function test_PopFrontBack() public {
        harness.insertAfter(NS, 0, 1);
        harness.insertBefore(NS, 0, 2);
        harness.insertAfter(NS, 0, 0);
        assertEq(harness.popFront(NS), 0);
        assertEq(harness.popBack(NS), 2);
        assertEq(harness.popFront(NS), 1);
        assertEq(harness.length(NS), 0);
    }

    function test_DeleteBackwardForward() public {
        harness.insertAfter(NS, 0, 1);
        harness.insertBefore(NS, 0, 2);
        uint256 n3 = harness.insertBefore(NS, 0, 3);
        assertEq(harness.toArray(NS), _arr3(1, 2, 3));
        harness.deleteBackward(NS, n3);
        assertEq(harness.toArray(NS), _arr2(1, 3));
        harness.deleteForward(NS, harness.head(NS));
        assertEq(harness.toArray(NS), _arr1(1));
        uint256 sole = harness.head(NS);
        vm.expectRevert(TransientDoublyLinkedList.InvalidAnchor.selector);
        harness.deleteBackward(NS, sole);
    }

    function test_DrainClearsAndReusable() public {
        harness.insertAfter(NS, 0, 5);
        harness.insertBefore(NS, 0, 6);
        uint256[] memory d = harness.drainToArray(NS);
        assertEq(d.length, 2);
        assertEq(d[0], 5);
        assertEq(d[1], 6);
        assertEq(harness.length(NS), 0);
        harness.insertAfter(NS, 0, 7);
        assertEq(harness.toArray(NS), _arr1(7));
    }

    function test_ClearThenReuseSameTx() public {
        harness.insertAfter(NS, 0, 1);
        harness.clear(NS);
        harness.insertAfter(NS, 0, 2);
        assertEq(harness.toArray(NS), _arr1(2));
    }

    function test_InvalidAnchorEmptyInsertAfter() public {
        vm.expectRevert(TransientDoublyLinkedList.InvalidAnchor.selector);
        harness.insertAfter(NS, 1, 1);
    }

    function test_FuzzDequeMirror(uint256 seed) public {
        uint256 ops = bound(seed, 5, 80);
        uint256[] memory deque = new uint256[](0);
        for (uint256 i = 0; i < ops; i++) {
            uint256 r = uint256(keccak256(abi.encode(seed, i)));
            uint256 op = r % 6;
            uint256 v = r >> 128;
            if (op == 0) {
                harness.insertBefore(NS, 0, v);
                deque = _pushBackMem(deque, v);
            } else if (op == 1) {
                harness.insertAfter(NS, 0, v);
                deque = _pushFrontMem(deque, v);
            } else if (op == 2 && deque.length > 0) {
                uint256 ev = harness.popFront(NS);
                uint256 ev2;
                (deque, ev2) = _popFrontMem(deque);
                assertEq(ev, ev2);
            } else if (op == 3 && deque.length > 0) {
                uint256 ev = harness.popBack(NS);
                uint256 ev2;
                (deque, ev2) = _popBackMem(deque);
                assertEq(ev, ev2);
            } else if (op == 4) {
                harness.clear(NS);
                delete deque;
                deque = new uint256[](0);
            } else if (op == 5 && deque.length > 0) {
                uint256[] memory copy = harness.toArray(NS);
                assertEq(copy.length, deque.length);
                for (uint256 j = 0; j < copy.length; j++) {
                    assertEq(copy[j], deque[j]);
                }
            }
            _assertMirror(NS, deque);
        }
    }

    function _assertMirror(bytes32 ns, uint256[] memory deque) internal view {
        uint256[] memory onchain = harness.toArray(ns);
        assertEq(onchain.length, deque.length);
        for (uint256 j = 0; j < onchain.length; j++) {
            assertEq(onchain[j], deque[j]);
        }
    }

    function _pushBackMem(uint256[] memory a, uint256 v) internal pure returns (uint256[] memory) {
        uint256[] memory b = new uint256[](a.length + 1);
        for (uint256 i = 0; i < a.length; i++) {
            b[i] = a[i];
        }
        b[a.length] = v;
        return b;
    }

    function _pushFrontMem(uint256[] memory a, uint256 v) internal pure returns (uint256[] memory) {
        uint256[] memory b = new uint256[](a.length + 1);
        b[0] = v;
        for (uint256 i = 0; i < a.length; i++) {
            b[i + 1] = a[i];
        }
        return b;
    }

    function _popFrontMem(uint256[] memory a) internal pure returns (uint256[] memory rest, uint256 v) {
        require(a.length > 0);
        v = a[0];
        rest = new uint256[](a.length - 1);
        for (uint256 i = 1; i < a.length; i++) {
            rest[i - 1] = a[i];
        }
    }

    function _popBackMem(uint256[] memory a) internal pure returns (uint256[] memory rest, uint256 v) {
        require(a.length > 0);
        v = a[a.length - 1];
        rest = new uint256[](a.length - 1);
        for (uint256 i = 0; i < a.length - 1; i++) {
            rest[i] = a[i];
        }
    }

    function _arr1(uint256 a) internal pure returns (uint256[] memory x) {
        x = new uint256[](1);
        x[0] = a;
    }

    function _arr2(uint256 a, uint256 b) internal pure returns (uint256[] memory x) {
        x = new uint256[](2);
        x[0] = a;
        x[1] = b;
    }

    function _arr3(uint256 a, uint256 b, uint256 c) internal pure returns (uint256[] memory x) {
        x = new uint256[](3);
        x[0] = a;
        x[1] = b;
        x[2] = c;
    }

    function _arr4(uint256 a, uint256 b, uint256 c, uint256 d) internal pure returns (uint256[] memory x) {
        x = new uint256[](4);
        x[0] = a;
        x[1] = b;
        x[2] = c;
        x[3] = d;
    }
}
