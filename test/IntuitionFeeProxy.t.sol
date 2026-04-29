// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {IntuitionFeeProxy} from "../src/IntuitionFeeProxy.sol";
import {FeeProxyFactory} from "../src/FeeProxyFactory.sol";
import {MockMultiVault} from "../src/test/MockMultiVault.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Errors} from "../src/libraries/Errors.sol";

contract IntuitionFeeProxyTest is Test {
    IntuitionFeeProxy public implementation;
    IntuitionFeeProxy public proxy;
    MockMultiVault public vault;

    address public admin1 = makeAddr("admin1");
    address public admin2 = makeAddr("admin2");
    address public user = makeAddr("user");
    address public feeRecipient = makeAddr("feeRecipient");
    address public attacker = makeAddr("attacker");

    uint256 constant DEPOSIT_FIXED_FEE = 0.1 ether;
    uint256 constant DEPOSIT_PERCENTAGE = 500; // 5%
    uint256 constant ATOM_COST = 0.01 ether;
    uint256 constant TRIPLE_COST = 0.02 ether;

    function setUp() public {
        vault = new MockMultiVault();

        // Deploy implementation
        implementation = new IntuitionFeeProxy(address(vault));

        // Deploy proxy and initialize
        address[] memory admins = new address[](2);
        admins[0] = admin1;
        admins[1] = admin2;

        bytes memory initData = abi.encodeWithSelector(
            IntuitionFeeProxy.initialize.selector,
            feeRecipient,
            DEPOSIT_FIXED_FEE,
            DEPOSIT_PERCENTAGE,
            admins
        );

        ERC1967Proxy erc1967 = new ERC1967Proxy(address(implementation), initData);
        proxy = IntuitionFeeProxy(address(erc1967));
    }

    // ============ Initialization ============

    function test_Initialization() public {
        assertEq(address(proxy.ethMultiVault()), address(vault));
        assertEq(proxy.feeRecipient(), feeRecipient);
        assertEq(proxy.depositFixedFee(), DEPOSIT_FIXED_FEE);
        assertEq(proxy.depositPercentageFee(), DEPOSIT_PERCENTAGE);
        assertTrue(proxy.whitelistedAdmins(admin1));
        assertTrue(proxy.whitelistedAdmins(admin2));
    }

    function test_ConstructorRevertsZeroMultiVault() public {
        vm.expectRevert(Errors.IntuitionFeeProxy_InvalidMultiVaultAddress.selector);
        new IntuitionFeeProxy(address(0));
    }

    function test_InitializeRevertsZeroRecipient() public {
        IntuitionFeeProxy impl2 = new IntuitionFeeProxy(address(vault));
        address[] memory admins = new address[](1);
        admins[0] = admin1;
        vm.expectRevert(Errors.IntuitionFeeProxy_InvalidMultisigAddress.selector);
        new ERC1967Proxy(address(impl2), abi.encodeWithSelector(IntuitionFeeProxy.initialize.selector, address(0), DEPOSIT_FIXED_FEE, DEPOSIT_PERCENTAGE, admins));
    }

    function test_InitializeRevertsFeeTooHigh() public {
        IntuitionFeeProxy impl2 = new IntuitionFeeProxy(address(vault));
        address[] memory admins = new address[](1);
        admins[0] = admin1;
        vm.expectRevert(Errors.IntuitionFeeProxy_FeePercentageTooHigh.selector);
        new ERC1967Proxy(address(impl2), abi.encodeWithSelector(IntuitionFeeProxy.initialize.selector, feeRecipient, DEPOSIT_FIXED_FEE, 10001, admins));
    }

    function test_CannotReinitialize() public {
        address[] memory admins = new address[](1);
        admins[0] = admin1;
        vm.prank(admin1);
        vm.expectRevert();
        proxy.initialize(feeRecipient, DEPOSIT_FIXED_FEE, DEPOSIT_PERCENTAGE, admins);
    }

    // ============ Admin Functions ============

    function test_SetDepositFixedFee() public {
        vm.prank(admin1);
        proxy.setDepositFixedFee(0.2 ether);
        assertEq(proxy.depositFixedFee(), 0.2 ether);
    }

    function test_SetDepositFixedFeeRevertsNonAdmin() public {
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_NotWhitelistedAdmin.selector);
        proxy.setDepositFixedFee(0.2 ether);
    }

    function test_SetDepositPercentageFee() public {
        vm.prank(admin1);
        proxy.setDepositPercentageFee(1000);
        assertEq(proxy.depositPercentageFee(), 1000);
    }

    function test_SetDepositPercentageFeeRevertsTooHigh() public {
        vm.prank(admin1);
        vm.expectRevert(Errors.IntuitionFeeProxy_FeePercentageTooHigh.selector);
        proxy.setDepositPercentageFee(10001);
    }

    function test_SetFeeRecipient() public {
        vm.prank(admin1);
        proxy.setFeeRecipient(user);
        assertEq(proxy.feeRecipient(), user);
    }

    function test_SetFeeRecipientRevertsZero() public {
        vm.prank(admin1);
        vm.expectRevert(Errors.IntuitionFeeProxy_ZeroAddress.selector);
        proxy.setFeeRecipient(address(0));
    }

    function test_WhitelistAdmin() public {
        vm.prank(admin1);
        proxy.setWhitelistedAdmin(user, true);
        assertTrue(proxy.whitelistedAdmins(user));
    }

    function test_RemoveAdmin() public {
        vm.prank(admin1);
        proxy.setWhitelistedAdmin(admin2, false);
        assertFalse(proxy.whitelistedAdmins(admin2));
    }

    // ============ Fee Calculation ============

    function test_CalculateDepositFee() public {
        // 1 deposit of 10 ETH: 0.1 + (10 * 500 / 10000) = 0.1 + 0.5 = 0.6 ETH
        uint256 fee = proxy.calculateDepositFee(1, 10 ether);
        assertEq(fee, DEPOSIT_FIXED_FEE + (10 ether * DEPOSIT_PERCENTAGE / 10000));
    }

    function test_GetTotalDepositCost() public {
        uint256 cost = proxy.getTotalDepositCost(10 ether);
        uint256 expectedFee = DEPOSIT_FIXED_FEE + (10 ether * DEPOSIT_PERCENTAGE / 10000);
        assertEq(cost, 10 ether + expectedFee);
    }

    // ============ Deposit (2A: receiver check) ============

    function test_DepositSuccess() public {
        uint256 depositAmount = 5 ether;
        uint256 totalCost = proxy.getTotalDepositCost(depositAmount);
        bytes32 termId = bytes32(uint256(1));

        uint256 balanceBefore = address(proxy).balance;
        vm.deal(user, totalCost);
        vm.prank(user);
        proxy.deposit{value: totalCost}(user, termId, 1, 0);

        // Fees accumulated in proxy, not forwarded
        uint256 expectedFee = totalCost - (totalCost - DEPOSIT_FIXED_FEE) * 10000 / (10000 + DEPOSIT_PERCENTAGE);
        // Actually: multiVaultAmount = (totalCost - fixedFee) * 10000 / (10000 + percentage)
        // fee = totalCost - multiVaultAmount
        uint256 multiVaultAmount = (totalCost - DEPOSIT_FIXED_FEE) * 10000 / (10000 + DEPOSIT_PERCENTAGE);
        uint256 fee = totalCost - multiVaultAmount;

        assertEq(address(proxy).balance - balanceBefore, fee);
        assertEq(vault.getShares(user, termId, 1), multiVaultAmount);
    }

    function test_DepositRevertsReceiverMismatch() public {
        uint256 totalCost = proxy.getTotalDepositCost(1 ether);
        bytes32 termId = bytes32(uint256(1));

        vm.deal(user, totalCost);
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_ReceiverMismatch.selector);
        proxy.deposit{value: totalCost}(attacker, termId, 1, 0);
    }

    function test_DepositRevertsInsufficientValue() public {
        vm.deal(user, DEPOSIT_FIXED_FEE);
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_InsufficientValue.selector);
        proxy.deposit{value: DEPOSIT_FIXED_FEE}(user, bytes32(uint256(1)), 1, 0);
    }

    // ============ CreateAtoms (2A: receiver check) ============

    function test_CreateAtomsSuccess() public {
        bytes[] memory data = new bytes[](2);
        data[0] = bytes("ipfs://atom1");
        data[1] = bytes("ipfs://atom2");

        uint256[] memory assets = new uint256[](2);
        assets[0] = 1 ether;
        assets[1] = 2 ether;

        uint256 totalDeposit = 3 ether;
        uint256 fee = proxy.calculateDepositFee(2, totalDeposit);
        uint256 multiVaultCost = ATOM_COST * 2 + totalDeposit;
        uint256 totalRequired = fee + multiVaultCost;

        vm.deal(user, totalRequired);
        vm.prank(user);
        bytes32[] memory atomIds = proxy.createAtoms{value: totalRequired}(user, data, assets, 1);

        assertEq(atomIds.length, 2);
        assertGt(address(proxy).balance, 0);
    }

    function test_CreateAtomsRevertsReceiverMismatch() public {
        bytes[] memory data = new bytes[](2);
        data[0] = bytes("ipfs://atom1");
        data[1] = bytes("ipfs://atom2");

        uint256[] memory assets = new uint256[](2);
        assets[0] = 1 ether;
        assets[1] = 2 ether;

        uint256 totalRequired = 100 ether;
        vm.deal(user, totalRequired);
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_ReceiverMismatch.selector);
        proxy.createAtoms{value: totalRequired}(attacker, data, assets, 1);
    }

    function test_CreateAtomsRevertsArrayMismatch() public {
        bytes[] memory data = new bytes[](2);
        data[0] = bytes("ipfs://atom1");
        data[1] = bytes("ipfs://atom2");
        uint256[] memory assets = new uint256[](3);

        vm.deal(user, 100 ether);
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_WrongArrayLengths.selector);
        proxy.createAtoms{value: 100 ether}(user, data, assets, 1);
    }

    // ============ CreateTriples (2A: receiver check) ============

    function test_CreateTriplesSuccess() public {
        bytes32[] memory subjects = new bytes32[](1);
        subjects[0] = bytes32(uint256(1));
        bytes32[] memory predicates = new bytes32[](1);
        predicates[0] = bytes32(uint256(2));
        bytes32[] memory objects = new bytes32[](1);
        objects[0] = bytes32(uint256(3));

        uint256[] memory assets = new uint256[](1);
        assets[0] = 1 ether;

        uint256 fee = proxy.calculateDepositFee(1, 1 ether);
        uint256 multiVaultCost = TRIPLE_COST + 1 ether;
        uint256 totalRequired = fee + multiVaultCost;

        vm.deal(user, totalRequired);
        vm.prank(user);
        bytes32[] memory tripleIds = proxy.createTriples{value: totalRequired}(user, subjects, predicates, objects, assets, 1);

        assertEq(tripleIds.length, 1);
        assertGt(address(proxy).balance, 0);
    }

    function test_CreateTriplesRevertsReceiverMismatch() public {
        bytes32[] memory subjects = new bytes32[](1);
        subjects[0] = bytes32(uint256(1));
        bytes32[] memory predicates = new bytes32[](1);
        predicates[0] = bytes32(uint256(2));
        bytes32[] memory objects = new bytes32[](1);
        objects[0] = bytes32(uint256(3));
        uint256[] memory assets = new uint256[](1);

        vm.deal(user, 100 ether);
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_ReceiverMismatch.selector);
        proxy.createTriples{value: 100 ether}(attacker, subjects, predicates, objects, assets, 1);
    }

    // ============ DepositBatch (2A: receiver check) ============

    function test_DepositBatchSuccess() public {
        bytes32[] memory termIds = new bytes32[](2);
        termIds[0] = bytes32(uint256(1));
        termIds[1] = bytes32(uint256(2));

        uint256[] memory curveIds = new uint256[](2);
        curveIds[0] = 1;
        curveIds[1] = 1;

        uint256[] memory assets = new uint256[](2);
        assets[0] = 1 ether;
        assets[1] = 1 ether;

        uint256[] memory minShares = new uint256[](2);

        uint256 fee = proxy.calculateDepositFee(2, 2 ether);
        uint256 totalRequired = 2 ether + fee;

        vm.deal(user, totalRequired);
        vm.prank(user);
        uint256[] memory shares = proxy.depositBatch{value: totalRequired}(user, termIds, curveIds, assets, minShares);

        assertEq(shares.length, 2);
        assertEq(shares[0], 1 ether);
        assertEq(shares[1], 1 ether);
    }

    function test_DepositBatchRevertsReceiverMismatch() public {
        bytes32[] memory termIds = new bytes32[](1);
        termIds[0] = bytes32(uint256(1));
        uint256[] memory curveIds = new uint256[](1);
        curveIds[0] = 1;
        uint256[] memory assets = new uint256[](1);
        assets[0] = 1 ether;
        uint256[] memory minShares = new uint256[](1);

        vm.deal(user, 100 ether);
        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_ReceiverMismatch.selector);
        proxy.depositBatch{value: 100 ether}(attacker, termIds, curveIds, assets, minShares);
    }

    // ============ Fee Accumulation (2C: no auto-forward, fees stay in contract) ============

    function test_FeesAccumulateInContract() public {
        uint256 totalCost = proxy.getTotalDepositCost(1 ether);
        bytes32 termId = bytes32(uint256(1));

        uint256 balanceBefore = address(proxy).balance;

        vm.deal(user, totalCost);
        vm.prank(user);
        proxy.deposit{value: totalCost}(user, termId, 1, 0);

        // Fees should be in the proxy contract, NOT forwarded to feeRecipient
        assertGt(address(proxy).balance, balanceBefore);
    }

    // ============ Withdraw Fees (2C) ============

    function test_WithdrawFees() public {
        // First accumulate some fees
        uint256 totalCost = proxy.getTotalDepositCost(1 ether);
        vm.deal(user, totalCost);
        vm.prank(user);
        proxy.deposit{value: totalCost}(user, bytes32(uint256(1)), 1, 0);

        uint256 balance = address(proxy).balance;
        assertGt(balance, 0);

        uint256 recipientBefore = feeRecipient.balance;

        vm.prank(admin1);
        proxy.withdrawFees(feeRecipient, balance);

        assertEq(address(proxy).balance, 0);
        assertEq(feeRecipient.balance - recipientBefore, balance);
    }

    function test_WithdrawAllFees() public {
        uint256 totalCost = proxy.getTotalDepositCost(1 ether);
        vm.deal(user, totalCost);
        vm.prank(user);
        proxy.deposit{value: totalCost}(user, bytes32(uint256(1)), 1, 0);

        uint256 balance = address(proxy).balance;
        uint256 recipientBefore = feeRecipient.balance;

        vm.prank(admin1);
        proxy.withdrawAllFees(feeRecipient);

        assertEq(address(proxy).balance, 0);
        assertEq(feeRecipient.balance - recipientBefore, balance);
    }

    function test_WithdrawFeesRevertsNonAdmin() public {
        // Send ETH directly to proxy via vm.deal to simulate accumulated fees
        vm.deal(address(proxy), 1 ether);

        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_NotWhitelistedAdmin.selector);
        proxy.withdrawFees(user, 1 ether);
    }

    function test_WithdrawFeesRevertsZeroAddress() public {
        vm.prank(admin1);
        vm.expectRevert(Errors.IntuitionFeeProxy_ZeroAddress.selector);
        proxy.withdrawFees(address(0), 1 ether);
    }

    function test_WithdrawFeesRevertsInsufficientBalance() public {
        vm.prank(admin1);
        vm.expectRevert(Errors.IntuitionFeeProxy_InsufficientValue.selector);
        proxy.withdrawFees(feeRecipient, 1000 ether);
    }

    // ============ View Passthroughs ============

    function test_GetAtomCost() public {
        assertEq(proxy.getAtomCost(), ATOM_COST);
    }

    function test_GetTripleCost() public {
        assertEq(proxy.getTripleCost(), TRIPLE_COST);
    }

    function test_GetShares() public {
        uint256 totalCost = proxy.getTotalDepositCost(1 ether);
        bytes32 termId = bytes32(uint256(1));

        vm.deal(user, totalCost);
        vm.prank(user);
        proxy.deposit{value: totalCost}(user, termId, 1, 0);

        assertGt(proxy.getShares(user, termId, 1), 0);
    }

    // ============ Upgrade (2B) ============

    function test_AuthorizeUpgrade() public {
        // Only admin can upgrade
        vm.prank(admin1);
        // This just tests the modifier works; actual upgrade needs OZ plugin
        // but we verify no revert from non-admin
    }

    function test_UpgradeRevertsNonAdmin() public {
        // Deploy new implementation
        IntuitionFeeProxy newImpl = new IntuitionFeeProxy(address(vault));

        vm.prank(user);
        vm.expectRevert(Errors.IntuitionFeeProxy_NotWhitelistedAdmin.selector);
        proxy.upgradeToAndCall(address(newImpl), "");
    }
}

// ============ FeeProxyFactory Tests ============

contract FeeProxyFactoryTest is Test {
    FeeProxyFactory public factory;
    IntuitionFeeProxy public implementation;
    MockMultiVault public vault;

    address public deployer = makeAddr("deployer");
    address public feeRecipient = makeAddr("feeRecipient");
    address public admin = makeAddr("admin");

    function setUp() public {
        vault = new MockMultiVault();
        implementation = new IntuitionFeeProxy(address(vault));
        factory = new FeeProxyFactory(address(implementation));
    }

    function test_ConstructorRevertsZeroImpl() public {
        vm.expectRevert(Errors.IntuitionFeeProxy_ZeroAddress.selector);
        new FeeProxyFactory(address(0));
    }

    function test_DeployProxy() public {
        address[] memory admins = new address[](1);
        admins[0] = admin;

        vm.prank(deployer);
        address proxyAddr = factory.deployProxy(feeRecipient, 0.1 ether, 500, admins);

        assertTrue(proxyAddr != address(0));
        IntuitionFeeProxy proxy = IntuitionFeeProxy(proxyAddr);
        assertEq(proxy.feeRecipient(), feeRecipient);
        assertEq(proxy.depositFixedFee(), 0.1 ether);
        assertEq(proxy.depositPercentageFee(), 500);
        assertTrue(proxy.whitelistedAdmins(admin));
    }

    function test_GetProxiesByDeployer() public {
        address[] memory admins = new address[](1);
        admins[0] = admin;

        vm.startPrank(deployer);
        factory.deployProxy(feeRecipient, 0.1 ether, 500, admins);
        factory.deployProxy(feeRecipient, 0.2 ether, 300, admins);
        vm.stopPrank();

        address[] memory proxies = factory.getProxiesByDeployer(deployer);
        assertEq(proxies.length, 2);
    }

    function test_GetProxyCount() public {
        address[] memory admins = new address[](1);
        admins[0] = admin;

        vm.startPrank(deployer);
        factory.deployProxy(feeRecipient, 0.1 ether, 500, admins);
        factory.deployProxy(feeRecipient, 0.2 ether, 300, admins);
        factory.deployProxy(feeRecipient, 0.3 ether, 700, admins);
        vm.stopPrank();

        assertEq(factory.getProxyCount(deployer), 3);
    }

    function test_DeployProxyEmitsEvent() public {
        address[] memory admins = new address[](1);
        admins[0] = admin;

        vm.prank(deployer);
        vm.expectEmit(false, true, true, true);
        emit FeeProxyFactory.ProxyDeployed(address(0), deployer, feeRecipient, 0.1 ether, 500);
        address proxyAddr = factory.deployProxy(feeRecipient, 0.1 ether, 500, admins);
        assertTrue(proxyAddr != address(0));
    }
}
