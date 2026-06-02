---
title: Protocol Audit Report
author: ALBERT
date: June 1, 2026
header-includes:
  - \usepackage{titling}
  - \usepackage{graphicx}
---
 
\begin{titlepage}
    \centering
    \begin{figure}[h]
        \centering
        \includegraphics[width=0.5\textwidth]{FINISHLINENFTBANNERRESIZED.jpg} 
    \end{figure}
    \vspace*{2cm}
    {\Huge\bfseries Protocol Audit Report\par}
    \vspace{1cm}
    {\Large Version 1.0\par}
    \vspace{2cm}
    {\Large\itshape ALBERT\par}
    \vfill
    {\large \today\par}
\end{titlepage}
 
<!-- Your report starts here! -->
 
Prepared by: [ALBERT](https://profiles.cyfrin.io/u/hiromaru)
Lead security researcher: 
- ALBERT
 
# Table of Contents
- [Table of Contents](#table-of-contents)
- [Protocol Summary](#protocol-summary)
- [Disclaimer](#disclaimer)
- [Risk Classification](#risk-classification)
- [Audit Details](#audit-details)
  - [Scope](#scope)
  - [Roles](#roles)
- [Executive Summary](#executive-summary)
  - [Issues found](#issues-found)
- [Findings](#findings)
  - [LOW](#low)
    - [\[L-1\] `TSwapPool::LiquidityAdded` event has parameters out of order](#l-1-tswappoolliquidityadded-event-has-parameters-out-of-order)
    - [\[L-2\] Default value returned by `TSwapPool::swapExact Input` results in incorrect return value given](#l-2-default-value-returned-by-tswappoolswapexact-input-results-in-incorrect-return-value-given)
  - [MEDIUM](#medium)
    - [\[M-1\] `TSwapPool::deposit` is missing the deadline implementation, preventing the transaction to complete in a set amount of time](#m-1-tswappooldeposit-is-missing-the-deadline-implementation-preventing-the-transaction-to-complete-in-a-set-amount-of-time)
    - [\[M-2\] Rebase, fee-on-transfer, and ERC-777 tokens break protocol invariant](#m-2-rebase-fee-on-transfer-and-erc-777-tokens-break-protocol-invariant)
    - [\[M-3\] Fee-on-transfer tokens break the constant-product invariant on swap, causing pools to silently leak liquidity to the token's fee recipient](#m-3-fee-on-transfer-tokens-break-the-constant-product-invariant-on-swap-causing-pools-to-silently-leak-liquidity-to-the-tokens-fee-recipient)
  - [Informationals](#informationals)
    - [\[I-1\] `PoolFactory::PoolFactory__PoolDoesNotExist` is not used and should be removed](#i-1-poolfactorypoolfactory__pooldoesnotexist-is-not-used-and-should-be-removed)
    - [\[I-2\] Lacking zero address checks](#i-2-lacking-zero-address-checks)
    - [\[I-3\] `PoolFactory::createPool` should use `symbol()` instead of `name()`](#i-3-poolfactorycreatepool-should-use-symbol-instead-of-name)
    - [\[I-4\] Event is missing `indexed`](#i-4-event-is-missing-indexed)
  - [HIGH](#high)
    - [\[H-1\]Incorrect fee calculation in `TSwapPool::getInputAmountBasedOnOutup` causes protocol to take too many tokens from users, resulting in lost fees.](#h-1incorrect-fee-calculation-in-tswappoolgetinputamountbasedonoutup-causes-protocol-to-take-too-many-tokens-from-users-resulting-in-lost-fees)
    - [\[H-2\] Lack of slippage protection in `TSwapPool::swapExactOutput` causes users to potentially receive way fewer tokens](#h-2-lack-of-slippage-protection-in-tswappoolswapexactoutput-causes-users-to-potentially-receive-way-fewer-tokens)
    - [\[H-3\] `TSwapPool::sellPoolTokens` mismatches input and output tokens causing users to receive the incorrect amount of tokens](#h-3-tswappoolsellpooltokens-mismatches-input-and-output-tokens-causing-users-to-receive-the-incorrect-amount-of-tokens)
    - [\[H-5\] In `TSwapPool::_swap` the extra tokens given to users after every `swapCount` breaks the protocol invariant of x \* y = k](#h-5-in-tswappool_swap-the-extra-tokens-given-to-users-after-every-swapcount-breaks-the-protocol-invariant-of-x--y--k)
 
# Protocol Summary
 
TSwap is a two-token, constant-product automated market maker (AMM) modeled on Uniswap V2. The protocol enables permissionless token swaps and liquidity provision for arbitrary ERC-20 / WETH pairs.
 
# Disclaimer
 
Conducted a security audit of TSwap, a two-token constant-product AMM built on Solidity 0.8.20. Identified four findings: three High-severity bugs in user-facing entry points (incorrect fee math in getInputAmountBasedOnOutput, missing slippage protection in swapExactOutput, and an output-vs-input parameter mismatch in sellPoolTokens) and one Medium-severity protocol-wide issue (Weird ERC-20 token incompatibility breaking the constant-product invariant). All findings include working Foundry proof-of-concept tests and recommended mitigations.
 
# Risk Classification
 
| Likelihood / Impact | High | Medium | Low |
| ------------------- | ---- | ------ | --- |
| High                | H    | H/M    | M   |
| Medium              | H/M  | M      | M/L |
| Low                 | M    | M/L    | L   |
 
We use the [CodeHawks](https://docs.codehawks.com/hawks-auditors/how-to-evaluate-a-finding-severity) severity matrix to determine severity. See the documentation for more details.
 
# Audit Details 
 
Commit hash:
 
```
7d55682ddc4301a7b13ae9413095feffd9924566
```
 
## Scope
 
-src/TSwapPool.sol
-src/PoolFactory.sol
-Solidity 0.8.20, OpenZeppelin Contracts v5
 
## Roles
 
- Liquidity Providers -- deposit paired token reserves and earn a proportional share of swap fees.
- Swappers -- exchange tokens against pool reserves at the constant-product rate, paying a 0.3% fee.
- Pool Factory -- permissionlessly deploys new pools for any ERC-20 / WETH pair.
# Executive Summary
 
This report presents the findings of a security audit of the TSwap protocol -- a two-token, constant-product automated market maker (AMM) modeled after Uniswap V2. The audit covered the TSwapPool and PoolFactory contracts and was conducted as part of the Cyfrin Updraft smart contract security curriculum.
 
## Issues found
 
| Severity  | Number of Issues |
| --------- | ---------------- |
| High      | 4                |
| Medium    | 3                |
| Low       | 2                |
| Info      | 4                |
| **Total** | **3**            |
 
# Findings
 
 
## LOW

### [L-1] `TSwapPool::LiquidityAdded` event has parameters out of order

**Description:** When the `liquidityAdded` event is emitted in the `TSwapPool::_addLiquidityMintAndTransfer` function, it logs values in an incorrect order. The `poolTokensDeposit` value should go in the tthird parameter position, whereas the `wethToDeposit` value should go second.

**Impact:** Low. Event emission is incorrect, leading to off-chain functions potentially malfunctioning.

**Recommended Mitigation:**

```diff
-   emit LiquidityAdded(msg.sender, poolTokensToDeposit,        wethToDeposit);
+    emit LiquidityAdded(msg.sender, wethToDeposit, poolTokensToDeposit);

```

### [L-2] Default value returned by `TSwapPool::swapExact Input` results in incorrect return value given

**Description:** The `swapExactInput` funtion is expected to return the actual amount of tokens bought by the caller. However, while it declares the named return value `output` it is never assigned a value, no uses an explicit return statement.

**Impact:** The return value will always be 0, giving incorrect information to the caller

**Proof of Concept:**

**Recommended Mitigation:**

```javascript
    {
        uint256 inputReserves = inputToken.balanceOf(address(this));
        uint256 outputReserves = outputToken.balanceOf(address(this));

-        uint256 outputAmount = getOutputAmountBasedOnInput(inputAmount, inputReserves, outputReserves);
+        output = getOutputAmountBasedOnInput(inputAmount, inputReserves, outputReserves);

-        if (output < minOutputAmount) {
-            revert TSwapPool__OutputTooLow(outputAmount, minOutputAmount);
+        if (output < minOutputAmount) {
+            revert TSwapPool__OutputTooLow(outputAmount, minOutputAmount);
        }

-        _swap(inputToken, inputAmount, outputToken, outputAmount);
+        _swap(inputToken, inputAmount, outputToken, output);
    }
    }
```

**********************************************************************************************************************************************************

## MEDIUM

### [M-1] `TSwapPool::deposit` is missing the deadline implementation, preventing the transaction to complete in a set amount of time

**Description:** The `deposit` function accepts a deadline parameter, which according to the documentation is "The deadline for the transaction to be completed by", however, it is never used. As a consequence, operations that add liquidity to the pool might be executed at unexpected times, in market conditions where the deposit rate is unfavorable.

<!-- MEV -->

**Impact:** Transaction could be sent when market conditions are unfavorable to deposit, even when adding a deadline parameter.

**Proof of Concept:** the `deadline` parameter is unused

**Recommended Mitigation:** Consider making the following change to the function:

```diff
    function deposit(
        uint256 wethToDeposit,
        uint256 minimumLiquidityTokensToMint, // Lp tokens -> if empty we can pick up 100% (100% = 17 tokens)
        uint256 maximumPoolTokensToDeposit,
        uint64 deadline
    )
        external
        revertIfZero(wethToDeposit)
+       revertIfDeadlinePassed(deadline)
        returns (uint256 liquidityTokensToMint)
    
```

### [M-2] Rebase, fee-on-transfer, and ERC-777 tokens break protocol invariant

**Description:** TSwap computes reserves via balanceOf(address(this)) and enforces the constant-product invariant x * y = k based on those reserves. The protocol implicitly assumes that token transfers in and out of the pool result in exact, predictable balance changes, and that reserves cannot move except via the pool's own logic. Three classes of ERC-20-extension tokens violate these assumptions and break the invariant: rebase tokens, fee-on-transfer tokens, and ERC-777 tokens.

**Impact:**

**Proof of Concept:**

**Recommended Mitigation:**

Recommended Mitigation
Three options to present:

Strict-allowlist approach: only allow well-known standard ERC-20 tokens. Document this in the README/NatSpec. (Easiest, but limits the protocol's utility.)
Defensive transfers: measure balanceOf before and after each transfer and use the delta as the true amount received, rather than trusting the transfer argument. Standard Uniswap V2 actually does this -- it's why V2 mostly works with FoT tokens (though edge cases remain). This handles FoT and rebase but not ERC-777.
Reentrancy guard: add OpenZeppelin's ReentrancyGuard and apply nonReentrant to all state-changing entry points. This handles the ERC-777 case.

### [M-3] Fee-on-transfer tokens break the constant-product invariant on swap, causing pools to silently leak liquidity to the token's fee recipient

**Description:** TSwap's _swap function assumes that ERC-20 transfers behave predictably: when the pool calls transferFrom(user, pool, N), the pool's balance is expected to increase by exactly N, and the swap math is computed against that assumption. This assumption breaks for several widely-used classes of ERC-20-compatible tokens, collectively known as "Weird ERC-20s" (see https://github.com/d-xo/weird-erc20):

Fee-on-transfer tokens deduct a fee on each transfer; the pool receives less than the function argument indicated.
Rebase tokens algorithmically adjust holder balances outside of any transfer, causing reserves to drift without any swap.
ERC-777 tokens invoke hooks on transfer, enabling reentrancy into the pool before the K-invariant check completes (the same class of bug that allowed pool theft in Uniswap V1).

In all three cases, the constant-product invariant x * y = k is silently violated, with value leaking from LPs to attackers or to the token contract itself.
This finding demonstrates the vulnerability using a fee-on-transfer mock (YieldERC20) that takes 10% of every 10th transfer and sends it to the token's owner.

**Impact:** 

Liquidity providers experience silent value extraction on any pool deployed with a non-standard ERC-20 token. In the PoC, a single swap of 0.1 yieldToken caused:

K to decrease from ~5.00e36 to ~5.00e36 (a small visible decrease -- but importantly, K should have grown by ~0.3% from the swap fee; instead it dropped, meaning the FoT skim more than consumed the entire fee mechanism)
0.01 yieldToken (10% of the swap input) to be diverted to the token contract's owner instead of staying in the pool as LP value

Over many swaps, this constitutes a continuous drain of LP capital. Because TSwap does not enforce a token allowlist and many high-volume real tokens (USDT historically, stETH, AMPL, dozens of others) fall into one of these categories, the protocol's core invariant cannot be relied upon in the general case. For ERC-777 specifically, the same mechanism enables immediate pool drain via reentrancy.

**Proof of Concept:**

```solidity
 function testFeeOnTransferBreaksKInvariantOnSwap() public {
        // setUp() already deposited liquidity. count is at 1.
        require(yieldToken.count() == 1, "unexpected count after setUp");

        // Push count from 1 to 10 with 9 owner->non-owner transfers.
        for (uint256 i = 0; i < 9; i++) {
            yieldToken.transfer(tester, 1e17);
        }

        require(yieldToken.count() == 10, "counter setup failed");

        // Snapshot K before the swap.
        uint256 kBefore = yieldToken.balanceOf(address(pool)) * weth.balanceOf(address(pool));

        // Fund the tester with weth so they can swap something interesting if needed,
        // and ensure they have yieldToken to swap in.
        weth.mint(tester, 10e18);
        // (tester already has yieldToken from the counter-setup transfers -- total 9e17)

        // Snapshot owner balance to confirm fee siphon.
        uint256 ownerBalanceBefore = yieldToken.balanceOf(address(this));

        // Swap: tester sends yieldToken in, receives weth out.
        // The transferFrom(tester, pool, amount) will hit count == 10, so the next non-owner transfer triggers YieldERC20's fee mechanic.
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
```

Output:

```
[PASS] testFeeOnTransferBreaksKInvariantOnSwap()
Logs:
  10
  K before swap: 5000000000000000000000000000000000000000
  K after swap:  4999551548306338580443560000000000000000
  Owner yieldToken gained (siphon): 10000000000000000
```

The pool's K dropped by ~0.009% on a single swap that should have grown K by the 0.3% swap fee. 0.01 yieldToken (the 10% FoT skim on the 0.1 yieldToken input) was diverted from the pool to the token's owner address.

**Recommended Mitigation:** Combine the following:

1. Restrict supported tokens to standard ERC-20s via an allowlist enforced in `PoolFactory::createPool`, and document this restriction in the README and NatSpec.

2. Within `_swap`, measure actual balance deltas via `balanceOf(address(this))` before and after each transfer rather than relying on the function arguments. This matches the pattern used in Uniswap V2 and makes the protocol robust to fee-on-transfer behavior.

3. Apply OpenZeppelin's `nonReentrant` modifier to all state-changing entry points (`swapExactInput`, `swapExactOutput`, `deposit`, `withdraw`, `sellPoolTokens`) to defend against ERC-777-style reentrancy.

For rebase tokens specifically, no in-protocol fix is fully sufficient -- the allowlist in (1) is the only reliable protection. Document this limitation explicitly.

*******************************************************************************************************************************************************

## Informationals

### [I-1] `PoolFactory::PoolFactory__PoolDoesNotExist` is not used and should be removed

```diff
    - error PoolFactory__PoolDoesNotExist(address tokenAddress);
```

### [I-2] Lacking zero address checks

```diff
     constructor(address wethToken) {
+       if(wethToken == address(0)) {
+       revert();
+       }
        i_wethToken = wethToken;
    }
```

### [I-3] `PoolFactory::createPool` should use `symbol()` instead of `name()`

```diff
-   string memory liquidityTokenSymbol = string.concat("ts", IERC20(tokenAddress).name());
+   string memory liquidityTokenSymbol = string.concat("ts", IERC20(tokenAddress).symbol());   
      
```

### [I-4] Event is missing `indexed` 

In a Solidity event, marking a parameter indexed stores it as a topic rather than in the event's data blob. Topics are searchable/filterable -- off-chain tools (subgraphs, eth_getLogs filters, your MEV bot's log listeners) can efficiently query "give me all Swap events where swapper == 0xABC" only if swapper is indexed. Non-indexed params go into the data field, which you can read but can't filter on.
The hard rule: a maximum of 3 indexed parameters per event (for non-anonymous events -- anonymous ones get 4, but those are rare). Topic 0 is reserved for the event signature hash, leaving 3 slots.

*********************************************************************************************************************

## HIGH

### [H-1]Incorrect fee calculation in `TSwapPool::getInputAmountBasedOnOutup` causes protocol to take too many tokens from users, resulting in lost fees.

**Description:** The `getInputAmountBasedOnOutput` function is intended to calculate the amount of tokens a user should deposit given an amount of tokens of output tokens. However, the function currently miscalculates the resulting amount. When calculating the fee, it scales the amount by 10_000 instead of 1_000.

**Impact:** Protocol takes more fees than expected from users

**Proof of Concept:**

```javascript
function testgetInputAmountBasedOnOutputGivesRightAmount() public {
        uint256 outputAmount = 1 ether;
        uint256 poolTokenReservePool= ((poolToken.balanceOf(address(pool)) * outputAmount) * 1000);
        uint256 WETHReservePool = (weth.balanceOf(address(pool)) - outputAmount) * 997;
        // Given reserves of 100e18 poolToken and 50 WETH, fetching 1 WETH out should cost:
        // (100e18 * 1e18 * 1000) / ((50e18 - 1e18) * 997) ~= 2.0469e18 poolTokens
        uint256 expectedInput = poolTokenReservePool/ WETHReservePool; //2046957198124987206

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
```
Place this test in the existing test file and run with `forge test --mt testgetInputAmountBasedOnOutputGivesRightAmount -vvv`. With pool reserves of 100 poolToken and 50 WETH, a user requesting 1 WETH out should pay ~2.047 poolTokens (including the 0.3% fee). The buggy implementation charges 20.47 poolTokens -- roughly 10x overpayment -- confirming the 10_000 factor is incorrectly substituted for 1_000.

The test returns: 

```javascript
    Failing tests: Encountered 1 failing test in test/Invariant/Invariant.t.sol:Invariant
    [FAIL: assertion failed: 20469571981249872060 != 20469571981249872065] testgetInputAmountBasedOnOutputGivesRightAmount() (gas: 186781)
```


**Recommended Mitigation:**

```diff
   function getInputAmountBasedOnOutput(
        uint256 outputAmount,
        uint256 inputReserves,
        uint256 outputReserves
    )
        public
        pure
        revertIfZero(outputAmount)
        revertIfZero(outputReserves)
        returns (uint256 inputAmount)
    {
-        return ((inputReserves * outputAmount) * 10_000) / ((outputReserves - outputAmount) * 997);
+        return ((inputReserves * outputAmount) * 1_000) / ((outputReserves - outputAmount) * 997);
    }
```

### [H-2] Lack of slippage protection in `TSwapPool::swapExactOutput` causes users to potentially receive way fewer tokens

**Description:** The `swapExactOutput` function does not allow callers to specify a maximum input amount. The function `swapExactInput` already implements the analogous protection via `minOutputAmount`, which causes the swap to revert if the user would receive fewer output tokens than they're willing to accept. The absence of this protection on `swapExactOutput` means callers cannot bound their downside if pool reserves shift adversely between transaction submission and execution.

**Impact:** If market conditions change before the transaction processes, the user could get a much worse swap.

**Proof of Concept:**
1. At the time the user submits their transaction, the pool reserves imply 1 poolToken ~= 0.5 WETH (after the 0.3% fee).
2. User calls swapExactOutput requesting 0.5 WETH out, expecting to pay ~1.013 poolToken.
3. The function exposes no maxInputAmount parameter, so the user cannot bound their downside.
4. Before the user's transaction lands, a larger swap shifts the reserves -- whether organic volume, MEV frontrunning, or sandwich attack.
5. The user's transaction executes against the new reserves and pays ~1.588 poolToken -- a 57% overpayment -- with no opportunity to revert.

```solidity
     function testswapExactOutputIsVulnerableToSlippage() public {
        // POOL STARTS WITH 100e18 WETH AND 50e18 POOLTOKEN
        //Amount the user wants to pull out
        uint256 outputAmount = 5e17;
        //Amount the frontrunner wants to pullout
        uint256 outputAmountFrontRunner = 10 ether;
        //PoolToken reserve of Pool
        uint256 poolTokenReservePool= ((poolToken.balanceOf(address(pool)) * outputAmount) * 1000);
        //WETH reserve of Pool
        uint256 WETHReservePool = (weth.balanceOf(address(pool)) - outputAmount) * 997;
        // Given reserves of 100e18 poolToken and 50 WETH, fetching .5 WETH out should cost:
        // (100e18 * 5e17 * 1000) / ((50e18 - 5e17) * 997) = 1013140431395195688 poolTokens
        uint256 expectedInput = poolTokenReservePool/ WETHReservePool; //1013140431395195688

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
```


**Recommended Mitigation:** Add a `maxInputAmount` parameter to `swapExactOutput` and revert if the computed input exceeds it. This matches the existing pattern in `swapExactInput` which already enforces `minOutputAmount`.

```diff
    function swapExactOutput(
        IERC20 inputToken,
+       uint256 maxInputAmount,
        IERC20 outputToken,
        uint256 outputAmount,
        uint64 deadline
    )
        public
        revertIfZero(outputAmount)
        revertIfDeadlinePassed(deadline)
        returns (uint256 inputAmount)
    {
        uint256 inputReserves = inputToken.balanceOf(address(this));
        uint256 outputReserves = outputToken.balanceOf(address(this));

        inputAmount = getInputAmountBasedOnOutput(outputAmount, inputReserves, outputReserves);

+       if (inputAmount > maxInputAmount) {
+           revert TSwapPool__InputTooHigh(inputAmount, maxInputAmount);
+       }

        _swap(inputToken, inputAmount, outputToken, outputAmount);
    }
```
### [H-3] `TSwapPool::sellPoolTokens` mismatches input and output tokens causing users to receive the incorrect amount of tokens

**Description:** The `TSwapPool::sellPoolTokens` function is intended to allow users to easily sell pool tokens and receive WETH in exchange. Users indicate how many pool tokens they wish to sell via the `TSwapPool::poolTokenAmount` parameter. However, the implementation forwards this value to `TSwapPool::swapExactOutput` as the desired output amount, when it should be passed to `TSwapPool::swapExactInput` as the input amount. As a result, calling `sellPoolTokens` delivers exactly N WETH to the user (not the correctly-priced output) and charges whatever amount of `poolTokens` the constant-product formula demands to produce that output -- completely decoupling the user's poolToken expenditure from the value they specified.

**Impact:** Users calling `sellPoolTokens` are harmed on both sides of the trade simultaneously:

They receive exactly N WETH instead of the correctly-priced output (in the PoC: 0.1 WETH delivered vs. 0.0498 WETH expected).

They are charged whatever poolToken cost the curve demands to deliver N WETH (in the PoC: ~0.201 poolToken vs. 0.1 poolToken intended -- over 2x).

This compounds with H-2's missing slippage protection: because swapExactOutput has no maxInputAmount, the user's actual poolToken expenditure is unbounded and varies with pool state. In thin or manipulated pools, the loss can be arbitrarily large.

**Proof of Concept:**

```solidity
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

    }
```

User's poolToken balance before selling:  1000000000000000000
User's weth balance before selling:        500000000000000000
Amount of WETH expected to be received:     49800349051995160
Real tester poolToken balance:             798996186957666587
Real tester weth balance:                  600000000000000000

**Recommended Mitigation:** Consider changing the implementation to use `swapExactInput` instead of `swapExactOutput`. Note that this would also require changing `sellPoolTokens` function to accept a new parameter (ie `minWethToReceive` to be passed to `swapExactInput`)

```diff
   function sellPoolTokens(
        uint256 poolTokenAmount,
+       uint256 minWethToReceive,    
        ) external returns (uint256 wethAmount) {
-        return swapExactOutput(i_poolToken, i_wethToken, poolTokenAmount, uint64(block.timestamp));
+        return swapExactInput(i_poolToken, poolTokenAmount, i_wethToken, minWethToReceive, uint64(block.timestamp));
    }
```

Additionally, consider adding a deadline parameter to sellPoolTokens. Without one, the user's transaction can sit in the mempool and execute much later under different reserves, increasing exposure to adverse price movement and MEV.

### [H-5] In `TSwapPool::_swap` the extra tokens given to users after every `swapCount` breaks the protocol invariant of x * y = k 

**Description:** The protocol follow a trict invariant of x * y = k where:

x: the balance of the poolToken
y: the balance of WETH
k: the constant product of the two balances

This means, that whenever the balances change in the protocol, the ratio between the two amounts should remain constant, hence the k. However, this is broken due to the extra incentive in the _swap function. Meaning that over time the protocol funds will be drained.

the follow block of code is responsible for the issue.

```solidity
      swap_count++;
        if (swap_count >= SWAP_COUNT_MAX) {
            swap_count = 0;
            outputToken.safeTransfer(msg.sender, 1_000_000_000_000_000_000);
        }
```

**Impact:** A user could maliciously drain the protocol of funds by doing a lot of swaps and collecting the extra incentive given out by the protocol.

Most simply put, the protocol's core invariant is broken.

**Proof of Concept:**

1. A user swaps 10 times, and collects the extra incentive of 1e18 tokens
2. That user continues to swapuntil all the protocol funds are drained.

```solidity 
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
```

**Recommended Mitigation:** Remove the extra incentive mechanism. If you want to keep this in, we should account for the change in the x * y = k protocol invariant. Or, we should set aside tokens in the same way we do with fees.

```solidity
-        swap_count++;
-        // Fee-on-transfer
-        if (swap_count >= SWAP_COUNT_MAX) {
-            swap_count = 0;
-            outputToken.safeTransfer(msg.sender, 1_000_000_000_000_000_000);
-        }
```
