// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {VariationalPro} from "./core/VariationalPro.sol";
import {IVariationalPro} from "./interfaces/core/IVariationalPro.sol";
import {MarginEngine} from "./margin/MarginEngine.sol";
import {LimitOrderBook} from "./orders/LimitOrderBook.sol";
import {ILimitOrderBook} from "./interfaces/orders/ILimitOrderBook.sol";
import {PointsDistributor} from "./rewards/PointsDistributor.sol";
import {VARToken} from "./token/VARToken.sol";

contract FixedQuote {
    uint256 private constant PRICE = 2_000e6;

    function getBestPrice(bytes32, bool, uint256) external pure returns (uint256) {
        return PRICE;
    }

    function getMarkPrice(bytes32) external pure returns (uint256) {
        return PRICE;
    }
}

contract TradingCollateral is ERC20 {
    constructor() ERC20("Test Collateral", "TC") {
        _mint(msg.sender, 100_000_000e6);
    }

    function decimals() public pure override returns (uint8) {
        return 6;
    }
}

contract TradingProperties {
    bytes32 private constant MARKET = keccak256("TEST-PERP");
    uint256 private constant PRICE = 2_000e6;
    TradingCollateral private immutable asset;
    VariationalPro private immutable engine;

    constructor() {
        asset = new TradingCollateral();
        engine = new VariationalPro(address(asset), address(new FixedQuote()), address(this));
        engine.addMarket(MARKET, "TEST-PERP", 50, 0);
        asset.approve(address(engine), type(uint256).max);
        engine.depositCollateral(1_000_000e6);
        engine.openPosition(MARKET, true, 10e6, 1, PRICE);
    }

    function depositCollateral(uint64 seed) external {
        uint256 amount = 1 + uint256(seed) % 100_000e6;
        uint256 before = engine.availableCollateral(address(this));
        engine.depositCollateral(amount);
        assert(engine.availableCollateral(address(this)) == before + amount);
    }

    function withdrawCollateral(uint64 seed) external {
        uint256 available = engine.availableCollateral(address(this));
        if (available == 0) return;
        uint256 amount = 1 + uint256(seed) % available;
        uint256 balanceBefore = asset.balanceOf(address(this));
        engine.withdrawCollateral(amount);
        assert(asset.balanceOf(address(this)) == balanceBefore + amount);
    }

    function openPosition(uint64 seed, uint8 leverageSeed, bool isLong) external {
        uint256 leverage = 1 + uint256(leverageSeed) % 50;
        uint256 margin = 10e6 + uint256(seed) % 10_000e6;
        uint256 available = engine.availableCollateral(address(this));
        if (margin > available) return;
        uint256 id = engine.openPosition(MARKET, isLong, margin * leverage, leverage, PRICE);
        assert(engine.escrow(id) == margin);
        assert(engine.availableCollateral(address(this)) == available - margin);
    }

    function addMargin(uint256 idSeed, uint64 amountSeed) external {
        uint256 id = _positionId(idSeed);
        if (!engine.getPosition(id).isOpen) return;
        uint256 available = engine.availableCollateral(address(this));
        if (available == 0) return;
        uint256 amount = 1 + uint256(amountSeed) % available;
        uint256 escrowBefore = engine.escrow(id);
        engine.addMargin(id, amount);
        assert(engine.escrow(id) == escrowBefore + amount);
    }

    function closePosition(uint256 idSeed) external {
        uint256 id = _positionId(idSeed);
        if (!engine.getPosition(id).isOpen) return;
        uint256 expectedCollateral = engine.availableCollateral(address(this)) + engine.escrow(id);
        int256 pnl = engine.closePosition(id, PRICE);
        assert(pnl == 0);
        assert(engine.availableCollateral(address(this)) == expectedCollateral);
        assert(engine.escrow(id) == 0 && !engine.getPosition(id).isOpen);
    }

    function property_collateralMatchesOpenEscrow() external view returns (bool) {
        uint256 accounted = engine.availableCollateral(address(this));
        uint256 count = engine.nextPositionId();
        for (uint256 id = 1; id <= count; ++id) {
            accounted += engine.escrow(id);
        }
        return asset.balanceOf(address(engine)) == accounted;
    }

    function property_openInterestMatchesActivePositions() external view returns (bool) {
        uint256 interest;
        uint256 count = engine.nextPositionId();
        for (uint256 id = 1; id <= count; ++id) {
            IVariationalPro.Position memory position = engine.getPosition(id);
            if (position.isOpen) interest += position.size;
        }
        return engine.totalOpenInterest() == interest;
    }

    function _positionId(uint256 seed) private view returns (uint256) {
        return 1 + seed % engine.nextPositionId();
    }
}

contract MarginProperties {
    MarginEngine private immutable engine = new MarginEngine(address(0));

    function checkHealthClassification(uint112 equity, uint112 maintenance) external {
        engine.updateEquity(address(this), equity, maintenance);
        uint256 health = engine.healthFactor(address(this));
        if (maintenance == 0) {
            assert(health == type(uint256).max);
            assert(!engine.isLiquidatable(address(this)) && !engine.isAtRisk(address(this)));
            return;
        }

        bool liquidatable = equity < maintenance;
        bool atRisk = !liquidatable && uint256(equity) * 10 < uint256(maintenance) * 11;
        assert(engine.isLiquidatable(address(this)) == liquidatable);
        assert(engine.isAtRisk(address(this)) == atRisk);
    }
}

contract OrderProperties {
    LimitOrderBook private immutable orderBook = new LimitOrderBook();
    uint256 private orderCount;

    constructor() {
        _place(0, false, 1, 1, 0);
    }

    function placeOrder(uint8 orderType, bool isLong, uint64 size, uint64 price, uint32 lifetime) external {
        _place(orderType % 3, isLong, 1 + uint256(size), 1 + uint256(price), uint256(lifetime) % 7 days);
    }

    function settleOrder(uint256 idSeed, bool cancel) external {
        uint256 id = 1 + idSeed % orderCount;
        ILimitOrderBook.Order memory order = orderBook.getOrder(id);
        if (order.status != ILimitOrderBook.OrderStatus.OPEN) return;

        ILimitOrderBook.OrderStatus expected;
        if (cancel) {
            orderBook.cancelOrder(id);
            expected = ILimitOrderBook.OrderStatus.CANCELLED;
        } else {
            orderBook.fillOrder(id, order.triggerPrice);
            expected = order.expiresAt != 0 && block.timestamp > order.expiresAt
                ? ILimitOrderBook.OrderStatus.EXPIRED
                : ILimitOrderBook.OrderStatus.FILLED;
        }
        assert(orderBook.getOrder(id).status == expected);
    }

    function property_traderIndexMatchesPlacedOrders() external view returns (bool) {
        return orderBook.getOrdersByTrader(address(this)).length == orderCount;
    }

    function _place(uint8 orderType, bool isLong, uint256 size, uint256 price, uint256 lifetime) private {
        uint256 expiry = lifetime == 0 ? 0 : block.timestamp + lifetime;
        uint256 id = orderBook.placeOrder(bytes32("TEST-PERP"), ILimitOrderBook.OrderType(orderType), isLong, size, price, 1, expiry);
        ++orderCount;
        assert(id == orderCount);
        assert(orderBook.getOrder(id).trader == address(this));
    }
}

contract PointsProperties {
    uint256 private constant INITIAL_BALANCE = 1_000_000e18;
    VARToken private immutable token;
    PointsDistributor private immutable distributor;

    constructor() {
        token = new VARToken(address(this));
        token.addMinter(address(this));
        token.mint(address(this), INITIAL_BALANCE);
        distributor = new PointsDistributor(address(this), address(token));
        token.approve(address(distributor), type(uint256).max);
        distributor.fundPool(100_000e18);
        distributor.creditPoints(address(this), 1_000, bytes32("initial"));
    }

    function creditPoints(uint16 seed) external {
        distributor.creditPoints(address(this), 1 + uint256(seed) % 1000, bytes32("activity"));
    }

    function setRate(uint16 seed) external {
        distributor.setRedemptionRate(1 + uint256(seed) % 10_000);
    }

    function redeemPoints(uint256 seed) external {
        uint256 available = distributor.pointsOf(address(this));
        if (available == 0) return;
        uint256 amount = 1 + seed % available;
        uint256 expected = amount * distributor.redemptionRateBps() * 1e14;
        if (expected > token.balanceOf(address(distributor))) return;

        uint256 before = token.balanceOf(address(this));
        uint256 paid = distributor.redeem(amount);
        assert(paid == expected);
        assert(token.balanceOf(address(this)) == before + paid);
        assert(distributor.pointsOf(address(this)) == available - amount);
    }

    function property_pointsConserved() external view returns (bool) {
        return distributor.pointsOf(address(this)) + distributor.pointsRedeemed(address(this))
            == distributor.totalPointsIssued();
    }

    function property_rewardTokensConserved() external view returns (bool) {
        return token.balanceOf(address(this)) + token.balanceOf(address(distributor)) == INITIAL_BALANCE;
    }
}