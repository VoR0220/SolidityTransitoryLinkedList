// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TransientDoublyLinkedListHarness} from "../TransientDoublyLinkedListHarness.sol";

/// @dev Ghost list in storage vs transient list on `harness`. Per-op helpers are for unit tests.
/// Invariant fuzzing must batch work in **one** external call — Foundry runs the invariant check
/// in a new transaction, which clears EIP-1153 transient storage between calls.
contract TransientDLLHandler {
    TransientDoublyLinkedListHarness public immutable harness;
    bytes32 public immutable ns;

    uint256[] internal ghost;

    constructor(TransientDoublyLinkedListHarness h, bytes32 namespace_) {
        harness = h;
        ns = namespace_;
    }

    function ghostLength() external view returns (uint256) {
        return ghost.length;
    }

    function ghostValues() external view returns (uint256[] memory) {
        return _copyGhost();
    }

    /// @notice Single-transaction adversarial sequence (for Foundry `[invariant]` + `targetSelector`).
    function fuzzSequence(uint256 seedA, uint256 seedB) external {
        harness.clear(ns);
        delete ghost;

        uint256 steps = 4 + (seedA % 20);
        for (uint256 i = 0; i < steps; i++) {
            uint256 r = uint256(keccak256(abi.encode(seedA, seedB, i, ns)));
            _fuzzStep(r);
        }
        assertMirror();
    }

    function _fuzzStep(uint256 r) internal {
        uint256 op = r % 7;
        uint256 v = r >> 128;

        if (op == 0) {
            harness.insertBefore(ns, 0, v);
            ghost.push(v);
        } else if (op == 1) {
            harness.insertAfter(ns, 0, v);
            _ghostUnshift(v);
        } else if (op == 2) {
            if (ghost.length == 0) return;
            uint256 ev = harness.popBack(ns);
            require(ev == ghost[ghost.length - 1], "popBack mismatch");
            ghost.pop();
        } else if (op == 3) {
            if (ghost.length == 0) return;
            uint256 ev = harness.popFront(ns);
            require(ev == ghost[0], "popFront mismatch");
            _ghostShift();
        } else if (op == 4) {
            harness.clear(ns);
            delete ghost;
        } else if (op == 5) {
            uint256[] memory chunk = new uint256[](2);
            chunk[0] = v;
            chunk[1] = v ^ 1;
            uint256 n = ghost.length;
            if (n == 0) {
                harness.depositAfter(ns, 0, chunk);
                ghost.push(chunk[0]);
                ghost.push(chunk[1]);
            } else {
                uint256 idx = r % n;
                uint256 node = harness.nodeAtIndex(ns, idx);
                harness.depositAfter(ns, node, chunk);
                _ghostInsertAfter(idx, chunk);
            }
        } else if (op == 6) {
            uint256[] memory chunk = new uint256[](2);
            chunk[0] = v;
            chunk[1] = v ^ 1;
            uint256 n = ghost.length;
            if (n == 0) {
                harness.depositBefore(ns, 0, chunk);
                ghost.push(chunk[0]);
                ghost.push(chunk[1]);
            } else {
                uint256 idx = r % n;
                uint256 node = harness.nodeAtIndex(ns, idx);
                harness.depositBefore(ns, node, chunk);
                _ghostInsertBefore(idx, chunk);
            }
        }
    }

    function opPushBack(uint256 v) external {
        harness.insertBefore(ns, 0, v);
        ghost.push(v);
    }

    function opPushFront(uint256 v) external {
        harness.insertAfter(ns, 0, v);
        _ghostUnshift(v);
    }

    function opPopFront() external {
        if (ghost.length == 0) return;
        uint256 ev = harness.popFront(ns);
        require(ev == ghost[0], "popFront mismatch");
        _ghostShift();
    }

    function opPopBack() external {
        if (ghost.length == 0) return;
        uint256 ev = harness.popBack(ns);
        require(ev == ghost[ghost.length - 1], "popBack mismatch");
        ghost.pop();
    }

    function opClear() external {
        harness.clear(ns);
        delete ghost;
    }

    function opDepositAfter(uint256 idxSeed, uint256 a, uint256 b) external {
        uint256[] memory chunk = new uint256[](2);
        chunk[0] = a;
        chunk[1] = b;
        uint256 n = ghost.length;
        if (n == 0) {
            harness.depositAfter(ns, 0, chunk);
            ghost.push(a);
            ghost.push(b);
            return;
        }
        uint256 idx = idxSeed % n;
        uint256 node = harness.nodeAtIndex(ns, idx);
        harness.depositAfter(ns, node, chunk);
        _ghostInsertAfter(idx, chunk);
    }

    function opDepositBefore(uint256 idxSeed, uint256 a, uint256 b) external {
        uint256[] memory chunk = new uint256[](2);
        chunk[0] = a;
        chunk[1] = b;
        uint256 n = ghost.length;
        if (n == 0) {
            harness.depositBefore(ns, 0, chunk);
            ghost.push(a);
            ghost.push(b);
            return;
        }
        uint256 idx = idxSeed % n;
        uint256 node = harness.nodeAtIndex(ns, idx);
        harness.depositBefore(ns, node, chunk);
        _ghostInsertBefore(idx, chunk);
    }

    function assertMirror() public view {
        uint256[] memory onchain = harness.toArray(ns);
        require(onchain.length == ghost.length, "len");
        for (uint256 i = 0; i < onchain.length; i++) {
            require(onchain[i] == ghost[i], "val");
        }
        _assertLinks();
    }

    function _assertLinks() internal view {
        uint256 len = harness.length(ns);
        if (len == 0) return;
        uint256 h = harness.head(ns);
        uint256 t = harness.tail(ns);
        require(harness.prevNode(ns, h) == 0, "head prev");
        require(harness.nextNode(ns, t) == 0, "tail next");
        uint256 cur = h;
        for (uint256 i = 0; i < len; i++) {
            uint256 nx = harness.nextNode(ns, cur);
            if (i + 1 == len) {
                require(nx == 0, "tail walk");
            } else {
                require(harness.prevNode(ns, nx) == cur, "sym");
                cur = nx;
            }
        }
    }

    function _copyGhost() internal view returns (uint256[] memory g) {
        g = new uint256[](ghost.length);
        for (uint256 i = 0; i < ghost.length; i++) {
            g[i] = ghost[i];
        }
    }

    function _ghostUnshift(uint256 v) internal {
        ghost.push(0);
        for (uint256 i = ghost.length - 1; i > 0; i--) {
            ghost[i] = ghost[i - 1];
        }
        ghost[0] = v;
    }

    function _ghostShift() internal {
        for (uint256 i = 1; i < ghost.length; i++) {
            ghost[i - 1] = ghost[i];
        }
        ghost.pop();
    }

    function _ghostInsertAfter(uint256 idx, uint256[] memory vals) internal {
        uint256 n = ghost.length;
        uint256 m = vals.length;
        uint256[] memory ng = new uint256[](n + m);
        for (uint256 i = 0; i <= idx; i++) {
            ng[i] = ghost[i];
        }
        for (uint256 j = 0; j < m; j++) {
            ng[idx + 1 + j] = vals[j];
        }
        for (uint256 k = idx + 1; k < n; k++) {
            ng[k + m] = ghost[k];
        }
        delete ghost;
        for (uint256 t = 0; t < ng.length; t++) {
            ghost.push(ng[t]);
        }
    }

    function _ghostInsertBefore(uint256 idx, uint256[] memory vals) internal {
        if (idx == 0) {
            for (uint256 j = vals.length; j > 0; j--) {
                _ghostUnshift(vals[j - 1]);
            }
            return;
        }
        _ghostInsertAfter(idx - 1, vals);
    }
}
