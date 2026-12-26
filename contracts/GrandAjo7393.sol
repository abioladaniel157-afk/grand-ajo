// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {GoodSavings} from "./goodbuild/GoodSavings.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract CampusPot is GoodSavings {
    constructor(IERC20 gd_) GoodSavings(gd_) {}
}

error InvalidContribution();
error InvalidPublisher();

abstract contract PooledCampusApp is ReentrancyGuard {
    using SafeERC20 for IERC20;
    IERC20 public immutable gd;
    CampusPot public immutable pot;
    address public immutable publisher;
    // The person's own wallet, passed in: the app is deployed by GoodBuild's daily contract (CREATE2), so
    // msg.sender here would be that contract, and nobody could ever use the publisher's functions.
    constructor(IERC20 gd_, string memory goal, address publisher_) {
        if (publisher_ == address(0)) revert InvalidPublisher();
        gd = gd_;
        publisher = publisher_;
        pot = new CampusPot(gd_);
        pot.createGoal(goal, 0, 0);
    }

    function _collect(address from, uint256 amount) internal {
        if (amount == 0) revert InvalidContribution();
        gd.safeTransferFrom(from, address(this), amount);
        gd.forceApprove(address(pot), amount);
        pot.deposit(1, amount);
    }

    function _pay(address recipient, uint256 amount) internal {
        pot.withdraw(1, amount);
        gd.safeTransfer(recipient, amount);
    }
}

error SeatUnavailable();
error DepositWindowClosed();
error ShareUnavailable();
error NoActiveWeek();
error WeekStillOpen();
error NoShareToReclaim();

contract GrandAjo7393 is PooledCampusApp {
    struct Entry {
        uint256 id;
        string title;
        address person;
        uint256 amount;
        uint8 state;
    }

    uint256 public constant SHARE = 200 ether;
    address[] public seats;
    mapping(address => uint256) public seatOf;
    mapping(uint256 => mapping(address => bool)) public paid;
    uint256 public week = 1;
    uint256 public closes;
    uint256 public potAmount;
    bool public cancelled;

    constructor(IERC20 gd_, address publisher_) PooledCampusApp(gd_, "Three-seat hostel ajo", publisher_) {}

    function join() external {
        if (!(seats.length < 3 && seatOf[msg.sender] == 0)) revert SeatUnavailable();
        seats.push(msg.sender);
        seatOf[msg.sender] = seats.length;
        if (seats.length == 3) closes = block.timestamp + 7 days;
    }

    function putIn() external nonReentrant {
        if (!(closes != 0 && block.timestamp >= closes - 7 days && block.timestamp < closes)) revert DepositWindowClosed();
        if (!(!cancelled && week <= 3 && seatOf[msg.sender] != 0 && !paid[week][msg.sender])) revert ShareUnavailable();
        paid[week][msg.sender] = true;
        potAmount += SHARE;
        _collect(msg.sender, SHARE);
    }

    function settle() external nonReentrant {
        if (!(closes != 0 && week <= 3 && !cancelled)) revert NoActiveWeek();
        if (potAmount == 3 * SHARE) {
            address recipient = seats[week - 1];
            potAmount = 0;
            ++week;
            closes = week <= 3 ? block.timestamp + 7 days : 0;
            _pay(recipient, 3 * SHARE);
        } else {
            if (block.timestamp < closes) revert WeekStillOpen();
            cancelled = true;
        }
    }

    function reclaim() external nonReentrant {
        if (!(cancelled && paid[week][msg.sender])) revert NoShareToReclaim();
        paid[week][msg.sender] = false;
        potAmount -= SHARE;
        _pay(msg.sender, SHARE);
    }

    function dashboard(address user) external view returns (uint256[4] memory m, Entry[] memory rows) {
        uint256 flags;
        if (seats.length < 3 && seatOf[user] == 0) flags |= 1;
        if (!cancelled && week <= 3 && closes != 0) {
            if (block.timestamp < closes && seatOf[user] != 0 && !paid[week][user]) flags |= 2;
            if (potAmount == 3 * SHARE || block.timestamp >= closes) flags |= 4;
        }
        if (cancelled && paid[week][user]) flags |= 8;
        m = [seats.length, potAmount, closes, flags];
        rows = new Entry[](seats.length);
        for (uint256 i; i < seats.length; ++i) {
            bool deposited = paid[week][seats[i]];
            rows[i] = Entry(i + 1, i + 1 == week ? "Next to collect" : "Ajo member", seats[i], deposited ? SHARE : 0, deposited ? 1 : 0);
        }
    }
}
