// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/BaseHoney.sol";
import "../src/HoneyDEX.sol";

contract IntegrationTest is Test {
    BaseHoney public honey;
    HoneyDEX public dex;
    address public owner = address(1);
    address public minter = address(2);
    address public apiary = address(3); // Honey depositor
    address public trader = address(4);
    address public treasury = address(5);
    address public lp = address(6);

    function setUp() public {
        vm.prank(owner);
        honey = new BaseHoney(treasury);
        vm.prank(owner);
        honey.setMinter(minter);
        vm.prank(owner);
        dex = new HoneyDEX(address(honey), treasury);
    }

    function testFullFlow() public {
        // 1. Apiary deposits 1000kg honey → mint BaseHoney
        uint256 honeyKg = 1000;
        uint256 tokens = honeyKg * honey.HONEY_PER_TOKEN();
        uint256 fee = (tokens * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        vm.prank(minter);
        honey.mint(apiary, tokens);
        assertEq(honey.balanceOf(apiary), tokens);
        assertEq(honey.balanceOf(treasury), fee);

        // 2. LP adds initial liquidity: 500 honey + 0.5 ETH
        uint256 lpHoney = 500e18;
        uint256 lpEth = 0.5 ether;
        uint256 lpFee = (lpHoney * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        uint256 lpMintAmount = lpHoney + lpFee;
        vm.prank(minter);
        honey.mint(lp, lpMintAmount);
        vm.prank(lp);
        honey.approve(address(dex), lpHoney);
        vm.prank(lp);
        dex.addLiquidity{value: lpEth}(lpHoney, 0);

        // 3. Trader swaps 0.1 ETH for Honey
        uint256 tradeEth = 0.1 ether;
        vm.prank(trader);
        uint256 honeyReceived = dex.swapExactETHForHoney{value: tradeEth}(0);
        assertGt(honeyReceived, 0);
        assertEq(honey.balanceOf(trader), honeyReceived);

        // 4. Trader swaps honey back to ETH
        vm.prank(trader);
        honey.approve(address(dex), honeyReceived);
        vm.prank(trader);
        uint256 ethReceived = dex.swapExactHoneyForETH(honeyReceived, 0);
        assertGt(ethReceived, 0);
        assertLt(ethReceived, tradeEth); // Slippage + fees

        // 5. LP removes liquidity
        uint256 lpBalance = dex.balanceOf(lp);
        vm.prank(lp);
        (uint256 ethOut, uint256 honeyOut) = dex.removeLiquidity(lpBalance);
        assertGt(ethOut, 0);
        assertGt(honeyOut, 0);

        // Check treasury has fees
        assertEq(honey.balanceOf(treasury), fee);
    }

    function testPriceOracle() public {
        // Add liquidity
        uint256 honeyAmount = 1000e18;
        uint256 ethAmount = 1 ether;
        uint256 fee = (honeyAmount * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        uint256 mintAmount = honeyAmount + fee;
        vm.prank(minter);
        honey.mint(lp, mintAmount);
        vm.prank(lp);
        honey.approve(address(dex), honeyAmount);
        vm.prank(lp);
        dex.addLiquidity{value: ethAmount}(honeyAmount, 0);

        uint256 initialPrice = dex.getPrice();
        assertEq(initialPrice, (ethAmount * 1e18) / honeyAmount);

        // After swap, price changes
        vm.prank(trader);
        dex.swapExactETHForHoney{value: 0.1 ether}(0);
        uint256 newPrice = dex.getPrice();
        assertGt(newPrice, initialPrice); // Price increases (honey becomes more expensive)
    }
}