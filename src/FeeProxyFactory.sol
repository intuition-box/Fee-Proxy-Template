// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IntuitionFeeProxy} from "./IntuitionFeeProxy.sol";
import {Errors} from "./libraries/Errors.sol";

/// @title FeeProxyFactory
/// @notice Deploys UUPS-upgradeable IntuitionFeeProxy instances via ERC1967Proxy
/// @dev Pattern mirrors Uniswap V2 Factory — one implementation, many proxies
contract FeeProxyFactory {
    /// @notice The canonical implementation address for all proxy clones
    address public immutable proxyImplementation;

    /// @notice Emitted when a new proxy is deployed
    event ProxyDeployed(address indexed proxyAddress, address indexed deployer, address feeRecipient, uint256 depositFixedFee, uint256 depositPercentageFee);

    /// @notice Mapping from deployer to their deployed proxies
    mapping(address => address[]) private _proxiesByDeployer;

    constructor(address _proxyImplementation) {
        if (_proxyImplementation == address(0)) revert Errors.IntuitionFeeProxy_ZeroAddress();
        proxyImplementation = _proxyImplementation;
    }

    /// @notice Deploy a new upgradeable IntuitionFeeProxy
    /// @param _feeRecipient Address to receive collected fees
    /// @param _depositFixedFee Fixed fee per deposit in wei
    /// @param _depositPercentageFee Percentage fee in basis points (e.g. 500 = 5%)
    /// @param _initialAdmins Array of admin addresses to whitelist
    /// @return proxyAddr Address of the deployed proxy
    function deployProxy(
        address _feeRecipient,
        uint256 _depositFixedFee,
        uint256 _depositPercentageFee,
        address[] memory _initialAdmins
    ) external returns (address proxyAddr) {
        bytes memory initData = abi.encodeWithSelector(
            IntuitionFeeProxy.initialize.selector,
            _feeRecipient,
            _depositFixedFee,
            _depositPercentageFee,
            _initialAdmins
        );

        ERC1967Proxy proxy = new ERC1967Proxy(proxyImplementation, initData);
        proxyAddr = address(proxy);
        _proxiesByDeployer[msg.sender].push(proxyAddr);

        emit ProxyDeployed(proxyAddr, msg.sender, _feeRecipient, _depositFixedFee, _depositPercentageFee);
    }

    /// @notice Get all proxies deployed by a given address
    /// @param deployer Address to query
    /// @return Array of proxy addresses
    function getProxiesByDeployer(address deployer) external view returns (address[] memory) {
        return _proxiesByDeployer[deployer];
    }

    /// @notice Get the count of proxies deployed by an address
    /// @param deployer Address to query
    /// @return count Number of proxies deployed
    function getProxyCount(address deployer) external view returns (uint256) {
        return _proxiesByDeployer[deployer].length;
    }
}
