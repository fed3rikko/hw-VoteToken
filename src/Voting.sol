// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC721/ERC721.sol";

contract VotingProtocol is ERC721, Ownable {
    IERC20 public vvToken;
    uint256 public constant MAX_LOCK_DURATION = 4 * 365 days;
    uint256 public nextTokenId;

    constructor(address tokenAddress, address initialOwner)
        ERC721("VotingResult", "VRN")
        Ownable(initialOwner)
    {
        vvToken = IERC20(tokenAddress);
    }

    struct Deposit {
        uint256 amount;
        uint256 expiry;
    }

    struct Voting {
        bytes32 id;
        uint256 deadline;
        uint256 threshold;
        string description;
        uint256 yesVotes;
        uint256 noVotes;
        bool finalized;
        bool passed;
    }

    struct VoteReceipt {
        bool hasVoted;
        uint256 weight;
    }

    struct VoteResultNFT {
        bytes32 votingId;
        uint256 yesVotes;
        uint256 noVotes;
        bool passed;
    }

    mapping(address => Deposit) public deposits;
    mapping(bytes32 => Voting) public votings;
    mapping(bytes32 => mapping(address => VoteReceipt)) public receipts;
    mapping(uint256 => VoteResultNFT) public nftResults;

    function deposit(uint256 amount, uint256 lockDuration) external {
        require(amount > 0, "amount = 0");
        require(lockDuration > 0 && lockDuration <= MAX_LOCK_DURATION, "bad duration");
        require(
            deposits[msg.sender].amount == 0 || block.timestamp >= deposits[msg.sender].expiry,
            "active deposit"
        );

        vvToken.transferFrom(msg.sender, address(this), amount);

        deposits[msg.sender] = Deposit({
            amount: amount,
            expiry: block.timestamp + lockDuration
        });
    }

    function withdraw() external {
        Deposit memory d = deposits[msg.sender];

        require(d.amount > 0, "no deposit");
        require(block.timestamp >= d.expiry, "still locked");

        delete deposits[msg.sender];
        vvToken.transfer(msg.sender, d.amount);
    }

    function getVotingPower(address user) public view returns (uint256) {
        Deposit memory d = deposits[user];

        if (d.amount == 0 || block.timestamp >= d.expiry) {
            return 0;
        }

        uint256 remainingTime = d.expiry - block.timestamp;
        return (d.amount * remainingTime * remainingTime);
    }

    function createVoting(
        bytes32 id,
        uint256 deadline,
        uint256 threshold,
        string calldata description
    ) external onlyOwner {
        require(votings[id].deadline == 0, "id exists");
        require(deadline > block.timestamp, "bad deadline");
        require(threshold > 0, "threshold = 0");

        votings[id] = Voting({
            id: id,
            deadline: deadline,
            threshold: threshold,
            description: description,
            yesVotes: 0,
            noVotes: 0,
            finalized: false,
            passed: false
        });
    }

    function castVote(bytes32 id, bool support) external {
        Voting storage v = votings[id];

        require(v.deadline > 0, "voting not found");
        require(!v.finalized, "finalized");
        require(block.timestamp < v.deadline, "ended");
        require(!receipts[id][msg.sender].hasVoted, "already voted");

        uint256 weight = getVotingPower(msg.sender);
        require(weight > 0, "no power");

        receipts[id][msg.sender] = VoteReceipt({
            hasVoted: true,
            weight: weight
        });

        if (support) {
            v.yesVotes += weight;
        } else {
            v.noVotes += weight;
        }

        if (v.yesVotes >= v.threshold) {
            _finalize(id);
        }
    }

    function finalizeVoting(bytes32 id) external {
        Voting storage v = votings[id];

        require(v.deadline > 0, "voting not found");
        require(!v.finalized, "finalized");
        require(
            block.timestamp >= v.deadline || v.yesVotes >= v.threshold,
            "too early"
        );

        _finalize(id);
    }

    function _finalize(bytes32 id) internal {
        Voting storage v = votings[id];

        v.finalized = true;
        v.passed = v.yesVotes >= v.threshold;

        nextTokenId++;
        uint256 tokenId = nextTokenId;

        _mint(owner(), tokenId);

        nftResults[tokenId] = VoteResultNFT({
            votingId: v.id,
            yesVotes: v.yesVotes,
            noVotes: v.noVotes,
            passed: v.passed
        });
    }
}