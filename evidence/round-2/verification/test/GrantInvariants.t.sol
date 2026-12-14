// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {OpenGrantAccounting} from "../src/OpenGrantAccounting.sol";

contract GrantTimeDriver is Test {
    function advanceTime(uint32 elapsed) external {
        vm.warp(block.timestamp + uint256(elapsed) % 30 days);
    }
}

contract GrantInvariants is Test {
    OpenGrantAccounting private accounting;
    GrantTimeDriver private clock;

    function setUp() public {
        accounting = new OpenGrantAccounting();
        clock = new GrantTimeDriver();
        bytes4[] memory operations = new bytes4[](2);
        operations[0] = accounting.fundGrant.selector;
        operations[1] = accounting.claimGrant.selector;
        targetSelector(FuzzSelector(address(accounting), operations));
        targetContract(address(accounting));

        bytes4[] memory clockOperations = new bytes4[](1);
        clockOperations[0] = clock.advanceTime.selector;
        targetSelector(FuzzSelector(address(clock), clockOperations));
        targetContract(address(clock));
    }

    function invariant_activeEscrowMatchesUnpaidAllocation() public view {
        assertTrue(accounting.property_escrowCoversOutstandingGrants());
    }

    function invariant_activeReleasesReconcileForEachBeneficiary() public view {
        assertTrue(accounting.property_claimsReconcilePerBeneficiary());
    }

    function testFixtureReachesPaidAndEmptyClaimsAcrossBeneficiaries() public {
        accounting.claimGrant(1);
        assertEq(accounting.expectedEmptyClaims(), 1);
        clock.advanceTime(6 days);
        accounting.claimGrant(0);
        accounting.claimGrant(1);
        assertEq(accounting.paidClaims(), 2);
        assertGt(accounting.participantClaims(0), 0);
        assertGt(accounting.participantClaims(1), 0);
        assertTrue(accounting.property_escrowCoversOutstandingGrants());
        assertTrue(accounting.property_claimsReconcilePerBeneficiary());
    }
}