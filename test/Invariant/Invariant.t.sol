//SPDX-License-Identifier: MIT

pragma solidity 0.8.20;

import { Test, console2 } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { ERC20Mock } from "../mocks/ERC20Mock.sol";
import { PoolFactory } from "../../src/PoolFactory.sol";
import { TSwapPool } from "../../src/TSwapPool.sol";
import { Handler } from "./Handler.t.sol";

contract Invariant is StdInvariant, Test {
    //These pools have 2 assets
    ERC20Mock poolToken;
    ERC20Mock weth;
    Handler handler;

    //We gonna need these contracts
    PoolFactory factory;
    TSwapPool pool; //pool token / weth

    uint256 constant STARTING_X = 100e18; //starting ERC20 / poolToken
    uint256 constant STARTING_Y = 50e18; //starting

    address tester = makeAddr("tester");
    address FrontRunner = makeAddr("FrontRunner");

    function setUp() public {
        weth = new ERC20Mock();
        poolToken = new ERC20Mock();
        factory = new PoolFactory(address(weth));
        pool = TSwapPool(factory.createPool(address(poolToken)));

        vm.deal(tester, 100 ether);

        //Create those initial x & y balances to jumpstart the pool
        poolToken.mint(address(this), STARTING_X);
        weth.mint(address(this), STARTING_Y);

        poolToken.approve(address(pool), type(uint256).max);
        weth.approve(address(pool), type(uint256).max);

        //Deposit into the pool, give those x and y
        pool.deposit(uint256(STARTING_Y), uint256(STARTING_Y), uint256(STARTING_X), uint64(block.timestamp));

        handler = new Handler(pool);
        bytes4[] memory selectors = new bytes4[](2);
        selectors[0] = Handler.deposit.selector;
        selectors[1] = Handler.swapPoolTokenForWethBasedOnOutputWeth.selector;

        targetSelector(FuzzSelector({ addr: address(handler), selectors: selectors }));

        targetContract(address(handler));
    }

    function statefulFuzz_ConstantProductFormulaStaysTheSameX() public {
        //assert()// ?????
        //the change in the pool size of weth should follow this function:
        //∆x = (β/(1-β)) * x
        assert(handler.actualDeltaX() == handler.expectedDeltaX());
    }

    function statefulFuzz_ConstantProductFormulaStaysTheSameY() public {
        //assert()// ?????
        //the change in the pool size of weth should follow this function:
        //∆x = (β/(1-β)) * x
        assert(handler.actualDeltaY() == handler.expectedDeltaY());
    }

    function testgetInputAmountBasedOnOutputGivesRightAmount() public {
        // POOL STARTS WITH 100e18 WETH AND 50e18 POOLTOKEN
        uint256 outputAmount = 1 ether;
        uint256 num = ((poolToken.balanceOf(address(pool)) * outputAmount) * 1000);
        uint256 den = (weth.balanceOf(address(pool)) - outputAmount) * 997;
        // Given reserves of 100e18 poolToken and 50 WETH, fetching 1 WETH out should cost:
        // (100e18 * 1e18 * 1000) / ((50e18 - 1e18) * 997) ≈ 2.0469e18 poolTokens
        uint256 expectedInput = num / den; //2046957198124987206

        console2.log(expectedInput);

        vm.startPrank(tester);
        poolToken.mint(tester, 30 ether);
        poolToken.approve(address(pool), type(uint256).max);
        weth.approve(address(pool), type(uint256).max);
        uint256 poolTokenInputValue =
            pool.swapExactOutput(poolToken, weth, outputAmount, uint64(block.timestamp) + 1 minutes);
        vm.stopPrank();

        console2.log(poolTokenInputValue);

        assertEq(expectedInput, poolTokenInputValue);
    }

    function testswapExactOutputIsVulnerableToSlippage() public {
        // POOL STARTS WITH 100e18 WETH AND 50e18 POOLTOKEN
        //Amount the user wants to pull out
        uint256 outputAmount = 5e17;
        //Amount the frontrunner wants to pullout
        uint256 outputAmountFrontRunner = 10 ether;
        //PoolToken reserve of Pool
        uint256 num = ((poolToken.balanceOf(address(pool)) * outputAmount) * 1000);
        //WETH reserve of Pool
        uint256 den = (weth.balanceOf(address(pool)) - outputAmount) * 997;
        // Given reserves of 100e18 poolToken and 50 WETH, fetching .5 WETH out should cost:
        // (100e18 * 5e17 * 1000) / ((50e18 - 5e17) * 997) = 1013140431395195688 poolTokens
        uint256 expectedInput = num / den; //1013140431395195688

        console2.log("Expected Input: ", expectedInput);

        //Frontrunner swaps first
        vm.startPrank(FrontRunner);
        poolToken.mint(FrontRunner, 100 ether);
        poolToken.approve(address(pool), type(uint256).max);
        //Frontrunner pulls 10WETH
        uint256 frontRunnerInput =
            pool.swapExactOutput(poolToken, weth, outputAmountFrontRunner, uint64(block.timestamp) + 1 minutes);
        vm.stopPrank();

        console2.log("Frontrunner input cost: ", frontRunnerInput);

        //User swaps next
        vm.startPrank(tester);
        poolToken.mint(tester, 30 ether);
        poolToken.approve(address(pool), type(uint256).max);
        //User pulls out half an ethereum token thinking he will pay 1013140431395195688 pool tokens
        uint256 realTokenInputValue =
        // User pays 57% more than expected
        pool.swapExactOutput(poolToken, weth, outputAmount, uint64(block.timestamp) + 1 minutes);
        vm.stopPrank();

        console2.log("Real token input value: ", realTokenInputValue);

        // Victim paid >50% more than quoted, with no ability to revert
        assertGt(realTokenInputValue, expectedInput * 150 / 100);
    }

    function testSellPoolTokensSellsWETHInsteadOfPoolTokens() public {
        //We mint some tokens for the poolToken seller (tester)
        uint256 inputAmount = 1e17;
        uint256 poolTokenMinted = 1e18;
        uint256 wethMinted = 5e17;
        vm.startPrank(tester);
        poolToken.mint(tester, poolTokenMinted);
        poolToken.approve(address(pool), type(uint256).max);
        weth.mint(tester, wethMinted);
        weth.approve(address(pool), type(uint256).max);
        vm.stopPrank();

        console2.log("User's poolToken balance before selling: ", poolToken.balanceOf(tester));
        console2.log("User's weth balance before selling: ", weth.balanceOf(tester));

        //The seller will exchange 1e17 poolTokens for weth
        //According to the current rates and the function getOutputAmountBasenOnInput the seller should get:
        // 49800349051995160 weth

        uint256 expectedWethToReceive = pool.getOutputAmountBasedOnInput(
            inputAmount, poolToken.balanceOf(address(pool)), weth.balanceOf(address(pool))
        );

        console2.log("Amount of WETH expected to be received by the seller: ", expectedWethToReceive);

        //User Sells tokens
        vm.startPrank(tester);
        pool.sellPoolTokens(inputAmount);
        vm.stopPrank();

        //Since the sellPoolTokens function calls swapExactOutput, the protocol takes the input amount as weth and not
        //poolToken, so instead, the seller receives weth, which is wrong.
        uint256 expectedFinalTesterPoolToken = poolTokenMinted - inputAmount;
        uint256 expectedFinalTesterWeth = wethMinted + expectedWethToReceive;
        uint256 realFinalTesterPoolToken = poolToken.balanceOf(tester);
        uint256 realFinalTesterWeth = weth.balanceOf(tester);
        console2.log("Expected tester poolToken balance: ", expectedFinalTesterPoolToken);
        console2.log("Expected tester weth balance: ", expectedFinalTesterWeth);
        console2.log("Real tester poolToken balance: ", realFinalTesterPoolToken);
        console2.log("Real tester weth balance: ", realFinalTesterWeth);

        assertLt(realFinalTesterPoolToken, expectedFinalTesterPoolToken);
        assertLt(realFinalTesterWeth, expectedFinalTesterWeth);
        // The bug's signature: the user received exactly `inputAmount` of WETH,
        // because the contract interpreted their poolToken-sell amount as a WETH-receive amount.
        assertEq(realFinalTesterWeth - wethMinted, inputAmount);

        // sellPoolTokens forwards `inputAmount` to swapExactOutput as the *output* amount,
        // so the user receives exactly `inputAmount` WETH (not the correctly-priced output)
        // and pays whatever poolToken cost the constant-product formula demands for that output.
        // Both directions of the swap diverge from user intent.
    }

    function testInvariatBreaks() public {
        uint256 poolTokenMinted = 10e18;
        uint256 outputWeth = 1e17;
        vm.startPrank(tester);
        poolToken.mint(tester, poolTokenMinted);
        poolToken.approve(address(pool), type(uint256).max);
        vm.stopPrank();

        // console2.log(weth.balanceOf(address(pool)));

        vm.startPrank(tester);
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));

        int256 startingY = int256(weth.balanceOf(address(pool)));
        int256 expectedDeltaY = int256(-1) * int256(outputWeth);

        pool.swapExactOutput(poolToken, weth, outputWeth, uint64(block.timestamp));
        vm.stopPrank();

        int256 endingY = int256(weth.balanceOf(address(pool)));
        int256 endingDeltaY = int256(endingY) - int256(startingY);
        // console2.log(weth.balanceOf(address(pool)));

        console2.log(expectedDeltaY);
        console2.log(endingDeltaY);

        assertEq(expectedDeltaY, endingDeltaY);
    }
}

