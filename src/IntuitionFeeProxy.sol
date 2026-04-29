// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {IEthMultiVault} from "./interfaces/IEthMultiVault.sol";
import {Errors} from "./libraries/Errors.sol";

/// @title IntuitionFeeProxy
/// @notice UUPS-upgradeable proxy for Intuition MultiVault with fee collection
/// @dev Collects fees on deposits; fees accumulate in contract until withdrawn by admin
contract IntuitionFeeProxy is Initializable, UUPSUpgradeable {
    // ============ Constants ============

    uint256 public constant FEE_DENOMINATOR = 10000;
    uint256 public constant MAX_FEE_PERCENTAGE = 10000;

    // ============ Immutables ============

    /// @custom:oz-upgrades-unsafe-allow state-variable-immutable
    IEthMultiVault public immutable ethMultiVault;

    // ============ State Variables ============

    address public feeRecipient;
    uint256 public depositFixedFee;
    uint256 public depositPercentageFee;
    mapping(address => bool) public whitelistedAdmins;

    // ============ Events ============

    event FeeRecipientUpdated(address indexed oldRecipient, address indexed newRecipient);
    event DepositFixedFeeUpdated(uint256 oldFee, uint256 newFee);
    event DepositPercentageFeeUpdated(uint256 oldFee, uint256 newFee);
    event AdminWhitelistUpdated(address indexed admin, bool status);
    event FeesCollected(address indexed user, uint256 amount, string operation);
    event TransactionForwarded(string operation, address indexed user, uint256 fee, uint256 multiVaultValue, uint256 totalReceived);
    event MultiVaultSuccess(string operation, uint256 resultCount);
    event FeesWithdrawn(address indexed to, uint256 amount);

    // ============ Modifiers ============

    modifier onlyWhitelistedAdmin() {
        if (!whitelistedAdmins[msg.sender]) revert Errors.IntuitionFeeProxy_NotWhitelistedAdmin();
        _;
    }

    // ============ Constructor & Initializer ============

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor(address _ethMultiVault) {
        if (_ethMultiVault == address(0)) revert Errors.IntuitionFeeProxy_InvalidMultiVaultAddress();
        ethMultiVault = IEthMultiVault(_ethMultiVault);
        _disableInitializers();
    }

    function initialize(
        address _feeRecipient,
        uint256 _depositFixedFee,
        uint256 _depositPercentageFee,
        address[] memory _initialAdmins
    ) public initializer {
        if (_feeRecipient == address(0)) revert Errors.IntuitionFeeProxy_InvalidMultisigAddress();
        if (_depositPercentageFee > MAX_FEE_PERCENTAGE) revert Errors.IntuitionFeeProxy_FeePercentageTooHigh();

        feeRecipient = _feeRecipient;
        depositFixedFee = _depositFixedFee;
        depositPercentageFee = _depositPercentageFee;

        for (uint256 i = 0; i < _initialAdmins.length; i++) {
            if (_initialAdmins[i] != address(0)) {
                whitelistedAdmins[_initialAdmins[i]] = true;
                emit AdminWhitelistUpdated(_initialAdmins[i], true);
            }
        }
    }

    function _authorizeUpgrade(address) internal override onlyWhitelistedAdmin {}

    // ============ Fee Calculation ============

    function calculateDepositFee(uint256 depositCount, uint256 totalDeposit) public view returns (uint256) {
        uint256 fixedFee = depositFixedFee * depositCount;
        uint256 percentageFee = (totalDeposit * depositPercentageFee) / FEE_DENOMINATOR;
        return fixedFee + percentageFee;
    }

    function getTotalDepositCost(uint256 depositAmount) external view returns (uint256) {
        return depositAmount + calculateDepositFee(1, depositAmount);
    }

    function getTotalCreationCost(uint256 depositCount, uint256 totalDeposit, uint256 multiVaultCost) external view returns (uint256) {
        return multiVaultCost + calculateDepositFee(depositCount, totalDeposit);
    }

    // ============ Admin Functions ============

    function setDepositFixedFee(uint256 newFee) external onlyWhitelistedAdmin {
        uint256 oldFee = depositFixedFee;
        depositFixedFee = newFee;
        emit DepositFixedFeeUpdated(oldFee, newFee);
    }

    function setDepositPercentageFee(uint256 newFee) external onlyWhitelistedAdmin {
        if (newFee > MAX_FEE_PERCENTAGE) revert Errors.IntuitionFeeProxy_FeePercentageTooHigh();
        uint256 oldFee = depositPercentageFee;
        depositPercentageFee = newFee;
        emit DepositPercentageFeeUpdated(oldFee, newFee);
    }

    function setFeeRecipient(address newRecipient) external onlyWhitelistedAdmin {
        if (newRecipient == address(0)) revert Errors.IntuitionFeeProxy_ZeroAddress();
        address oldRecipient = feeRecipient;
        feeRecipient = newRecipient;
        emit FeeRecipientUpdated(oldRecipient, newRecipient);
    }

    function setWhitelistedAdmin(address admin, bool status) external onlyWhitelistedAdmin {
        if (admin == address(0)) revert Errors.IntuitionFeeProxy_ZeroAddress();
        whitelistedAdmins[admin] = status;
        emit AdminWhitelistUpdated(admin, status);
    }

    // ============ Admin Withdrawal ============

    function withdrawFees(address to, uint256 amount) external onlyWhitelistedAdmin {
        if (to == address(0)) revert Errors.IntuitionFeeProxy_ZeroAddress();
        if (amount > address(this).balance) revert Errors.IntuitionFeeProxy_InsufficientValue();
        (bool success, ) = to.call{value: amount}("");
        if (!success) revert Errors.IntuitionFeeProxy_TransferFailed();
        emit FeesWithdrawn(to, amount);
    }

    function withdrawAllFees(address to) external onlyWhitelistedAdmin {
        if (to == address(0)) revert Errors.IntuitionFeeProxy_ZeroAddress();
        uint256 amount = address(this).balance;
        if (amount == 0) return;
        (bool success, ) = to.call{value: amount}("");
        if (!success) revert Errors.IntuitionFeeProxy_TransferFailed();
        emit FeesWithdrawn(to, amount);
    }

    // ============ Proxy Functions (Payable) ============

    function createAtoms(
        address receiver,
        bytes[] calldata data,
        uint256[] calldata assets,
        uint256 curveId
    ) external payable returns (bytes32[] memory atomIds) {
        if (receiver != msg.sender) revert Errors.IntuitionFeeProxy_ReceiverMismatch();
        if (data.length != assets.length) revert Errors.IntuitionFeeProxy_WrongArrayLengths();

        uint256 count = data.length;
        uint256 atomCost = ethMultiVault.getAtomCost();
        uint256 totalDeposit = _sumArray(assets);
        uint256 depositCount = _countNonZero(assets);
        uint256 fee = calculateDepositFee(depositCount, totalDeposit);
        uint256 multiVaultCost = (atomCost * count) + totalDeposit;
        uint256 totalRequired = fee + multiVaultCost;

        if (msg.value < totalRequired) revert Errors.IntuitionFeeProxy_InsufficientValue();

        emit FeesCollected(msg.sender, fee, "createAtoms");
        emit TransactionForwarded("createAtoms", msg.sender, fee, multiVaultCost, msg.value);

        uint256[] memory minAssets = new uint256[](count);
        for (uint256 i = 0; i < count; i++) minAssets[i] = atomCost;
        atomIds = ethMultiVault.createAtoms{value: atomCost * count}(data, minAssets);

        for (uint256 i = 0; i < count; i++) {
            if (assets[i] > 0) {
                ethMultiVault.deposit{value: assets[i]}(receiver, atomIds[i], curveId, 0);
            }
        }

        emit MultiVaultSuccess("createAtoms", count);
    }

    function createTriples(
        address receiver,
        bytes32[] calldata subjectIds,
        bytes32[] calldata predicateIds,
        bytes32[] calldata objectIds,
        uint256[] calldata assets,
        uint256 curveId
    ) external payable returns (bytes32[] memory tripleIds) {
        if (receiver != msg.sender) revert Errors.IntuitionFeeProxy_ReceiverMismatch();
        if (subjectIds.length != predicateIds.length || predicateIds.length != objectIds.length || objectIds.length != assets.length) {
            revert Errors.IntuitionFeeProxy_WrongArrayLengths();
        }

        uint256 count = subjectIds.length;
        uint256 tripleCost = ethMultiVault.getTripleCost();
        uint256 totalDeposit = _sumArray(assets);
        uint256 depositCount = _countNonZero(assets);
        uint256 fee = calculateDepositFee(depositCount, totalDeposit);
        uint256 multiVaultCost = (tripleCost * count) + totalDeposit;
        uint256 totalRequired = fee + multiVaultCost;

        if (msg.value < totalRequired) revert Errors.IntuitionFeeProxy_InsufficientValue();

        emit FeesCollected(msg.sender, fee, "createTriples");
        emit TransactionForwarded("createTriples", msg.sender, fee, multiVaultCost, msg.value);

        uint256[] memory minAssets = new uint256[](count);
        for (uint256 i = 0; i < count; i++) minAssets[i] = tripleCost;
        tripleIds = ethMultiVault.createTriples{value: tripleCost * count}(subjectIds, predicateIds, objectIds, minAssets);

        for (uint256 i = 0; i < count; i++) {
            if (assets[i] > 0) {
                ethMultiVault.deposit{value: assets[i]}(receiver, tripleIds[i], curveId, 0);
            }
        }

        emit MultiVaultSuccess("createTriples", count);
    }

    function deposit(
        address receiver,
        bytes32 termId,
        uint256 curveId,
        uint256 minShares
    ) external payable returns (uint256 shares) {
        if (receiver != msg.sender) revert Errors.IntuitionFeeProxy_ReceiverMismatch();
        if (msg.value <= depositFixedFee) revert Errors.IntuitionFeeProxy_InsufficientValue();

        uint256 multiVaultAmount = (msg.value - depositFixedFee) * FEE_DENOMINATOR / (FEE_DENOMINATOR + depositPercentageFee);
        uint256 fee = msg.value - multiVaultAmount;

        emit FeesCollected(msg.sender, fee, "deposit");
        emit TransactionForwarded("deposit", msg.sender, fee, multiVaultAmount, msg.value);

        uint256 result = ethMultiVault.deposit{value: multiVaultAmount}(receiver, termId, curveId, minShares);
        emit MultiVaultSuccess("deposit", 1);
        return result;
    }

    function getMultiVaultAmountFromValue(uint256 msgValue) public view returns (uint256) {
        if (msgValue <= depositFixedFee) return 0;
        return (msgValue - depositFixedFee) * FEE_DENOMINATOR / (FEE_DENOMINATOR + depositPercentageFee);
    }

    function depositBatch(
        address receiver,
        bytes32[] calldata termIds,
        uint256[] calldata curveIds,
        uint256[] calldata assets,
        uint256[] calldata minShares
    ) external payable returns (uint256[] memory shares) {
        if (receiver != msg.sender) revert Errors.IntuitionFeeProxy_ReceiverMismatch();
        if (termIds.length != curveIds.length || curveIds.length != assets.length || assets.length != minShares.length) {
            revert Errors.IntuitionFeeProxy_WrongArrayLengths();
        }

        uint256 totalDeposit = _sumArray(assets);
        uint256 fee = calculateDepositFee(termIds.length, totalDeposit);
        uint256 totalRequired = totalDeposit + fee;

        if (msg.value < totalRequired) revert Errors.IntuitionFeeProxy_InsufficientValue();

        emit FeesCollected(msg.sender, fee, "depositBatch");
        emit TransactionForwarded("depositBatch", msg.sender, fee, totalDeposit, msg.value);

        uint256[] memory result = ethMultiVault.depositBatch{value: totalDeposit}(receiver, termIds, curveIds, assets, minShares);
        emit MultiVaultSuccess("depositBatch", result.length);
        return result;
    }

    // ============ View Functions (Passthrough) ============

    function getAtomCost() external view returns (uint256) { return ethMultiVault.getAtomCost(); }
    function getTripleCost() external view returns (uint256) { return ethMultiVault.getTripleCost(); }
    function calculateAtomId(bytes calldata data) external pure returns (bytes32) { return keccak256(data); }
    function calculateTripleId(bytes32 subjectId, bytes32 predicateId, bytes32 objectId) external view returns (bytes32) {
        return ethMultiVault.calculateTripleId(subjectId, predicateId, objectId);
    }
    function getTriple(bytes32 tripleId) external view returns (bytes32, bytes32, bytes32) {
        return ethMultiVault.getTriple(tripleId);
    }
    function getShares(address account, bytes32 termId, uint256 curveId) external view returns (uint256) {
        return ethMultiVault.getShares(account, termId, curveId);
    }
    function isTermCreated(bytes32 id) external view returns (bool) { return ethMultiVault.isTermCreated(id); }
    function previewDeposit(bytes32 termId, uint256 curveId, uint256 assets) external view returns (uint256, uint256) {
        return ethMultiVault.previewDeposit(termId, curveId, assets);
    }

    // ============ Internal Helpers ============

    function _sumArray(uint256[] calldata arr) internal pure returns (uint256 sum) {
        for (uint256 i = 0; i < arr.length; i++) sum += arr[i];
    }

    function _countNonZero(uint256[] calldata arr) internal pure returns (uint256 count) {
        for (uint256 i = 0; i < arr.length; i++) {
            if (arr[i] > 0) count++;
        }
    }
}
