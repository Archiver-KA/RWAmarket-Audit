// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {VARToken} from "./token/VARToken.sol";
import {VestingVault} from "./vesting/VestingVault.sol";
import {VLPVault} from "./vaults/VLPVault.sol";
import {VARStaking} from "./staking/VARStaking.sol";
import {IVARStaking} from "./interfaces/token/IVARStaking.sol";

contract VestingProperties {
    uint256 private constant INITIAL_BALANCE = 100_000_000e18;
    VARToken private immutable token;
    VestingVault private immutable vault;
    uint256 private escrow;

    constructor() {
        token = new VARToken(address(this));
        token.addMinter(address(this));
        token.mint(address(this), INITIAL_BALANCE);
        vault = new VestingVault(address(token), address(this));
        token.approve(address(vault), type(uint256).max);
        _createGrant(1e18, 1 days, 30 days);
    }

    function fundGrant(uint64 amountSeed, uint32 cliffSeed, uint32 durationSeed) external {
        uint256 amount = 1 + uint256(amountSeed);
        uint256 duration = 1 + uint256(durationSeed) % (365 days);
        uint256 cliff = uint256(cliffSeed) % (duration + 1);
        _createGrant(amount, cliff, duration);
    }

    function claimGrant(uint256 grantSeed) external {
        uint256 id = _grantId(grantSeed);
        uint256 claimable = vault.releasableAmount(id);
        if (claimable == 0) return;

        uint256 before = token.balanceOf(address(this));
        vault.release(id);
        escrow -= claimable;
        assert(token.balanceOf(address(this)) == before + claimable);
        assert(vault.releasableAmount(id) == 0);
    }

    function checkVestingCurve(uint256 grantSeed) external view {
        uint256 id = _grantId(grantSeed);
        (, uint256 amount, uint256 released, uint256 start, uint256 cliff, uint256 duration,,) = vault.schedules(id);
        uint256 elapsed = block.timestamp - start;
        uint256 expected;
        if (elapsed >= duration) {
            expected = amount;
        } else if (elapsed >= cliff) {
            expected = amount * elapsed / duration;
        }
        assert(vault.vestedAmount(id) == expected);
        assert(released <= expected);
        assert(vault.releasableAmount(id) + released == expected);
    }

    function property_grantsFullyBacked() external view returns (bool) {
        return token.balanceOf(address(vault)) == escrow;
    }

    function property_grantFundsConserved() external view returns (bool) {
        return token.balanceOf(address(this)) + token.balanceOf(address(vault)) == INITIAL_BALANCE;
    }

    function _createGrant(uint256 amount, uint256 cliff, uint256 duration) private {
        uint256 expectedId = vault.nextScheduleId() + 1;
        uint256 id = vault.createSchedule(address(this), amount, block.timestamp, cliff, duration, false);
        escrow += amount;
        assert(id == expectedId);
        assert(vault.schedulesByBeneficiary(address(this), id - 1) == id);
    }

    function _grantId(uint256 seed) private view returns (uint256) {
        return 1 + seed % vault.nextScheduleId();
    }
}

contract TestCollateral is ERC20 {
    constructor(uint256 initialBalance) ERC20("Test Collateral", "TC") {
        _mint(msg.sender, initialBalance);
    }

    function decimals() public pure override returns (uint8) {
        return 6;
    }
}

contract LiquidityProperties {
    uint256 private constant INITIAL_BALANCE = 100_000_000e6;
    TestCollateral private immutable asset;
    VLPVault private immutable vault;

    constructor() {
        asset = new TestCollateral(INITIAL_BALANCE);
        vault = new VLPVault(address(asset));
        asset.approve(address(vault), type(uint256).max);
        vault.deposit(1_000e6);
    }

    function depositCollateral(uint64 amountSeed) external {
        uint256 amount = 1 + uint256(amountSeed) % 100_000e6;
        uint256 assetsBefore = vault.totalAssets();
        uint256 sharesBefore = vault.balanceOf(address(this));
        uint256 minted = vault.deposit(amount);
        assert(vault.totalAssets() == assetsBefore + amount);
        assert(vault.balanceOf(address(this)) == sharesBefore + minted);
    }

    function accrueYield(uint64 amountSeed) external {
        if (vault.totalSupply() == 0) return;
        uint256 amount = 1 + uint256(amountSeed) % 10_000e6;
        uint256 assetsBefore = vault.totalAssets();
        uint256 sharesBefore = vault.totalSupply();
        vault.accrueYield(amount);
        assert(vault.totalAssets() == assetsBefore + amount);
        assert(vault.totalSupply() == sharesBefore);
    }

    function withdrawCollateral(uint256 shareSeed) external {
        uint256 available = vault.balanceOf(address(this));
        if (available == 0) return;
        if (block.timestamp < vault.lastDepositAt(address(this)) + vault.withdrawalCooldown()) return;

        uint256 shares = 1 + shareSeed % available;
        uint256 balanceBefore = asset.balanceOf(address(this));
        uint256 amount = vault.withdraw(shares);
        assert(asset.balanceOf(address(this)) == balanceBefore + amount);
        assert(vault.balanceOf(address(this)) == available - shares);
    }

    function property_assetsMatchTokenBalance() external view returns (bool) {
        return vault.totalAssets() == asset.balanceOf(address(vault));
    }

    function property_collateralConserved() external view returns (bool) {
        return asset.balanceOf(address(this)) + asset.balanceOf(address(vault)) == INITIAL_BALANCE;
    }
}

contract StakingProperties {
    VARToken private immutable token;
    VARStaking private immutable staking;
    uint256 private principal;
    uint256 private boosted;
    uint256 private penalties;
    uint256 private stakeCount;

    constructor() {
        token = new VARToken(address(this));
        token.addMinter(address(this));
        token.mint(address(this), 100_000_000e18);
        staking = new VARStaking(address(token), address(this));
        token.approve(address(staking), type(uint256).max);
        _stake(1e18, IVARStaking.LockTier.FLEXIBLE);
    }

    function depositStake(uint64 amountSeed, uint8 tierSeed) external {
        _stake(1 + uint256(amountSeed), IVARStaking.LockTier(tierSeed % 4));
    }

    function exitStake(uint256 stakeSeed) external {
        uint256 id = stakeSeed % stakeCount;
        IVARStaking.Stake memory position = staking.getStake(address(this), id);
        if (position.withdrawn) return;

        if (block.timestamp < position.unlockTime) {
            uint256 penaltyBefore = staking.totalPenaltiesCollected();
            staking.emergencyUnstake(id);
            uint256 penalty = staking.totalPenaltiesCollected() - penaltyBefore;
            assert(penalty <= position.amount / 5);
            penalties += penalty;
        } else {
            staking.unstake(id);
        }
        principal -= position.amount;
        boosted -= position.boostedAmount;
    }

    function property_stakeAndPenaltiesBacked() external view returns (bool) {
        return token.balanceOf(address(staking)) == principal + penalties
            && staking.totalPenaltiesCollected() == penalties;
    }

    function property_boostedStakeMatchesVotingPower() external view returns (bool) {
        return staking.totalBoostedStaked() == boosted && staking.votingPower(address(this)) == boosted;
    }

    function _stake(uint256 amount, IVARStaking.LockTier tier) private {
        uint256 id = staking.stake(amount, tier);
        assert(id == stakeCount);
        ++stakeCount;
        principal += amount;
        boosted += staking.getStake(address(this), id).boostedAmount;
    }
}

contract TokenProperties {
    address private constant RECIPIENT = address(0xBEEF);
    VARToken private immutable token;
    uint256 private trackedSupply;

    constructor() {
        token = new VARToken(address(this));
        token.addMinter(address(this));
        _mint(1_000_000e18);
    }

    function mintVar(uint64 amountSeed) external {
        _mint(1 + uint256(amountSeed));
    }

    function burnVar(uint256 amountSeed) external {
        uint256 amount = amountSeed % (token.balanceOf(address(this)) + 1);
        token.burn(amount);
        trackedSupply -= amount;
    }

    function transferVar(uint256 amountSeed) external {
        uint256 amount = amountSeed % (token.balanceOf(address(this)) + 1);
        uint256 recipientBefore = token.balanceOf(RECIPIENT);
        bool moved = token.transfer(RECIPIENT, amount);
        assert(moved && token.balanceOf(RECIPIENT) == recipientBefore + amount);
    }

    function property_tokenSupplyConserved() external view returns (bool) {
        return token.totalSupply() == trackedSupply && trackedSupply <= token.MAX_SUPPLY()
            && token.balanceOf(address(this)) + token.balanceOf(RECIPIENT) == trackedSupply;
    }

    function _mint(uint256 amount) private {
        token.mint(address(this), amount);
        trackedSupply += amount;
    }
}