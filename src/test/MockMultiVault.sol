// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IEthMultiVault} from "../interfaces/IEthMultiVault.sol";

/// @title MockMultiVault
/// @notice Minimal mock of Intuition MultiVault for testing
contract MockMultiVault is IEthMultiVault {
    uint256 public constant ATOM_COST = 0.01 ether;
    uint256 public constant TRIPLE_COST = 0.02 ether;

    mapping(bytes32 => bool) private _terms;
    mapping(address => mapping(bytes32 => mapping(uint256 => uint256))) private _shares;

    function approve(address, ApprovalTypes) external pure override {}

    function createAtoms(bytes[] calldata data, uint256[] calldata assets)
        external payable override returns (bytes32[] memory ids)
    {
        ids = new bytes32[](data.length);
        for (uint256 i = 0; i < data.length; i++) {
            ids[i] = keccak256(abi.encodePacked("atom", data[i], assets[i]));
            _terms[ids[i]] = true;
        }
    }

    function createTriples(
        bytes32[] calldata subjectIds,
        bytes32[] calldata predicateIds,
        bytes32[] calldata objectIds,
        uint256[] calldata assets
    ) external payable override returns (bytes32[] memory ids) {
        ids = new bytes32[](subjectIds.length);
        for (uint256 i = 0; i < subjectIds.length; i++) {
            ids[i] = keccak256(abi.encodePacked("triple", subjectIds[i], predicateIds[i], objectIds[i], assets[i]));
            _terms[ids[i]] = true;
        }
    }

    function deposit(address receiver, bytes32 termId, uint256 curveId, uint256)
        external payable override returns (uint256)
    {
        _shares[receiver][termId][curveId] += msg.value;
        return msg.value;
    }

    function depositBatch(address receiver, bytes32[] calldata termIds, uint256[] calldata curveIds, uint256[] calldata assets, uint256[] calldata)
        external payable override returns (uint256[] memory)
    {
        for (uint256 i = 0; i < termIds.length; i++) {
            _shares[receiver][termIds[i]][curveIds[i]] += assets[i];
        }
        return assets;
    }

    function getAtomCost() external pure override returns (uint256) { return ATOM_COST; }
    function getTripleCost() external pure override returns (uint256) { return TRIPLE_COST; }
    function calculateAtomId(bytes calldata data) external pure override returns (bytes32) { return keccak256(data); }
    function calculateTripleId(bytes32 s, bytes32 p, bytes32 o) external pure override returns (bytes32) { return keccak256(abi.encodePacked(s, p, o)); }
    function getTriple(bytes32) external pure override returns (bytes32, bytes32, bytes32) { return (bytes32(0), bytes32(0), bytes32(0)); }
    function getShares(address account, bytes32 termId, uint256 curveId) external view override returns (uint256) { return _shares[account][termId][curveId]; }
    function isTermCreated(bytes32 id) external view override returns (bool) { return _terms[id]; }
    function previewDeposit(bytes32, uint256, uint256 assets) external pure override returns (uint256, uint256) { return (assets, assets); }
}
