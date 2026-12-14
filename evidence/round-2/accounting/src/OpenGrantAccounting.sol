// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {VARToken} from "./token/VARToken.sol";
import {VestingVault} from "./vesting/VestingVault.sol";

contract GrantParticipant {
    address private immutable controller = msg.sender;

    function claim(VestingVault vault, uint256 id) external {
        require(msg.sender == controller, "test controller");
        vault.release(id);
    }
}

contract OpenGrantAccounting {
    uint256 public constant INITIAL_BALANCE = 100_000_000e18;
    VARToken public immutable token;
    VestingVault public immutable vault;
    GrantParticipant[3] public participants;
    uint256[3] public participantClaims;
    uint8[] private beneficiaryIndexes;
    uint256 public funded;
    uint256 public paid;
    uint256 public paidClaims;
    uint256 public expectedEmptyClaims;

    constructor() {
        token = new VARToken(address(this));
        token.addMinter(address(this));
        token.mint(address(this), INITIAL_BALANCE);
        vault = new VestingVault(address(token), address(this));
        token.approve(address(vault), type(uint256).max);
        for (uint8 i; i < 3; ++i) participants[i] = new GrantParticipant();
        _fund(0, 1e18, block.timestamp, 0, 10 days);
        _fund(1, 2e18, block.timestamp, 5 days, 10 days);
        _fund(2, 3e18, block.timestamp + 1 days, 1 days, 180 days);
    }

    function fundGrant(uint8 beneficiarySeed, uint64 amountSeed, uint32 durationSeed, uint32 cliffSeed, uint16 delay) external {
        uint8 beneficiaryIndex = beneficiarySeed % 3;
        uint256 amount = 1 + uint256(amountSeed);
        uint256 duration = 1 + uint256(durationSeed) % 365 days;
        uint256 cliff = uint256(cliffSeed) % (duration + 1);
        _fund(beneficiaryIndex, amount, block.timestamp + delay, cliff, duration);
    }

    function claimGrant(uint256 scheduleSeed) external {
        uint256 id = 1 + scheduleSeed % beneficiaryIndexes.length;
        uint8 beneficiaryIndex = beneficiaryIndexes[id - 1];
        GrantParticipant beneficiary = participants[beneficiaryIndex];
        uint256 claimable = vault.releasableAmount(id);
        uint256 beforeBalance = token.balanceOf(address(beneficiary));
        try beneficiary.claim(vault, id) {
            assert(claimable != 0);
            assert(token.balanceOf(address(beneficiary)) == beforeBalance + claimable);
            assert(vault.releasableAmount(id) == 0);
            paid += claimable;
            participantClaims[beneficiaryIndex] += claimable;
            ++paidClaims;
        } catch Error(string memory reason) {
            assert(claimable == 0);
            assert(keccak256(bytes(reason)) == keccak256("nothing to release"));
            assert(token.balanceOf(address(beneficiary)) == beforeBalance);
            ++expectedEmptyClaims;
        }
    }

    function property_escrowCoversOutstandingGrants() external view returns (bool) {
        return vault.nextScheduleId() == beneficiaryIndexes.length
            && funded >= paid && token.balanceOf(address(vault)) == funded - paid
            && token.balanceOf(address(this)) + funded == INITIAL_BALANCE;
    }

    function property_claimsReconcilePerBeneficiary() external view returns (bool) {
        uint256 previousClaims;
        for (uint256 i; i < 3; ++i) {
            if (token.balanceOf(address(participants[i])) != participantClaims[i]) return false;
            previousClaims += participantClaims[i];
        }
        return previousClaims == paid;
    }

    function _fund(uint8 index, uint256 amount, uint256 start, uint256 cliff, uint256 duration) private {
        uint256 id = vault.createSchedule(address(participants[index]), amount, start, cliff, duration, false);
        beneficiaryIndexes.push(index);
        funded += amount;
        assert(id == beneficiaryIndexes.length);
    }
}