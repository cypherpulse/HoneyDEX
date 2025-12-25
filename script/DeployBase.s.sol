// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/BaseHoney.sol";
import "../src/HoneyDEX.sol";

contract DeployBase is Script {
    function run() external {
        vm.startBroadcast();

        // Deploy BaseHoney with treasury = deployer
        BaseHoney honey = new BaseHoney(msg.sender);

        // Set minter = deployer
        honey.setMinter(msg.sender);

        // Deploy HoneyDEX
        HoneyDEX dex = new HoneyDEX(address(honey), msg.sender);

        // Add initial liquidity: 1000 BaseHoney + 1 ETH
        uint256 initialHoney = 1000e18;
        honey.mint(msg.sender, initialHoney);
        honey.approve(address(dex), initialHoney);
        dex.addLiquidity{value: 1 ether}(initialHoney, 1 ether);

        vm.stopBroadcast();

        console.log("BaseHoney deployed at:", address(honey));
        console.log("HoneyDEX deployed at:", address(dex));
        console.log("Initial liquidity added");
    }
}