// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/BaseHoney.sol";
import "../src/HoneyDEX.sol";

contract HoneyDEXTest is Test {
    BaseHoney public honey;
    HoneyDEX public dex;
    address public owner = address(1);
    address public minter = address(2);
    address public user = address(3);
    address public treasury = address(4);
    address public lp = address(5);

    function setUp() public {
        vm.prank(owner);
        honey = new BaseHoney(treasury);
        vm.prank(owner);
        honey.setMinter(minter);
        vm.prank(owner);
        dex = new HoneyDEX(address(honey), treasury);
    }

    function sqrt(uint256 x) internal pure returns (uint256) {
        if (x == 0) return 0;
        uint256 z = (x + 1) / 2;
        uint256 y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
        return y;
    }

    function testAddInitialLiquidity() public {
        uint256 honeyAmount = 1000e18;
        uint256 ethAmount = 1 ether;

        // Mint honey to lp
        uint256 fee = (honeyAmount * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        uint256 mintAmount = honeyAmount + fee;
        vm.prank(minter);
        honey.mint(lp, mintAmount);
        vm.prank(lp);
        honey.approve(address(dex), honeyAmount);

        vm.prank(lp);
        dex.addLiquidity{value: ethAmount}(honeyAmount, 0);

        assertEq(dex.reserveHoney(), honeyAmount);
        assertEq(dex.reserveEth(), ethAmount);
        assertEq(dex.balanceOf(lp), sqrt(honeyAmount) * sqrt(ethAmount));
        assertEq(dex.totalSupply(), dex.balanceOf(lp));
    }

    function testAddLiquidity() public {
        // First add initial
        testAddInitialLiquidity();

        uint256 honeyAmount = 500e18;
        uint256 requiredEth = (honeyAmount * dex.reserveEth()) / dex.reserveHoney();
        uint256 ethAmount = requiredEth + 0.1 ether; // extra

        uint256 fee = (honeyAmount * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        uint256 mintAmount = honeyAmount + fee;
        vm.prank(minter);
        honey.mint(lp, mintAmount);
        vm.prank(lp);
        honey.approve(address(dex), honeyAmount);

        uint256 lpBefore = dex.balanceOf(lp);
        uint256 totalBefore = dex.totalSupply();

        vm.prank(lp);
        dex.addLiquidity{value: ethAmount}(honeyAmount, requiredEth);

        uint256 expectedLp = (honeyAmount * totalBefore) / dex.reserveHoney();
        assertEq(dex.balanceOf(lp), lpBefore + expectedLp);
        assertEq(dex.reserveHoney(), 1500e18);
        assertEq(dex.reserveEth(), 1 ether + requiredEth);
    }

    function testSwapExactETHForHoney() public {
        testAddInitialLiquidity();

        uint256 ethIn = 0.1 ether;
        uint256 expectedHoneyOut = (dex.reserveHoney() * ethIn * 997 / 1000) / (dex.reserveEth() + (ethIn * 997 / 1000));

        vm.prank(user);
        uint256 honeyOut = dex.swapExactETHForHoney{value: ethIn}(0);

        assertEq(honeyOut, expectedHoneyOut);
        assertEq(honey.balanceOf(user), honeyOut);
        assertEq(dex.reserveEth(), 1 ether + (ethIn * 997 / 1000));
        assertEq(dex.reserveHoney(), 1000e18 - honeyOut);
    }

    function testSwapExactHoneyForETH() public {
        testAddInitialLiquidity();

        uint256 honeyIn = 100e18;
        uint256 fee = (honeyIn * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        uint256 mintAmount = honeyIn + fee;
        vm.prank(minter);
        honey.mint(user, mintAmount);
        vm.prank(user);
        honey.approve(address(dex), honeyIn);

        uint256 expectedEthOut = (dex.reserveEth() * (honeyIn * 997 / 1000)) / (dex.reserveHoney() + (honeyIn * 997 / 1000));

        vm.prank(user);
        uint256 ethOut = dex.swapExactHoneyForETH(honeyIn, 0);

        assertEq(ethOut, expectedEthOut);
        assertEq(dex.reserveHoney(), 1000e18 + (honeyIn * 997 / 1000));
        assertEq(dex.reserveEth(), 1 ether - ethOut);
    }

    function testRemoveLiquidity() public {
        testAddInitialLiquidity();

        uint256 lpAmount = dex.balanceOf(lp) / 2;
        uint256 totalLp = dex.totalSupply();
        uint256 expectedHoneyOut = (dex.reserveHoney() * lpAmount) / totalLp;
        uint256 expectedEthOut = (dex.reserveEth() * lpAmount) / totalLp;

        uint256 honeyFee = (expectedHoneyOut * dex.LP_FEE_NUMERATOR()) / dex.LP_FEE_DENOMINATOR();
        uint256 ethFee = (expectedEthOut * dex.LP_FEE_NUMERATOR()) / dex.LP_FEE_DENOMINATOR();

        expectedHoneyOut -= honeyFee;
        expectedEthOut -= ethFee;

        vm.prank(lp);
        (uint256 ethOut, uint256 honeyOut) = dex.removeLiquidity(lpAmount);

        assertEq(ethOut, expectedEthOut);
        assertEq(honeyOut, expectedHoneyOut);
        assertEq(honey.balanceOf(lp), honeyOut);
        assertEq(dex.balanceOf(lp), lpAmount); // since we removed half
        assertEq(honey.balanceOf(treasury), honeyFee);
    }

    function testGetPrice() public {
        testAddInitialLiquidity();
        uint256 price = dex.getPrice();
        assertEq(price, (1 ether * 1e18) / 1000e18);
    }
}