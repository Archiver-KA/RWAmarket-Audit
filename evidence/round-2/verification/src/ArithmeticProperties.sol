// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {PositionMath} from "./libraries/PositionMath.sol";
import {IVariationalPro} from "./interfaces/core/IVariationalPro.sol";

contract ArithmeticProperties {
    function checkFlatFill(uint64 price, uint64 size, bool isLong) external pure {
        require(price > 0);
        IVariationalPro.Position memory position;
        position.entryPrice = price;
        position.size = size;
        position.isLong = isLong;
        assert(PositionMath.calculatePnL(position, price) == 0);
    }

    function checkDirection(uint32 entry, uint32 exitPrice, uint32 size) external pure {
        require(entry > 0 && exitPrice >= entry);
        IVariationalPro.Position memory position;
        position.entryPrice = entry;
        position.size = size;
        position.isLong = true;
        assert(PositionMath.calculatePnL(position, exitPrice) >= 0);
    }
}