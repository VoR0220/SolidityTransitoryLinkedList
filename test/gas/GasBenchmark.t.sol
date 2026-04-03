// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {GasBenchRunner} from "./GasBenchRunner.sol";

/// @dev Writes `benchmarks/gas_results.json` (requires `fs_permissions` for `./benchmarks`).
contract GasBenchmark is Test {
    GasBenchRunner internal runner;

    function setUp() public {
        runner = new GasBenchRunner();
    }

    /// @dev Set `EXPORT_GAS=1` when running `forge test --match-path test/gas/GasBenchmark.t.sol` to write JSON.
    function test_export_gas_results() public {
        if (!vm.envOr("EXPORT_GAS", false)) {
            return;
        }
        uint256[] memory sizes = new uint256[](5);
        sizes[0] = 4;
        sizes[1] = 8;
        sizes[2] = 16;
        sizes[3] = 32;
        sizes[4] = 64;

        string memory lines = "[";

        for (uint256 i = 0; i < sizes.length; i++) {
            uint256 n = sizes[i];
            lines = string.concat(lines, _row("OZ", "pushPopClear", n, _measureOzPushPop(n)), ",");
            lines = string.concat(lines, _row("TransientDLL", "pushPopClear", n, _measureDllPushPop(n)), ",");
            lines = string.concat(lines, _row("TransientDLL", "depositMiddleClear", n, _measureDllDeposit(n)), ",");
            lines = string.concat(lines, _row("TransientDLL", "toArrayClear", n, _measureDllToArray(n)), ",");
            lines = string.concat(lines, _row("OZ", "scanAtClear", n, _measureOzScan(n)));
            if (i + 1 < sizes.length) {
                lines = string.concat(lines, ",");
            }
        }

        lines = string.concat(lines, "]");
        vm.writeFile("benchmarks/gas_results.json", lines);
    }

    function _measureOzPushPop(uint256 n) internal returns (uint256) {
        uint256 g = gasleft();
        runner.ozPushPopClear(n);
        return g - gasleft();
    }

    function _measureDllPushPop(uint256 n) internal returns (uint256) {
        uint256 g = gasleft();
        runner.dllPushPopClear(n);
        return g - gasleft();
    }

    function _measureDllDeposit(uint256 n) internal returns (uint256) {
        uint256 g = gasleft();
        runner.dllDepositMiddleClear(n);
        return g - gasleft();
    }

    function _measureDllToArray(uint256 n) internal returns (uint256) {
        uint256 g = gasleft();
        runner.dllToArrayClear(n);
        return g - gasleft();
    }

    function _measureOzScan(uint256 n) internal returns (uint256) {
        uint256 g = gasleft();
        runner.ozScanAtClear(n);
        return g - gasleft();
    }

    function _row(string memory impl, string memory scenario, uint256 n, uint256 gasUsed)
        internal
        view
        returns (string memory)
    {
        return string.concat(
            '{"implementation":"',
            impl,
            '","scenario":"',
            scenario,
            '","N":',
            vm.toString(n),
            ',"gas":',
            vm.toString(gasUsed),
            "}"
        );
    }
}
