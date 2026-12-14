// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarginEngine} from "../src/margin/MarginEngine.sol";

contract MarginSymbolic {
    MarginEngine private immutable engine = new MarginEngine(address(0));
    address private constant ALICE = address(0xA11CE);
    address private constant BOB = address(0xB0B);

    function check_zeroMaintenanceHasNoRisk(uint64 equity) external {
        engine.updateEquity(ALICE, equity, 0);
        assert(engine.healthFactor(ALICE) == type(uint256).max);
        assert(!engine.isAtRisk(ALICE) && !engine.isLiquidatable(ALICE));
    }

    function check_classificationAtFixedMaintenance(uint32 equity) external {
        engine.updateEquity(ALICE, equity, 1000);
        assert(engine.isLiquidatable(ALICE) == (equity < 1000));
        assert(engine.isAtRisk(ALICE) == (equity >= 1000 && equity < 1100));
    }

    function check_authorizedWritesRemainAccountScoped(uint64 alice, uint64 bob) external {
        engine.updateEquity(ALICE, alice, 1000);
        engine.updateEquity(BOB, bob, 2000);
        assert(engine.accountEquity(ALICE) == alice && engine.accountEquity(BOB) == bob);
        assert(engine.accountMaintenanceMargin(ALICE) == 1000);
        assert(engine.accountMaintenanceMargin(BOB) == 2000);
    }
}