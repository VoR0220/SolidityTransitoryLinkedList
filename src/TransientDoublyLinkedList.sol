// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Doubly linked list of `uint256` values in EIP-1153 transient storage (per-transaction).
/// @dev Node id `0` is reserved as null. Namespace `bytes32(0)` is invalid — use `init` with a non-zero id.
/// Packing (Solady-style): 31-bit indices; `head|tail` share one word; `length` and `nextId` stay in **separate** slots
/// so length bumps stay single `tstore` (no RMW). Each node stores `prev|next` packed + one `value` word (2 slots vs 3).
/// Max `2^31 - 1` nodes per list per tx. Neighbor updates RMW the links word — net effect vs 3-slot nodes is workload-dependent.
library TransientDoublyLinkedList {
    error Empty();
    error InvalidNamespace();
    error InvalidAnchor();
    error ListFull();

    struct List {
        bytes32 namespace;
    }

    uint256 private constant META_HT = 1;
    uint256 private constant META_LENGTH = 2;
    uint256 private constant META_NEXT_ID = 3;
    uint256 private constant NODE_LINKS = 4;
    uint256 private constant NODE_VALUE = 5;

    /// @dev 31-bit fields (same width as Solady `RedBlackTreeLib` node keys).
    uint256 private constant MASK = (1 << 31) - 1;

    function init(List memory list) internal pure {
        if (list.namespace == bytes32(0)) revert InvalidNamespace();
    }

    function head(List memory list) internal view returns (uint256 nodeId) {
        _requireNs(list);
        (nodeId,) = _readHeadTail(list.namespace);
    }

    function tail(List memory list) internal view returns (uint256 nodeId) {
        _requireNs(list);
        (, nodeId) = _readHeadTail(list.namespace);
    }

    function length(List memory list) internal view returns (uint256 len) {
        _requireNs(list);
        len = _tload(_metaSlot(list.namespace, META_LENGTH));
    }

    function nextNode(List memory list, uint256 nodeId) internal view returns (uint256) {
        _requireNs(list);
        (, uint256 nx) = _readLinks(list.namespace, nodeId);
        return nx;
    }

    function prevNode(List memory list, uint256 nodeId) internal view returns (uint256) {
        _requireNs(list);
        (uint256 pr,) = _readLinks(list.namespace, nodeId);
        return pr;
    }

    function frontValue(List memory list) internal view returns (uint256 v) {
        uint256 h = head(list);
        if (h == 0) revert Empty();
        return _tload(_nodeSlot(list.namespace, h, NODE_VALUE));
    }

    function backValue(List memory list) internal view returns (uint256 v) {
        uint256 t = tail(list);
        if (t == 0) revert Empty();
        return _tload(_nodeSlot(list.namespace, t, NODE_VALUE));
    }

    function pushFront(List memory list, uint256 value) internal returns (uint256 newNode) {
        return insertAfter(list, 0, value);
    }

    function pushBack(List memory list, uint256 value) internal returns (uint256 newNode) {
        return insertBefore(list, 0, value);
    }

    /// @notice Insert `value` after node `anchorAfter`. `anchorAfter == 0` inserts at the head. Reverts if list empty and `anchorAfter != 0`.
    function insertAfter(List memory list, uint256 anchorAfter, uint256 value) internal returns (uint256 newNode) {
        _requireNs(list);
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));

        if (len == 0) {
            if (anchorAfter != 0) revert InvalidAnchor();
            return _insertSingleton(ns, value);
        }

        newNode = _allocId(ns);
        _tstore(_nodeSlot(ns, newNode, NODE_VALUE), value);

        if (anchorAfter == 0) {
            (uint256 oldHead,) = _readHeadTail(ns);
            _writeLinks(ns, newNode, 0, oldHead);
            _setPrev(ns, oldHead, newNode);
            _writeHeadTail(ns, newNode, _readTail(ns));
        } else {
            (, uint256 nextAfter) = _readLinks(ns, anchorAfter);
            _writeLinks(ns, newNode, anchorAfter, nextAfter);
            _setNext(ns, anchorAfter, newNode);
            if (nextAfter != 0) {
                _setPrev(ns, nextAfter, newNode);
            } else {
                _writeHeadTail(ns, _readHead(ns), newNode);
            }
        }

        _tstore(_metaSlot(ns, META_LENGTH), len + 1);
    }

    /// @notice Insert `value` before node `anchorBefore`. `anchorBefore == 0` appends at the tail. Reverts if list empty and `anchorBefore != 0`.
    function insertBefore(List memory list, uint256 anchorBefore, uint256 value) internal returns (uint256 newNode) {
        _requireNs(list);
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));

        if (len == 0) {
            if (anchorBefore != 0) revert InvalidAnchor();
            return _insertSingleton(ns, value);
        }

        newNode = _allocId(ns);
        _tstore(_nodeSlot(ns, newNode, NODE_VALUE), value);

        if (anchorBefore == 0) {
            (, uint256 oldTail) = _readHeadTail(ns);
            _writeLinks(ns, newNode, oldTail, 0);
            _setNext(ns, oldTail, newNode);
            _writeHeadTail(ns, _readHead(ns), newNode);
        } else {
            (uint256 prevBefore,) = _readLinks(ns, anchorBefore);
            _writeLinks(ns, newNode, prevBefore, anchorBefore);
            _setPrev(ns, anchorBefore, newNode);
            if (prevBefore != 0) {
                _setNext(ns, prevBefore, newNode);
            } else {
                _writeHeadTail(ns, newNode, _readTail(ns));
            }
        }

        _tstore(_metaSlot(ns, META_LENGTH), len + 1);
    }

    /// @dev Inserts values in order immediately after `anchorAfter` (same rules as `insertAfter`).
    function depositAfter(List memory list, uint256 anchorAfter, uint256[] memory values) internal {
        if (values.length == 0) return;
        uint256 anchor = anchorAfter;
        for (uint256 i = 0; i < values.length; ) {
            anchor = insertAfter(list, anchor, values[i]);
            unchecked {
                ++i;
            }
        }
    }

    /// @dev Inserts values in order immediately before `anchorBefore` (same rules as `insertBefore`).
    function depositBefore(List memory list, uint256 anchorBefore, uint256[] memory values) internal {
        if (values.length == 0) return;
        for (uint256 i = 0; i < values.length; ) {
            insertBefore(list, anchorBefore, values[i]);
            unchecked {
                ++i;
            }
        }
    }

    function popFront(List memory list) internal returns (uint256 value) {
        _requireNs(list);
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));
        if (len == 0) revert Empty();

        uint256 h = _readHead(ns);
        value = _tload(_nodeSlot(ns, h, NODE_VALUE));
        (, uint256 nh) = _readLinks(ns, h);

        _clearNode(ns, h);

        if (nh == 0) {
            _writeHeadTail(ns, 0, 0);
        } else {
            _setPrev(ns, nh, 0);
            _writeHeadTail(ns, nh, _readTail(ns));
        }

        _tstore(_metaSlot(ns, META_LENGTH), len - 1);
    }

    function popBack(List memory list) internal returns (uint256 value) {
        _requireNs(list);
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));
        if (len == 0) revert Empty();

        uint256 t = _readTail(ns);
        value = _tload(_nodeSlot(ns, t, NODE_VALUE));
        (uint256 pt,) = _readLinks(ns, t);

        _clearNode(ns, t);

        if (pt == 0) {
            _writeHeadTail(ns, 0, 0);
        } else {
            _setNext(ns, pt, 0);
            _writeHeadTail(ns, _readHead(ns), pt);
        }

        _tstore(_metaSlot(ns, META_LENGTH), len - 1);
    }

    /// @notice Removes the predecessor of `ptr`. Reverts if `ptr` is head or list empty.
    function deleteBackward(List memory list, uint256 ptr) internal {
        _requireNs(list);
        if (ptr == 0) revert InvalidAnchor();
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));
        if (len == 0) revert Empty();

        (uint256 pred,) = _readLinks(ns, ptr);
        if (pred == 0) revert InvalidAnchor();

        _unlink(ns, pred, len);
    }

    /// @notice Removes the successor of `ptr`. Reverts if `ptr` is tail.
    function deleteForward(List memory list, uint256 ptr) internal {
        _requireNs(list);
        if (ptr == 0) revert InvalidAnchor();
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));
        if (len == 0) revert Empty();

        (, uint256 succ) = _readLinks(ns, ptr);
        if (succ == 0) revert InvalidAnchor();

        _unlink(ns, succ, len);
    }

    function toArray(List memory list) internal view returns (uint256[] memory out) {
        _requireNs(list);
        bytes32 ns = list.namespace;
        uint256 len = _tload(_metaSlot(ns, META_LENGTH));
        out = new uint256[](len);
        uint256 cur = _readHead(ns);
        for (uint256 i = 0; i < len; ) {
            out[i] = _tload(_nodeSlot(ns, cur, NODE_VALUE));
            (, cur) = _readLinks(ns, cur);
            unchecked {
                ++i;
            }
        }
    }

    /// @notice Copies values to memory, then clears all transient slots used by this list (metadata, nodes 1..lastId).
    function drainToArray(List memory list) internal returns (uint256[] memory out) {
        out = toArray(list);
        clear(list);
    }

    /// @notice Zeros metadata and every allocated node so the namespace can be reused in the same transaction.
    function clear(List memory list) internal {
        _requireNs(list);
        bytes32 ns = list.namespace;
        uint256 lastId = _tload(_metaSlot(ns, META_NEXT_ID));
        for (uint256 id = 1; id <= lastId; ) {
            _clearNode(ns, id);
            unchecked {
                ++id;
            }
        }
        _tstore(_metaSlot(ns, META_HT), 0);
        _tstore(_metaSlot(ns, META_LENGTH), 0);
        _tstore(_metaSlot(ns, META_NEXT_ID), 0);
    }

    function _requireNs(List memory list) private pure {
        if (list.namespace == bytes32(0)) revert InvalidNamespace();
    }

    function _readHead(bytes32 ns) private view returns (uint256 h) {
        (h,) = _readHeadTail(ns);
    }

    function _readTail(bytes32 ns) private view returns (uint256 t) {
        (, t) = _readHeadTail(ns);
    }

    function _readHeadTail(bytes32 ns) private view returns (uint256 h, uint256 t) {
        uint256 w = _tload(_metaSlot(ns, META_HT));
        h = w & MASK;
        t = (w >> 31) & MASK;
    }

    function _writeHeadTail(bytes32 ns, uint256 h, uint256 t) private {
        _tstore(_metaSlot(ns, META_HT), _pack2(h, t));
    }

    function _allocId(bytes32 ns) private returns (uint256 id) {
        uint256 slot = _metaSlot(ns, META_NEXT_ID);
        uint256 nid = _tload(slot);
        unchecked {
            id = nid + 1;
        }
        if (id > MASK) revert ListFull();
        _tstore(slot, id);
    }

    function _pack2(uint256 a, uint256 b) private pure returns (uint256 w) {
        w = (a & MASK) | ((b & MASK) << 31);
    }

    function _readLinks(bytes32 ns, uint256 nodeId) private view returns (uint256 prev, uint256 next_) {
        uint256 w = _tload(_nodeSlot(ns, nodeId, NODE_LINKS));
        prev = w & MASK;
        next_ = (w >> 31) & MASK;
    }

    function _writeLinks(bytes32 ns, uint256 nodeId, uint256 prev, uint256 next_) private {
        _tstore(_nodeSlot(ns, nodeId, NODE_LINKS), _pack2(prev, next_));
    }

    function _setPrev(bytes32 ns, uint256 nodeId, uint256 newPrev) private {
        uint256 slot = _nodeSlot(ns, nodeId, NODE_LINKS);
        uint256 w = _tload(slot);
        uint256 next_ = (w >> 31) & MASK;
        _tstore(slot, _pack2(newPrev, next_));
    }

    function _setNext(bytes32 ns, uint256 nodeId, uint256 newNext) private {
        uint256 slot = _nodeSlot(ns, nodeId, NODE_LINKS);
        uint256 w = _tload(slot);
        uint256 prev = w & MASK;
        _tstore(slot, _pack2(prev, newNext));
    }

    function _insertSingleton(bytes32 ns, uint256 value) private returns (uint256 newNode) {
        newNode = _allocId(ns);
        _writeLinks(ns, newNode, 0, 0);
        _tstore(_nodeSlot(ns, newNode, NODE_VALUE), value);
        _writeHeadTail(ns, newNode, newNode);
        _tstore(_metaSlot(ns, META_LENGTH), 1);
    }

    function _unlink(bytes32 ns, uint256 node, uint256 len) private {
        (uint256 pl, uint256 nr) = _readLinks(ns, node);

        if (pl == 0) {
            _writeHeadTail(ns, nr, _readTail(ns));
        } else {
            _setNext(ns, pl, nr);
        }

        if (nr == 0) {
            _writeHeadTail(ns, _readHead(ns), pl);
        } else {
            _setPrev(ns, nr, pl);
        }

        _clearNode(ns, node);
        _tstore(_metaSlot(ns, META_LENGTH), len - 1);
    }

    function _clearNode(bytes32 ns, uint256 node) private {
        _tstore(_nodeSlot(ns, node, NODE_LINKS), 0);
        _tstore(_nodeSlot(ns, node, NODE_VALUE), 0);
    }

    function _metaSlot(bytes32 ns, uint256 fieldTag) private pure returns (uint256 slot) {
        slot = uint256(keccak256(abi.encode(uint256(ns), fieldTag)));
    }

    function _nodeSlot(bytes32 ns, uint256 nodeId, uint256 fieldTag) private pure returns (uint256 slot) {
        slot = uint256(keccak256(abi.encode(uint256(ns), nodeId, fieldTag)));
    }

    function _tstore(uint256 slot, uint256 value) private {
        assembly {
            tstore(slot, value)
        }
    }

    function _tload(uint256 slot) private view returns (uint256 v) {
        assembly {
            v := tload(slot)
        }
    }
}
