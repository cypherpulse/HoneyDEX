// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

contract BaseHoney is ERC20, Ownable, Pausable {
    uint256 public constant HONEY_PER_TOKEN = 1e18; // 1 token = 1kg honey

    address public minter;
    address public treasury;

    uint256 public constant MINT_FEE_NUMERATOR = 0; // 0%
    uint256 public constant FEE_DENOMINATOR = 1000000000;

    event MinterSet(address indexed oldMinter, address indexed newMinter);
    event TreasurySet(address indexed oldTreasury, address indexed newTreasury);

    constructor(address _treasury) ERC20("BaseHoney", "BHNY") Ownable(msg.sender) {
        treasury = _treasury;
        emit TreasurySet(address(0), _treasury);
    }

    function setMinter(address _minter) external onlyOwner {
        address oldMinter = minter;
        minter = _minter;
        emit MinterSet(oldMinter, _minter);
    }

    function setTreasury(address _treasury) external onlyOwner {
        address oldTreasury = treasury;
        treasury = _treasury;
        emit TreasurySet(oldTreasury, _treasury);
    }

    function mint(address to, uint256 amount) external whenNotPaused {
        require(msg.sender == minter, "BaseHoney: only minter can mint");
        require(amount > 0, "BaseHoney: amount must be positive");

        uint256 fee = (amount * MINT_FEE_NUMERATOR) / FEE_DENOMINATOR;
        uint256 mintAmount = amount - fee;

        _mint(treasury, fee);
        _mint(to, mintAmount);
    }

    function burn(uint256 amount) external whenNotPaused {
        require(amount > 0, "BaseHoney: amount must be positive");
        _burn(msg.sender, amount);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }
}