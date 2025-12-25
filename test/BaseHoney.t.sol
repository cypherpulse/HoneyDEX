// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "../src/BaseHoney.sol";

contract BaseHoneyTest is Test {
    BaseHoney public honey;
    address public owner = address(1);
    address public minter = address(2);
    address public user = address(3);
    address public treasury = address(4);

    function setUp() public {
        vm.prank(owner);
        honey = new BaseHoney(treasury);
        vm.prank(owner);
        honey.setMinter(minter);
    }

    function testMint() public {
        uint256 amount = 1000e18;
        vm.prank(minter);
        honey.mint(user, amount);
        uint256 fee = (amount * honey.MINT_FEE_NUMERATOR()) / honey.FEE_DENOMINATOR();
        assertEq(honey.balanceOf(user), amount - fee);
        assertEq(honey.balanceOf(treasury), fee);
        assertEq(honey.totalSupply(), amount);
    }

    function testBurn() public {
        uint256 amount = 1000e18;
        vm.prank(minter);
        honey.mint(user, amount);
        uint256 balance = honey.balanceOf(user);
        vm.prank(user);
        honey.burn(balance);
        assertEq(honey.balanceOf(user), 0);
        assertEq(honey.totalSupply(), honey.balanceOf(treasury));
    }

    function testPause() public {
        vm.prank(owner);
        honey.pause();
        vm.prank(minter);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        honey.mint(user, 1000e18);
        vm.prank(user);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        honey.burn(1000e18);
    }

    function testUnpause() public {
        vm.prank(owner);
        honey.pause();
        vm.prank(owner);
        honey.unpause();
        vm.prank(minter);
        honey.mint(user, 1000e18);
        assertEq(honey.balanceOf(user), 1000e18);
    }

    function testSetMinter() public {
        address newMinter = address(5);
        vm.prank(owner);
        honey.setMinter(newMinter);
        assertEq(honey.minter(), newMinter);
    }

    function testSetTreasury() public {
        address newTreasury = address(6);
        vm.prank(owner);
        honey.setTreasury(newTreasury);
        assertEq(honey.treasury(), newTreasury);
    }

    function testOnlyOwnerCanSetMinter() public {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        honey.setMinter(user);
    }

    function testOnlyMinterCanMint() public {
        vm.prank(user);
        vm.expectRevert("BaseHoney: only minter can mint");
        honey.mint(user, 1000e18);
    }
}