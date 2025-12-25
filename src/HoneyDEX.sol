// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "./BaseHoney.sol";

contract HoneyDEX is ERC20, ReentrancyGuard, Ownable {
    BaseHoney public immutable honey;
    uint256 public reserveHoney;
    uint256 public reserveEth;
    address public treasury;

    uint256 public constant SWAP_FEE_NUMERATOR = 3; // 0.3%
    uint256 public constant FEE_DENOMINATOR = 1000;
    uint256 public constant LP_FEE_NUMERATOR = 5; // 0.05%
    uint256 public constant LP_FEE_DENOMINATOR = 10000;

    event LiquidityAdded(address indexed provider, uint256 honeyAmount, uint256 ethAmount, uint256 lpTokens);
    event LiquidityRemoved(address indexed provider, uint256 lpAmount, uint256 ethOut, uint256 honeyOut);
    event Swap(address indexed user, uint256 ethIn, uint256 honeyIn, uint256 ethOut, uint256 honeyOut);
    event TreasurySet(address indexed oldTreasury, address indexed newTreasury);

    constructor(address _honey, address _treasury) ERC20("HoneyDEX LP", "HLP") Ownable(msg.sender) {
        honey = BaseHoney(_honey);
        treasury = _treasury;
        emit TreasurySet(address(0), _treasury);
    }

    function setTreasury(address _treasury) external onlyOwner {
        address oldTreasury = treasury;
        treasury = _treasury;
        emit TreasurySet(oldTreasury, _treasury);
    }

    function addLiquidity(uint256 honeyAmount, uint256 ethAmountMin) external payable nonReentrant {
        require(honeyAmount > 0 && msg.value > 0, "HoneyDEX: invalid amounts");

        uint256 lpTokens;
        uint256 ethUsed;

        if (totalSupply() == 0) {
            // Initial liquidity
            lpTokens = sqrt(honeyAmount) * sqrt(ethUsed);
            ethUsed = msg.value;
            reserveHoney += honeyAmount;
            reserveEth += ethUsed;
        } else {
            // Subsequent liquidity
            uint256 requiredEth = (honeyAmount * reserveEth) / reserveHoney;
            require(msg.value >= requiredEth && msg.value >= ethAmountMin, "HoneyDEX: insufficient ETH");
            lpTokens = (honeyAmount * totalSupply()) / reserveHoney;
            ethUsed = requiredEth;
            reserveHoney += honeyAmount;
            reserveEth += ethUsed;
            if (msg.value > ethUsed) {
                payable(msg.sender).transfer(msg.value - ethUsed);
            }
        }

        honey.transferFrom(msg.sender, address(this), honeyAmount);
        _mint(msg.sender, lpTokens);

        emit LiquidityAdded(msg.sender, honeyAmount, ethUsed, lpTokens);
    }

    function removeLiquidity(uint256 lpAmount) external nonReentrant returns (uint256 ethOut, uint256 honeyOut) {
        require(lpAmount > 0 && lpAmount <= balanceOf(msg.sender), "HoneyDEX: invalid LP amount");

        uint256 totalLp = totalSupply();
        honeyOut = (reserveHoney * lpAmount) / totalLp;
        ethOut = (reserveEth * lpAmount) / totalLp;

        // LP fee 0.05% to treasury
        uint256 honeyFee = (honeyOut * LP_FEE_NUMERATOR) / LP_FEE_DENOMINATOR;
        uint256 ethFee = (ethOut * LP_FEE_NUMERATOR) / LP_FEE_DENOMINATOR;

        honeyOut -= honeyFee;
        ethOut -= ethFee;

        // Update reserves
        reserveHoney -= (honeyOut + honeyFee);
        reserveEth -= (ethOut + ethFee);

        // Burn LP tokens
        _burn(msg.sender, lpAmount);

        // Transfer fees to treasury
        if (honeyFee > 0) honey.transfer(treasury, honeyFee);
        if (ethFee > 0) payable(treasury).transfer(ethFee);

        // Transfer assets to user
        if (honeyOut > 0) honey.transfer(msg.sender, honeyOut);
        if (ethOut > 0) payable(msg.sender).transfer(ethOut);

        emit LiquidityRemoved(msg.sender, lpAmount, ethOut, honeyOut);
    }

    function swapExactETHForHoney(uint256 honeyOutMin) external payable nonReentrant returns (uint256 honeyOut) {
        require(msg.value > 0, "HoneyDEX: no ETH sent");

        uint256 ethIn = msg.value;
        uint256 fee = (ethIn * SWAP_FEE_NUMERATOR) / FEE_DENOMINATOR;
        uint256 ethInAfterFee = ethIn - fee;

        honeyOut = (reserveHoney * ethInAfterFee) / (reserveEth + ethInAfterFee);
        require(honeyOut >= honeyOutMin && honeyOut <= reserveHoney, "HoneyDEX: insufficient output or liquidity");

        reserveEth += ethInAfterFee;
        reserveHoney -= honeyOut;

        honey.transfer(msg.sender, honeyOut);

        emit Swap(msg.sender, ethIn, 0, 0, honeyOut);
    }

    function swapExactHoneyForETH(uint256 honeyIn, uint256 ethOutMin) external nonReentrant returns (uint256 ethOut) {
        require(honeyIn > 0, "HoneyDEX: invalid honey amount");

        honey.transferFrom(msg.sender, address(this), honeyIn);

        uint256 fee = (honeyIn * SWAP_FEE_NUMERATOR) / FEE_DENOMINATOR;
        uint256 honeyInAfterFee = honeyIn - fee;

        ethOut = (reserveEth * honeyInAfterFee) / (reserveHoney + honeyInAfterFee);
        require(ethOut >= ethOutMin && ethOut <= reserveEth, "HoneyDEX: insufficient output or liquidity");

        reserveHoney += honeyInAfterFee;
        reserveEth -= ethOut;

        payable(msg.sender).transfer(ethOut);

        emit Swap(msg.sender, 0, honeyIn, ethOut, 0);
    }

    function getPrice() external view returns (uint256 ethPerHoney) {
        if (reserveHoney == 0) return 0;
        return (reserveEth * 1e18) / reserveHoney;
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

    receive() external payable {}
}