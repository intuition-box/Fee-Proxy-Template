// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IEthMultiVault
/// @notice Interface for the Intuition MultiVault contract
interface IEthMultiVault {
    enum ApprovalTypes { NONE, DEPOSIT, REDEMPTION, BOTH }

    function approve(address sender, ApprovalTypes approvalType) external;
    function createAtoms(bytes[] calldata data, uint256[] calldata assets) external payable returns (bytes32[] memory);
    function createTriples(bytes32[] calldata subjectIds, bytes32[] calldata predicateIds, bytes32[] calldata objectIds, uint256[] calldata assets) external payable returns (bytes32[] memory);
    function deposit(address receiver, bytes32 termId, uint256 curveId, uint256 minShares) external payable returns (uint256 shares);
    function depositBatch(address receiver, bytes32[] calldata termIds, uint256[] calldata curveIds, uint256[] calldata assets, uint256[] calldata minShares) external payable returns (uint256[] memory shares);

    function getAtomCost() external view returns (uint256);
    function getTripleCost() external view returns (uint256);
    function calculateAtomId(bytes calldata data) external pure returns (bytes32);
    function calculateTripleId(bytes32 subjectId, bytes32 predicateId, bytes32 objectId) external pure returns (bytes32);
    function getTriple(bytes32 tripleId) external view returns (bytes32, bytes32, bytes32);
    function getShares(address account, bytes32 termId, uint256 curveId) external view returns (uint256);
    function isTermCreated(bytes32 id) external view returns (bool);
    function previewDeposit(bytes32 termId, uint256 curveId, uint256 assets) external view returns (uint256, uint256);
}
