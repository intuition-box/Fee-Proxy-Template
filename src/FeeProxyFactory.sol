// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IntuitionFeeProxy} from "./IntuitionFeeProxy.sol";
import {Errors} from "./libraries/Errors.sol";

/// @title FeeProxyFactory
/// @notice Deployer for IntuitionFeeProxy UUPS clones
contract FeeProxyFactory {
    /// @notice The absolute implementation address used for all clones
    address public immutable proxyImplementation;

    /// @notice Emitted when a new proxy is deployed
    event ProxyDeployed(address indexed proxyAddress, address indexed owner);

    constructor(address _proxyImplementation) {
        if (_proxyImplementation == address(0)) {
            revert Errors.IntuitionFeeProxy_ZeroAddress();
        }
        proxyImplementation = _proxyImplementation;
    }

    /// @notice Deploys a new UUPS Upgradeable proxy and initializes it
    /// @param _feeRecipient Address to receive collected fees
    /// @param _depositFixedFee Initial fixed fee per deposit (in wei)
    /// @param _depositPercentageFee Initial percentage fee for deposits (base 10000)
    /// @param _initialAdmins Array of initial admin addresses to whitelist
    function deployProxy(
        address _feeRecipient,
        uint256 _depositFixedFee,
        uint256 _depositPercentageFee,
        address[] memory _initialAdmins
    ) external returns (address) {
        bytes memory data = abi.encodeWithSelector(
            IntuitionFeeProxy.initialize.selector,
            _feeRecipient,
            _depositFixedFee,
            _depositPercentageFee,
            _initialAdmins
        );
        
        ERC1967Proxy proxy = new ERC1967Proxy(proxyImplementation, data);
        emit ProxyDeployed(address(proxy), msg.sender);
        return address(proxy);
    }
}
