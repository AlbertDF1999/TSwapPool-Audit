//SPDX-License-Identifier: MIT

pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { PoolFactory } from "../../src/PoolFactory.sol";
import { TSwapPool } from "../../src/TSwapPool.sol";
import { YieldERC20 } from "../mocks/YieldERC20.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
// import { HandlerFOT } from "./HandlerFOT.sol";

contract InvariantFOT is StdInvariant, Test {
    PoolFactory pf;
    TSwapPool pool;
    ERC20Mock weth;
    YieldERC20 yieldToken;
    // Handler handler;

    uint256 constant STARTING_X = 100e18; //pooltoken
    uint256 constant STARTING_Y = 50e18; // weth

    address tester = makeAddr("tester");
    address testerVault = makeAddr("testerVault");

    function setUp() public {
        weth = new ERC20Mock();
        yieldToken = new YieldERC20();
        pf = new PoolFactory(address(weth));
        pool = TSwapPool(pf.createPool(address(yieldToken)));

        //create the initial pools for the pair to jumpstart it
        weth.mint(address(this), STARTING_Y);

        weth.approve(address(pool), type(uint256).max);
        yieldToken.approve(address(pool), type(uint256).max);

        //deposit into the pair, yieldToken and weth
        pool.deposit(uint256(STARTING_Y), uint256(STARTING_Y), uint256(STARTING_X), uint64(block.timestamp));
    }

    function testFeeOnTransferBreaksKInvariantOnSwap() public {
        // setUp() already deposited liquidity. count is at 1.
        require(yieldToken.count() == 1, "unexpected count after setUp");

        // Push count from 1 to 10 with 9 owner→non-owner transfers.
        for (uint256 i = 0; i < 9; i++) {
            yieldToken.transfer(tester, 1e17);
        }

        console2.log(yieldToken.count());

        require(yieldToken.count() == 10, "counter setup failed");

        // Snapshot K before the swap.
        uint256 kBefore = yieldToken.balanceOf(address(pool)) * weth.balanceOf(address(pool));

        // Fund the tester with weth so they can swap something interesting if needed,
        // and ensure they have yieldToken to swap in.
        weth.mint(tester, 10e18);
        // (tester already has yieldToken from the counter-setup transfers — total 9e15)

        // Snapshot owner balance to confirm fee siphon.
        uint256 ownerBalanceBefore = yieldToken.balanceOf(address(this));

        // Swap: tester sends yieldToken in, receives weth out.
        // The transferFrom(tester, pool, amount) will hit branch 2 (count == 10).
        vm.startPrank(tester);
        yieldToken.approve(address(pool), type(uint256).max);
        pool.swapExactInput(yieldToken, 1e17, weth, 0, uint64(block.timestamp) + 1 minutes);
        vm.stopPrank();

        uint256 kAfter = yieldToken.balanceOf(address(pool)) * weth.balanceOf(address(pool));
        uint256 ownerBalanceAfter = yieldToken.balanceOf(address(this));

        console2.log("K before swap:", kBefore);
        console2.log("K after swap: ", kAfter);
        console2.log("Owner yieldToken gained (siphon):", ownerBalanceAfter - ownerBalanceBefore);

        // The constant-product invariant must hold across a swap. The FoT skim breaks it.
        assertLt(kAfter, kBefore);
        // Confirm the mechanism: the YeildERC20 contract owner gained tokens from the swap.
        assertGt(ownerBalanceAfter, ownerBalanceBefore);
    }
}

