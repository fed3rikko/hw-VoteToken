// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/VegaToken.sol";
import "../src/Voting.sol";

contract DeployVVToken is Script {
    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);

        vm.startBroadcast(privateKey);

        VVToken token = new VVToken(deployer, 1_000 ether);
        VotingProtocol protocol = new VotingProtocol(address(token), deployer);

        vm.stopBroadcast();

        console2.log("VVToken deployed at:", address(token));
        console2.log("VotingProtocol deployed at:", address(protocol));
    }
}