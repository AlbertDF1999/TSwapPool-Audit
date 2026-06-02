//SPDX-License-Identifier: MIT

pragma solidity 0.8.20;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
import { PoolFactory } from "../../src/PoolFactory.sol";
import { TSwapPool } from "../../src/TSwapPool.sol";
import { Handler } from "./HandlerC.t.sol";

contract Invariant is StdInvariant, Test {
    // These pools have 2 assets
    ERC20Mock poolToken;
    ERC20Mock weth;
    Handler handler;

    // We gonna need these contracts
    PoolFactory factory;
    TSwapPool pool; // pool token / weth

    uint256 constant STARTING_X = 100e18; // starting ERC20 / poolToken
    uint256 constant STARTING_Y = 50e18; // starting weth

    function setUp() public {
        weth = new ERC20Mock();
        poolToken = new ERC20Mock();
        factory = new PoolFactory(address(weth));
        pool = TSwapPool(factory.createPool(address(poolToken)));

        // Create those initial x & y balances to jumpstart the pool
        poolToken.mint(address(this), STARTING_X);
        weth.mint(address(this), STARTING_Y);

        poolToken.approve(address(pool), type(uint256).max);
        weth.approve(address(pool), type(uint256).max);

        // Deposit into the pool, give those x and y
        pool.deposit(uint256(STARTING_Y), uint256(STARTING_Y), uint256(STARTING_X), uint64(block.timestamp));

        handler = new Handler(pool);
        bytes4[] memory selectors = new bytes4[](2);
        selectors[0] = Handler.deposit.selector;
        selectors[1] = Handler.swapPoolTokenForWethBasedOnOutputWeth.selector;

        targetSelector(FuzzSelector({ addr: address(handler), selectors: selectors }));

        targetContract(address(handler));
    }

    /*//////////////////////////////////////////////////////////////
                    PER-ACTION (DELTA) INVARIANTS
        Check that the MOST RECENT action moved balances by the amount
        its math claimed. Good at catching transactional logic errors.
        These only see the last call's deltas (ghost vars overwrite),
        so they catch the bonus bug only when the 10th swap happens to
        be the last call before the check fires — hence they need many
        campaigns to land on the right sequence.
    //////////////////////////////////////////////////////////////*/
    function statefulFuzz_ConstantProductFormulaStaysTheSameX() public view {
        assert(handler.actualDeltaX() == handler.expectedDeltaX());
    }

    function statefulFuzz_ConstantProductFormulaStaysTheSameY() public view {
        assert(handler.actualDeltaY() == handler.expectedDeltaY());
    }

    /*//////////////////////////////////////////////////////////////
                       CUMULATIVE STATE INVARIANTS
           Check that the pool's CURRENT balances match what bookkeeping
           says they should be, given every action ever taken:

               actualBalance == initialSeed + totalDeposited - totalWithdrawn

           We accumulate INTENDED amounts (from the AMM math), so any
           token that leaves the pool outside the stated behavior — like
           the 1e18 bonus every 10th swap — creates a discrepancy that
           PERSISTS. The very next invariant check fails, so this catches
           the bug on the first campaign that reaches 10 swaps, not the
           562nd. This is the stronger property.
       //////////////////////////////////////////////////////////////*/
    function statefulFuzz_PoolWethBalanceMatchesAccounting() public view {
        uint256 expectedWeth = STARTING_Y + handler.totalWethDeposited() - handler.totalWethWithdrawn();
        assertEq(weth.balanceOf(address(pool)), expectedWeth);
    }

    function statefulFuzz_PoolTokenBalanceMatchesAccounting() public view {
        uint256 expectedPoolToken = STARTING_X + handler.totalPoolTokensDeposited() - handler.totalPoolTokensWithdrawn();
        assertEq(poolToken.balanceOf(address(pool)), expectedPoolToken);
    }

    /*//////////////////////////////////////////////////////////////
                       K-MONOTONICITY INVARIANT
           The constant product k = x * y should never decrease. Fees only
           ever grow it. The handler enforces this at the end of every
           action via _updateK() (which reverts on a decrease, failing the
           campaign under fail_on_revert = true). This standalone check is
           a belt-and-suspenders read of the latest snapshot.

           NOTE: with the bonus bug present, k DROPS when the bonus fires,
           so _updateK() will revert inside the handler before this even
           runs — which is itself a clear failure signal.
       //////////////////////////////////////////////////////////////*/
    function statefulFuzz_KNeverDecreasesBelowSnapshot() public view {
        uint256 currentK = weth.balanceOf(address(pool)) * poolToken.balanceOf(address(pool));
        assertGe(currentK, handler.lastK());
    }
}
