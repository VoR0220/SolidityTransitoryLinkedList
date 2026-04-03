#!/usr/bin/env python3
"""Plot gas benchmarks from `benchmarks/gas_results.json`.

Regenerate JSON (from repo root):
  EXPORT_GAS=1 forge test --match-path test/gas/GasBenchmark.t.sol -vv
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import matplotlib.pyplot as plt
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
JSON_PATH = ROOT / "benchmarks" / "gas_results.json"
OUT_DIR = ROOT / "benchmarks"


def main() -> None:
    if not JSON_PATH.is_file():
        print(f"Missing {JSON_PATH}; run forge gas export first.", file=sys.stderr)
        sys.exit(1)

    df = pd.read_json(JSON_PATH)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    push = df[df["scenario"] == "pushPopClear"].copy()
    if not push.empty:
        fig, ax = plt.subplots(figsize=(8, 5))
        for impl, g in push.groupby("implementation"):
            ax.plot(g["N"], g["gas"], marker="o", label=impl)
        ax.set_xlabel("N (pushBack + popBack each)")
        ax.set_ylabel("Gas (approx., includes test harness overhead)")
        ax.set_title("pushPopClear: OpenZeppelin deque (storage) vs transient DLL")
        ax.legend()
        ax.grid(True, alpha=0.3)
        fig.tight_layout()
        p = OUT_DIR / "gas_push_pop_clear.png"
        fig.savefig(p, dpi=150)
        plt.close(fig)
        print(f"Wrote {p}")

    dll_only = df[df["implementation"] == "TransientDLL"].copy()
    if not dll_only.empty:
        fig, ax = plt.subplots(figsize=(8, 5))
        for scen, g in dll_only.groupby("scenario"):
            ax.plot(g["N"], g["gas"], marker="o", label=scen)
        ax.set_xlabel("N (list size parameter; see GasBenchRunner.sol)")
        ax.set_ylabel("Gas")
        ax.set_title("Transient DLL scenarios (not comparable to OZ deque)")
        ax.legend()
        ax.grid(True, alpha=0.3)
        fig.tight_layout()
        p = OUT_DIR / "gas_transient_dll_scenarios.png"
        fig.savefig(p, dpi=150)
        plt.close(fig)
        print(f"Wrote {p}")

    oz_scan = df[(df["implementation"] == "OZ") & (df["scenario"] == "scanAtClear")]
    dll_arr = df[(df["implementation"] == "TransientDLL") & (df["scenario"] == "toArrayClear")]
    if not oz_scan.empty and not dll_arr.empty:
        fig, ax = plt.subplots(figsize=(8, 5))
        ax.plot(oz_scan["N"], oz_scan["gas"], marker="s", label="OZ scanAt + clear (mapping not wiped)")
        ax.plot(dll_arr["N"], dll_arr["gas"], marker="^", label="TransientDLL toArray + clear (zeros nodes)")
        ax.set_xlabel("N")
        ax.set_ylabel("Gas")
        ax.set_title("Read-all + clear: different semantics (see OZ DoubleEndedQueue NatSpec)")
        ax.legend()
        ax.grid(True, alpha=0.3)
        fig.tight_layout()
        p = OUT_DIR / "gas_scan_vs_materialize.png"
        fig.savefig(p, dpi=150)
        plt.close(fig)
        print(f"Wrote {p}")

    # Delta bar chart at largest N for pushPopClear
    push = df[df["scenario"] == "pushPopClear"]
    if not push.empty:
        nmax = int(push["N"].max())
        sub = push[push["N"] == nmax].set_index("implementation")["gas"]
        if "OZ" in sub.index and "TransientDLL" in sub.index:
            delta = int(sub["OZ"] - sub["TransientDLL"])
            fig, ax = plt.subplots(figsize=(6, 4))
            ax.bar(["OZ", "TransientDLL"], [sub["OZ"], sub["TransientDLL"]], color=["#c44e52", "#4c72b0"])
            ax.set_ylabel("Gas")
            ax.set_title(f"pushPopClear at N={nmax} (lower is better)")
            ax.grid(True, axis="y", alpha=0.3)
            fig.tight_layout()
            p = OUT_DIR / f"gas_push_pop_N{nmax}_bars.png"
            fig.savefig(p, dpi=150)
            plt.close(fig)
            print(f"Wrote {p} (delta OZ−TransientDLL ≈ {delta})")


if __name__ == "__main__":
    main()
