// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.0;

// --- Forge
import {Test} from "forge-std/Test.sol";

// --- WETH
import {WETH} from "../src/WETH.sol";

contract Symbolic_WETH_Shared_Test is Test {
    WETH internal weth;

    function setUp() public virtual {
        weth = new WETH();
        vm.setArbitraryStorage(address(weth), true);
    }

    function check_deposit(uint256 amount, address account) public {
        // --- Preconditions
        vm.assume(account != address(weth)); // `deal(account, amount)` below would overwrite WETH's ETH reserve.
        uint256 balanceBefore = weth.balanceOf(account);
        uint256 supplyBefore = weth.totalSupply();
        vm.assume(balanceBefore <= supplyBefore);

        // --- Make the arbitrary state consistent: WETH holds as much ETH as the total supply.
        deal(address(weth), supplyBefore);

        // --- Action
        deal(account, amount);
        vm.prank(account);
        weth.deposit{value: amount}();

        // --- Postconditions
        // WETH Balances
        uint256 balanceAfter = weth.balanceOf(account);
        // Keep: without it, a decrease would underflow the subtraction below and revert,
        // and a reverting path ends silently instead of failing the test.
        assertGe(balanceAfter, balanceBefore);
        assertEq(balanceAfter - balanceBefore, amount);

        // ETH Balances
        uint256 ethBalanceContractAfter = address(weth).balance;
        assertGe(ethBalanceContractAfter, supplyBefore); // Same reasoning as above.
        assertEq(ethBalanceContractAfter - supplyBefore, amount);

        // Supply
        assertEq(ethBalanceContractAfter, weth.totalSupply());
    }

    function check_withdraw(uint256 amount, address account) public {
        // --- Preconditions
        vm.assume(account != address(weth)); // Withdrawing to WETH itself re-enters `receive()` and mints back.
        uint256 balanceBefore = weth.balanceOf(account);
        uint256 supplyBefore = weth.totalSupply();
        vm.assume(balanceBefore <= supplyBefore);

        // --- Make the arbitrary state consistent: WETH holds as much ETH as the total supply.
        deal(address(weth), supplyBefore);
        // Read the account's ETH balance instead of pinning it with `deal`: a call to a symbolic
        // address written by `vm.deal` reports incomplete (symbolic CALL target).
        uint256 ethBalanceAccountBefore = account.balance;
        vm.assume(amount <= type(uint256).max - ethBalanceAccountBefore); // Receiving cannot overflow.

        // --- Action
        vm.prank(account);
        weth.withdraw(amount);

        // --- Postconditions
        // WETH Balances
        uint256 balanceAfter = weth.balanceOf(account);
        assertGe(balanceBefore, amount);
        assertEq(balanceBefore - amount, balanceAfter);

        // ETH Balances: Account
        assertGe(account.balance, ethBalanceAccountBefore); // Guards the subtraction below.
        assertEq(account.balance - ethBalanceAccountBefore, amount);
        // ETH Balances: WETH
        uint256 ethBalanceContractAfter = address(weth).balance;
        assertGe(supplyBefore, amount);
        assertEq(supplyBefore - amount, ethBalanceContractAfter);

        // Supply
        assertEq(ethBalanceContractAfter, weth.totalSupply());
    }

    function check_transfer(uint256 amount, address from, address to, address other) public {
        // --- Preconditions
        vm.assume(from != to);
        vm.assume(other != from && other != to); // Any third party.
        uint256 balanceFromBefore = weth.balanceOf(from);
        uint256 balanceToBefore = weth.balanceOf(to);
        uint256 balanceOtherBefore = weth.balanceOf(other);
        uint256 supplyBefore = weth.totalSupply();
        // Sum of balances fits in the supply, written as a subtraction so the test itself cannot overflow.
        vm.assume(balanceFromBefore <= supplyBefore);
        vm.assume(balanceToBefore <= supplyBefore - balanceFromBefore);
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action
        vm.prank(from);
        bool success = weth.transfer(to, amount);
        assertTrue(success, "Transfer failed");

        // --- Postconditions
        uint256 balanceFromAfter = weth.balanceOf(from);
        uint256 balanceToAfter = weth.balanceOf(to);
        assertGe(balanceFromBefore, amount);
        assertEq(balanceFromBefore - amount, balanceFromAfter);
        assertGe(balanceToAfter, balanceToBefore); // Guards the subtraction below.
        assertEq(balanceToAfter - balanceToBefore, amount);
        assertEq(weth.balanceOf(other), balanceOtherBefore); // Third parties are untouched.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }

    function check_transferSelf(uint256 amount, address account) public {
        // --- Preconditions
        uint256 balanceBefore = weth.balanceOf(account);
        uint256 supplyBefore = weth.totalSupply();
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action
        vm.prank(account);
        bool success = weth.transfer(account, amount);
        assertTrue(success, "Transfer failed");

        // --- Postconditions
        assertGe(balanceBefore, amount); // Transferring more than owned must revert.
        assertEq(weth.balanceOf(account), balanceBefore); // Self-transfers are no-ops.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }

    function check_approve(uint256 amount, address owner, address spender, address otherOwner, address otherSpender)
        public
    {
        // --- Preconditions
        vm.assume(otherOwner != owner || otherSpender != spender); // Any other (owner, spender) pair.
        uint256 otherAllowanceBefore = weth.allowance(otherOwner, otherSpender);
        uint256 supplyBefore = weth.totalSupply();
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action
        vm.prank(owner);
        bool success = weth.approve(spender, amount);
        assertTrue(success, "Approve failed");

        // --- Postconditions
        uint256 allowanceAfter = weth.allowance(owner, spender);
        assertEq(allowanceAfter, amount); // Approving overwrites previous approvals.
        assertEq(weth.allowance(otherOwner, otherSpender), otherAllowanceBefore); // Other approvals are untouched.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }

    function check_transferFrom(uint256 amount, address from, address to, address other) public {
        // --- Preconditions
        vm.assume(from != to);
        // Any third party, also acting as the spender. A spender equal to `to` is covered by
        // check_transferFromToSpender, one equal to `from` by check_transferFromByOwner.
        vm.assume(other != from && other != to);
        uint256 balanceFromBefore = weth.balanceOf(from);
        uint256 balanceToBefore = weth.balanceOf(to);
        uint256 balanceOtherBefore = weth.balanceOf(other);
        uint256 supplyBefore = weth.totalSupply();
        // Sum of balances fits in the supply, written as a subtraction so the test itself cannot overflow.
        vm.assume(balanceFromBefore <= supplyBefore);
        vm.assume(balanceToBefore <= supplyBefore - balanceFromBefore);
        uint256 allowanceBefore = weth.allowance(from, other);
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action
        vm.prank(other);
        bool success = weth.transferFrom(from, to, amount);
        assertTrue(success, "Transfer failed");

        // --- Postconditions
        // Allowance: an infinite approval is never consumed, a finite one decreases by `amount`.
        uint256 allowanceAfter = weth.allowance(from, other);
        if (allowanceBefore == type(uint256).max) {
            assertEq(allowanceAfter, type(uint256).max);
        } else {
            assertGe(allowanceBefore, amount); // Spending more than approved must revert.
            assertEq(allowanceBefore - amount, allowanceAfter);
        }

        // Balances
        uint256 balanceFromAfter = weth.balanceOf(from);
        uint256 balanceToAfter = weth.balanceOf(to);
        assertGe(balanceFromBefore, amount);
        assertEq(balanceFromBefore - amount, balanceFromAfter);
        assertGe(balanceToAfter, balanceToBefore); // Guards the subtraction below.
        assertEq(balanceToAfter - balanceToBefore, amount);
        assertEq(weth.balanceOf(other), balanceOtherBefore); // Third parties are untouched.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }

    function check_transferFromToSpender(uint256 amount, address from, address spender, address other) public {
        // --- Preconditions
        vm.assume(from != spender); // `from == to` is covered by check_transferFromSelf.
        vm.assume(other != from && other != spender); // Any third party.
        uint256 balanceFromBefore = weth.balanceOf(from);
        uint256 balanceSpenderBefore = weth.balanceOf(spender);
        uint256 balanceOtherBefore = weth.balanceOf(other);
        uint256 supplyBefore = weth.totalSupply();
        // Sum of balances fits in the supply, written as a subtraction so the test itself cannot overflow.
        vm.assume(balanceFromBefore <= supplyBefore);
        vm.assume(balanceSpenderBefore <= supplyBefore - balanceFromBefore);
        uint256 allowanceBefore = weth.allowance(from, spender);
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action: the spender pulls the tokens to itself.
        vm.prank(spender);
        bool success = weth.transferFrom(from, spender, amount);
        assertTrue(success, "Transfer failed");

        // --- Postconditions
        // Allowance: an infinite approval is never consumed, a finite one decreases by `amount`.
        uint256 allowanceAfter = weth.allowance(from, spender);
        if (allowanceBefore == type(uint256).max) {
            assertEq(allowanceAfter, type(uint256).max);
        } else {
            assertGe(allowanceBefore, amount); // Spending more than approved must revert.
            assertEq(allowanceBefore - amount, allowanceAfter);
        }

        // Balances
        uint256 balanceFromAfter = weth.balanceOf(from);
        uint256 balanceSpenderAfter = weth.balanceOf(spender);
        assertGe(balanceFromBefore, amount);
        assertEq(balanceFromBefore - amount, balanceFromAfter);
        assertGe(balanceSpenderAfter, balanceSpenderBefore); // Guards the subtraction below.
        assertEq(balanceSpenderAfter - balanceSpenderBefore, amount);
        assertEq(weth.balanceOf(other), balanceOtherBefore); // Third parties are untouched.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }

    function check_transferFromByOwner(uint256 amount, address from, address to, address other) public {
        // --- Preconditions
        vm.assume(from != to); // `from == to` is covered by check_transferFromSelf.
        vm.assume(other != from && other != to); // Any third party.
        uint256 balanceFromBefore = weth.balanceOf(from);
        uint256 balanceToBefore = weth.balanceOf(to);
        uint256 balanceOtherBefore = weth.balanceOf(other);
        uint256 supplyBefore = weth.totalSupply();
        // Sum of balances fits in the supply, written as a subtraction so the test itself cannot overflow.
        vm.assume(balanceFromBefore <= supplyBefore);
        vm.assume(balanceToBefore <= supplyBefore - balanceFromBefore);
        uint256 allowanceBefore = weth.allowance(from, from);
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action: the owner spends its own tokens through transferFrom.
        vm.prank(from);
        bool success = weth.transferFrom(from, to, amount);
        assertTrue(success, "Transfer failed");

        // --- Postconditions
        // Allowance: the owner needs an allowance to itself; an infinite one is never consumed,
        // a finite one decreases by `amount`.
        uint256 allowanceAfter = weth.allowance(from, from);
        if (allowanceBefore == type(uint256).max) {
            assertEq(allowanceAfter, type(uint256).max);
        } else {
            assertGe(allowanceBefore, amount); // Spending more than approved must revert.
            assertEq(allowanceBefore - amount, allowanceAfter);
        }

        // Balances
        uint256 balanceFromAfter = weth.balanceOf(from);
        uint256 balanceToAfter = weth.balanceOf(to);
        assertGe(balanceFromBefore, amount);
        assertEq(balanceFromBefore - amount, balanceFromAfter);
        assertGe(balanceToAfter, balanceToBefore); // Guards the subtraction below.
        assertEq(balanceToAfter - balanceToBefore, amount);
        assertEq(weth.balanceOf(other), balanceOtherBefore); // Third parties are untouched.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }

    function check_transferFromSelf(uint256 amount, address account, address spender) public {
        // --- Preconditions
        uint256 balanceBefore = weth.balanceOf(account);
        uint256 allowanceBefore = weth.allowance(account, spender);
        uint256 supplyBefore = weth.totalSupply();
        uint256 ethBalanceContractBefore = address(weth).balance;

        // --- Action
        vm.prank(spender);
        bool success = weth.transferFrom(account, account, amount);
        assertTrue(success, "Transfer failed");

        // --- Postconditions
        // Allowance: consumed (unless infinite) even though no tokens move.
        uint256 allowanceAfter = weth.allowance(account, spender);
        if (allowanceBefore == type(uint256).max) {
            assertEq(allowanceAfter, type(uint256).max);
        } else {
            assertGe(allowanceBefore, amount); // Spending more than approved must revert.
            assertEq(allowanceBefore - amount, allowanceAfter);
        }

        // Balances
        assertGe(balanceBefore, amount); // Transferring more than owned must revert.
        assertEq(weth.balanceOf(account), balanceBefore); // Self-transfers are no-ops.
        // Global state: no mint, no burn, no ETH moves.
        assertEq(weth.totalSupply(), supplyBefore);
        assertEq(address(weth).balance, ethBalanceContractBefore);
    }
}
