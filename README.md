# Transient doubly linked list (Solidity)

A Foundry project implementing a doubly linked list of `uint256` values as a library backed entirely by [EIP-1153 transient storage](https://eips.ethereum.org/EIPS/eip-1153) (`tload` / `tstore`). It targets workflows where you want linked-list ergonomics (insert in the middle, bulk splice, walk with stable node ids) without paying persistent-storage prices for data that only needs to live for one transaction.

In traditional languages, linked lists are a natural fit for ordered collections with cheap inserts between elements. On Ethereum, a naive list in contract storage pays cold `SSTORE`/`SLOAD` and often pushes you toward different data structures. Transient storage uses the same opcode family as storage but is discarded when the transaction ends. That fits scratch buffers, per-swap routing state, multi-step settlement scratchpads, and any logic where cross-transaction persistence is unnecessary. This library exposes pointer-style control (head, tail, anchors, forward/backward deletes) on transient slots instead of permanent storage.

The layout uses 31-bit packed indices (conceptually similar to packed nodes in libraries like [Solady `RedBlackTreeLib`](https://github.com/Vectorized/solady/blob/main/src/utils/RedBlackTreeLib.sol)): `head` and `tail` share one word; each node stores `prev | next` in one word and `value` in another; `length` and `nextId` use separate words so length bumps stay cheap. At most `2^31 - 1` nodes per list per transaction (`ListFull` otherwise).

## Requirements

- **EVM**: Cancun or later (transient opcodes).
- **Solidity**: `^0.8.24` (project pins `0.8.28` in `foundry.toml`).
- **Foundry** for build and tests.

## How to use the library

Use internal library functions so code is inlined into the calling contract; transient storage is then tied to that contract’s transient context for the duration of the tx.

```solidity
import {TransientDoublyLinkedList} from "src/TransientDoublyLinkedList.sol";

contract Example {
    using TransientDoublyLinkedList for TransientDoublyLinkedList.List;

    bytes32 private constant LIST_NS = keccak256("example.list");

    function run(uint256 x) external {
        TransientDoublyLinkedList.List memory list;
        list.namespace = LIST_NS;
        list.init(); // validates non-zero namespace

        list.pushBack(x);
        list.insertAfter(0, x + 1);              // 0 => insert at head
        uint256[] memory batch = new uint256[](2);
        batch[0] = 10;
        batch[1] = 11;
        list.depositAfter(list.head(), batch);   // bulk insert after head

        uint256[] memory values = list.toArray(); // copy to memory
        list.clear();                             // zero transient slots for reuse in same tx
    }
}
```

### List handle

- `struct List { bytes32 namespace; }` — pick a distinct `bytes32` per logical list (e.g. `keccak256("myapp.phase1")`). `bytes32(0)` is invalid.

### Sentinels and anchors

- `insertAfter(list, 0, v)` — insert at the head when the list is non-empty. On an empty list, `anchorAfter` must be `0` or you get `InvalidAnchor`.
- `insertBefore(list, 0, v)` — append at the tail. Same empty-list rule for `anchorBefore`.
- `depositAfter` / `depositBefore` take a `uint256[] memory` slice of values to insert in order at the anchor (same rules as the single-value functions).

### Node ids

- `0` means null (no node). `insertAfter` / `insertBefore` return the new node id. Use `head`, `tail`, `nextNode`, `prevNode` to walk or anchor further inserts.

### Pops and directional deletes

- `popFront` / `popBack` — remove and return the value at that end; revert with `Empty` if the list is empty.
- `deleteBackward(list, ptr)` — removes the predecessor of `ptr`; reverts if there is none (`InvalidAnchor` / `Empty` as appropriate).
- `deleteForward(list, ptr)` — removes the successor of `ptr`.

### Materialize and tear down

- `toArray` — allocates a memory array and fills it head → tail (view path uses only `tload`).
- `drainToArray` — `toArray` then `clear`.
- `clear` — zeros metadata and every allocated node so the same namespace is safe to reuse in the same transaction.

### Errors

| Error            | Meaning |
|------------------|---------|
| `Empty`          | Pop or read on empty list. |
| `InvalidNamespace` | `namespace == 0`. |
| `InvalidAnchor`  | Bad anchor for empty list, or delete when no neighbor exists. |
| `ListFull`       | Would exceed **2³¹ − 1** allocated node ids. |

### External wrappers and tests

For Foundry tests, see **`test/TransientDoublyLinkedListHarness.sol`**, which exposes thin `external` methods that forward to the library.

## Gas benchmarks vs OpenZeppelin `DoubleEndedQueue`

OpenZeppelin’s [`DoubleEndedQueue`](https://github.com/OpenZeppelin/openzeppelin-contracts/blob/master/contracts/utils/structs/DoubleEndedQueue.sol) is a **storage-backed deque**: **O(1) push/pop at both ends**, no general middle insert, and data **persists** across transactions. This library is **not a drop-in replacement**; it targets **transaction-scoped** state and **middle / bulk** edits.

The closest apples-to-apples scenario in this repo is `pushPopClear`: `N` tail pushes, `N` tail pops, then clear. Rough numbers from [`benchmarks/gas_results.json`](benchmarks/gas_results.json) (measured with `gasleft()` around one external call on `GasBenchRunner`; regenerate before quoting in papers):

| N  | OZ `pushPopClear` (gas) | Transient DLL `pushPopClear` (gas) |
|----|-------------------------|-------------------------------------|
| 4  | ~102,100                | ~38,400                             |
| 16 | ~223,800                | ~152,000                            |
| 64 | ~832,900                | ~636,300                            |

Additional scenarios recorded for the transient DLL only include `depositMiddleClear` (bulk insert after middle, then clear) and `toArrayClear`. For OpenZeppelin, `scanAtClear` walks `at(i)` for all `i` then `clear`; OZ’s `clear` does not wipe the backing mapping (see their NatSpec), so that scenario is not semantically the same as fully zeroing transient node slots.

### Regenerate JSON and plots

From the repository root:

```shell
# Write benchmarks/gas_results.json (needs fs_permissions in foundry.toml)
EXPORT_GAS=1 forge test --match-path test/gas/GasBenchmark.t.sol -vv

# Python plots (optional venv)
python3 -m venv analysis/.venv
analysis/.venv/bin/pip install -r analysis/requirements.txt
analysis/.venv/bin/python analysis/plot_gas.py
```

Generated artifacts:

- [`benchmarks/gas_results.json`](benchmarks/gas_results.json) — machine-readable rows (`implementation`, `scenario`, `N`, `gas`).
- PNG charts under `benchmarks/` (e.g. `gas_push_pop_clear.png`, `gas_transient_dll_scenarios.png`).
- [`analysis/gas_comparison.ipynb`](analysis/gas_comparison.ipynb) — runs `plot_gas.py` via subprocess.

## Tests

```shell
forge test
```

Includes unit tests, fuzzing against a memory oracle, and an invariant target that runs `fuzzSequence` in a single call (Foundry’s invariant check runs in a new transaction, which would otherwise clear transient storage between calls).

## Foundry quick reference

```shell
forge build
forge test
forge fmt
```

Full Foundry documentation: [https://book.getfoundry.sh/](https://book.getfoundry.sh/)
