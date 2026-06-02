//SPDX-License-Identifier: MIT

pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { TSwapPool } from "../../src/TSwapPool.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";

contract Handler is Test {
    TSwapPool pool;
    ERC20Mock weth;
    ERC20Mock poolToken;

    // ─────────────────────────────────────────────────────────────
    // PER-ACTION GHOST VARIABLES (your original delta-based approach)
    // These get OVERWRITTEN every call. Kept so the existing
    // statefulFuzz_ConstantProductFormulaStaysTheSame{X,Y} invariants
    // still work. Good at catching transactional logic errors.
    // ─────────────────────────────────────────────────────────────
    int256 startingY;
    int256 startingX;
    int256 public expectedDeltaY;
    int256 public expectedDeltaX;
    int256 public actualDeltaY;
    int256 public actualDeltaX;

    // ─────────────────────────────────────────────────────────────
    // CUMULATIVE GHOST VARIABLES (the new approach)
    // These only ever get ADDED to, never overwritten. They track
    // what the protocol's STATED math says should have moved in/out
    // of the pool over the entire campaign. The invariant compares
    // the pool's actual balance against initial + in - out.
    //
    // CRITICAL: we accumulate the INTENDED amounts (from the AMM math),
    // NOT the observed balance deltas. If we measured observed deltas,
    // the 1e18 bonus bug would be silently folded into the totals and
    // the invariant would never catch it.
    // ─────────────────────────────────────────────────────────────
    uint256 public totalWethDeposited;
    uint256 public totalPoolTokensDeposited;
    uint256 public totalWethWithdrawn;
    uint256 public totalPoolTokensWithdrawn;

    // K-invariant tracking: constant product should never decrease
    // (fees only ever grow k for LPs). Updated at the end of every
    // action so the standalone invariant can read the latest snapshot.
    uint256 public lastK;

    address liquidityProvider = makeAddr("lp");
    address swapper = makeAddr("swapper");

    constructor(TSwapPool _pool) {
        pool = _pool;
        weth = ERC20Mock(_pool.getWeth());
        poolToken = ERC20Mock(_pool.getPoolToken());

        // Seed lastK with the pool's state at construction time so the
        // monotonicity check has a valid baseline from call #1.
        lastK = weth.balanceOf(address(pool)) * poolToken.balanceOf(address(pool));
    }

    // ─────────────────────────────────────────────────────────────
    // SWAP: pool tokens IN, weth OUT (exact weth output)
    // ─────────────────────────────────────────────────────────────
    function swapPoolTokenForWethBasedOnOutputWeth(uint256 outputWeth) public {
        outputWeth = bound(outputWeth, pool.getMinimumWethDepositAmount(), weth.balanceOf(address(pool)));

        // Guard: can't withdraw the entire (or more than) the weth reserve.
        // Early return = this campaign slot is consumed but NO swap executes,
        // so swap_count does NOT increment and we must NOT accumulate.
        if (outputWeth >= weth.balanceOf(address(pool))) {
            return;
        }

        uint256 poolTokenAmount = pool.getInputAmountBasedOnOutput(
            outputWeth, poolToken.balanceOf(address(pool)), weth.balanceOf(address(pool))
        );

        // Guard against absurd inputs that would overflow/revert downstream.
        if (poolTokenAmount > type(uint64).max) {
            return;
        }

        // ── Per-action (delta) bookkeeping ──
        startingY = int256(weth.balanceOf(address(pool)));
        startingX = int256(poolToken.balanceOf(address(pool)));
        expectedDeltaY = int256(-1) * int256(outputWeth);
        expectedDeltaX = int256(poolTokenAmount);

        // Top up the swapper if they're short on pool tokens (test infra only).
        if (poolToken.balanceOf(swapper) < poolTokenAmount) {
            poolToken.mint(swapper, poolTokenAmount - poolToken.balanceOf(swapper) + 1);
        }

        vm.startPrank(swapper);
        poolToken.approve(address(pool), type(uint256).max);
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        vm.stopPrank();

        // ── Per-action (delta) bookkeeping: actuals ──
        uint256 endingY = weth.balanceOf(address(pool));
        uint256 endingX = poolToken.balanceOf(address(pool));
        actualDeltaY = int256(endingY) - int256(startingY);
        actualDeltaX = int256(endingX) - int256(startingX);

        // ── Cumulative bookkeeping (INTENDED amounts, not observed) ──
        // Per the protocol's stated behavior: outputWeth leaves the pool,
        // poolTokenAmount enters the pool. The bonus is NOT part of the
        // spec, so we deliberately do not record it here. That's what
        // makes the cumulative invariant able to detect it.
        totalWethWithdrawn += outputWeth;
        totalPoolTokensDeposited += poolTokenAmount;

        // ── K monotonicity snapshot ──
        // Note: after the bonus fires, k DROPS (weth reserve fell by an
        // extra 1e18 with no offsetting input), so this also catches the bug.
        _updateK();
    }

    // ─────────────────────────────────────────────────────────────
    // DEPOSIT: add liquidity (weth + pool tokens IN)
    // ─────────────────────────────────────────────────────────────
    function deposit(uint256 wethAmount) public {
        uint256 minWeth = pool.getMinimumWethDepositAmount();
        wethAmount = bound(wethAmount, minWeth, type(uint64).max);

        // ── Per-action (delta) bookkeeping ──
        startingY = int256(weth.balanceOf(address(pool)));
        startingX = int256(poolToken.balanceOf(address(pool)));
        expectedDeltaY = int256(wethAmount);
        uint256 poolTokensToDeposit = pool.getPoolTokensToDepositBasedOnWeth(wethAmount);
        expectedDeltaX = int256(poolTokensToDeposit);

        vm.startPrank(liquidityProvider);
        weth.mint(liquidityProvider, wethAmount);
        poolToken.mint(liquidityProvider, poolTokensToDeposit);
        weth.approve(address(pool), type(uint256).max);
        poolToken.approve(address(pool), type(uint256).max);
        pool.deposit(wethAmount, 0, poolTokensToDeposit, uint64(block.timestamp));
        vm.stopPrank();

        // ── Per-action (delta) bookkeeping: actuals ──
        uint256 endingY = weth.balanceOf(address(pool));
        uint256 endingX = poolToken.balanceOf(address(pool));
        actualDeltaY = int256(endingY) - int256(startingY);
        actualDeltaX = int256(endingX) - int256(startingX);

        // ── Cumulative bookkeeping (INTENDED amounts) ──
        // A deposit adds wethAmount of weth and poolTokensToDeposit of pool
        // tokens to the reserves, per the protocol's stated behavior.
        totalWethDeposited += wethAmount;
        totalPoolTokensDeposited += poolTokensToDeposit;

        // ── K monotonicity snapshot ──
        _updateK();
    }

    // ─────────────────────────────────────────────────────────────
    // INTERNAL: update the K snapshot. Reverts (and fails the campaign,
    // since fail_on_revert = true) if k ever decreases. Fees should only
    // ever push k upward, so any decrease is a leak.
    // ─────────────────────────────────────────────────────────────
    function _updateK() internal {
        uint256 currentK = weth.balanceOf(address(pool)) * poolToken.balanceOf(address(pool));
        // Allow equality (no swaps/zero-fee edge cases) but never a decrease.
        require(currentK >= lastK, "Handler: K decreased (value leaked from pool)");
        lastK = currentK;
    }
}
