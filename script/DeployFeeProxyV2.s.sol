// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {IntuitionFeeProxy} from "../src/IntuitionFeeProxy.sol";
import {FeeProxyFactory} from "../src/FeeProxyFactory.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

/// @title DeployFeeProxyV2
/// @notice Deploys the V2 IntuitionFeeProxy implementation and factory
contract DeployFeeProxyV2 is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address multiVault = vm.envAddress("MULTIVAULT_ADDRESS");

        vm.startBroadcast(deployerKey);

        // 1. Deploy implementation
        IntuitionFeeProxy implementation = new IntuitionFeeProxy(multiVault);
        console.log("Implementation:", address(implementation));

        // 2. Deploy factory
        FeeProxyFactory factory = new FeeProxyFactory(address(implementation));
        console.log("Factory:", address(factory));

        // 3. Deploy an example proxy via factory (optional)
        address[] memory admins = new address[](1);
        admins[0] = vm.addr(deployerKey);

        address proxyAddr = factory.deployProxy(
            vm.addr(deployerKey), // fee recipient = deployer
            0.1 ether,            // 0.1 ETH fixed fee
            500,                  // 5% percentage fee
            admins
        );
        console.log("Example Proxy:", proxyAddr);

        vm.stopBroadcast();
    }
}
