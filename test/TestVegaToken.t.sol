// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import "../src/VegaToken.sol";
import "../src/Voting.sol";

contract VotingProtocolTest is Test {
    VVToken token;
    VotingProtocol protocol;

    address owner = address(1);
    address user1 = address(2);
    address user2 = address(3);

    bytes32 voteId = keccak256("vote-1");

    function setUp() public {
        vm.startPrank(owner);

        token = new VVToken(owner, 100 ether);
        protocol = new VotingProtocol(address(token), owner);

        token.transfer(user1, 10 ether);
        token.transfer(user2, 10 ether);

        vm.stopPrank();
    }

    function testDeposit() public {
        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        (uint256 amount, uint256 expiry) = protocol.deposits(user1);

        assertEq(amount, 2 ether);
        assertGt(expiry, block.timestamp);

        uint256 power = protocol.getVotingPower(user1);
        assertGt(power, 0);

        vm.stopPrank();
    }

    function testVotingPowerFormula() public {
        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        uint256 power = protocol.getVotingPower(user1);

        uint256 remainingTime = 4 days;
        uint256 expectedPower = 2 ether * remainingTime * remainingTime;

        assertEq(power, expectedPower);

        vm.stopPrank();
    }

    function testCannotWithdrawBeforeExpiry() public {
        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        vm.expectRevert("still locked");
        protocol.withdraw();

        vm.stopPrank();
    }

    function testCanWithdrawAfterExpiry() public {
        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        vm.warp(block.timestamp + 5 days);

        protocol.withdraw();

        (uint256 amount, ) = protocol.deposits(user1);
        assertEq(amount, 0);

        vm.stopPrank();
    }

    function testOwnerCanCreateVoting() public {
        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 3 days,
            1,
            "Should we upgrade?"
        );

        (
            bytes32 id,
            uint256 deadline,
            uint256 threshold,
            string memory description,
            uint256 yesVotes,
            uint256 noVotes,
            bool finalized,
            bool passed
        ) = protocol.votings(voteId);

        assertEq(id, voteId);
        assertGt(deadline, block.timestamp);
        assertEq(threshold, 1);
        assertEq(description, "Should we upgrade?");
        assertEq(yesVotes, 0);
        assertEq(noVotes, 0);
        assertEq(finalized, false);
        assertEq(passed, false);
    }

    function testNonOwnerCannotCreateVoting() public {
        vm.prank(user1);
        vm.expectRevert();
        protocol.createVoting(
            voteId,
            block.timestamp + 3 days,
            1,
            "Should we upgrade?"
        );
    }

    function testUserCanVote() public {
        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 3 days,
            type(uint256).max,
            "Test vote"
        );

        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        uint256 power = protocol.getVotingPower(user1);

        protocol.castVote(voteId, true);

        (,,, , uint256 yesVotes, uint256 noVotes, , ) = protocol.votings(voteId);

        assertEq(yesVotes, power);
        assertEq(noVotes, 0);

        vm.stopPrank();
    }

    function testCannotVoteTwice() public {
        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 3 days,
            type(uint256).max,
            "Test vote"
        );

        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        protocol.castVote(voteId, true);

        vm.expectRevert("already voted");
        protocol.castVote(voteId, true);

        vm.stopPrank();
    }

    function testCannotVoteWithoutDeposit() public {
        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 3 days,
            1,
            "Test vote"
        );

        vm.prank(user1);
        vm.expectRevert("no power");
        protocol.castVote(voteId, true);
    }

    function testFinalizeAfterDeadline() public {
        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 1 days,
            type(uint256).max,
            "Test vote"
        );

        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);
        protocol.castVote(voteId, true);

        vm.stopPrank();

        vm.warp(block.timestamp + 2 days);

        protocol.finalizeVoting(voteId);

        (,,,,,, bool finalized, bool passed) = protocol.votings(voteId);

        assertEq(finalized, true);
        assertEq(passed, false);
    }

    function testEarlyFinalizeWhenThresholdReached() public {
        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        uint256 power = protocol.getVotingPower(user1);

        vm.stopPrank();

        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 10 days,
            power - 1,
            "Test vote"
        );

        vm.prank(user1);
        protocol.castVote(voteId, true);

        (,,,,,, bool finalized, bool passed) = protocol.votings(voteId);

        assertEq(finalized, true);
        assertEq(passed, true);
    }

    function testNFTMintedAfterFinalize() public {
        vm.startPrank(user1);

        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);

        uint256 power = protocol.getVotingPower(user1);

        vm.stopPrank();

        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 10 days,
            power - 1,
            "Test vote"
        );

        vm.prank(user1);
        protocol.castVote(voteId, true);

        assertEq(protocol.ownerOf(1), owner);

        (bytes32 nftVoteId, uint256 yesVotes, uint256 noVotes, bool passed) =
            protocol.nftResults(1);

        assertEq(nftVoteId, voteId);
        assertEq(yesVotes, power);
        assertEq(noVotes, 0);
        assertEq(passed, true);
    }

    function testTwoUsersVote() public {
        vm.startPrank(user1);
        token.approve(address(protocol), 2 ether);
        protocol.deposit(2 ether, 4 days);
        uint256 power1 = protocol.getVotingPower(user1);
        vm.stopPrank();

        vm.startPrank(user2);
        token.approve(address(protocol), 4 ether);
        protocol.deposit(4 ether, 4 days);
        uint256 power2 = protocol.getVotingPower(user2);
        vm.stopPrank();

        vm.prank(owner);
        protocol.createVoting(
            voteId,
            block.timestamp + 10 days,
            power1 + power2 - 1,
            "Test vote"
        );

        vm.prank(user1);
        protocol.castVote(voteId, true);

        vm.prank(user2);
        protocol.castVote(voteId, true);

        (,,, , uint256 yesVotes, uint256 noVotes, bool finalized, bool passed) =
            protocol.votings(voteId);

        assertEq(yesVotes, power1 + power2);
        assertEq(noVotes, 0);
        assertEq(finalized, true);
        assertEq(passed, true);
    }
}