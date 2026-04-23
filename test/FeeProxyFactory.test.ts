import { expect } from "chai";
import { ethers, upgrades } from "hardhat";
import { loadFixture } from "@nomicfoundation/hardhat-toolbox/network-helpers";
import { FeeProxyFactory, IntuitionFeeProxy, MockMultiVault } from "../typechain-types";

describe("FeeProxyFactory", function () {
  const FEE_RECIPIENT = "0x0000000000000000000000000000000000000001";
  const DEPOSIT_FEE = ethers.parseEther("0.1");
  const DEPOSIT_PERCENTAGE = 500n;

  async function deployFixture() {
    const [owner, admin] = await ethers.getSigners();

    // Mock Vault
    const MockMultiVaultFactory = await ethers.getContractFactory("MockMultiVault");
    const mockMultiVault = await MockMultiVaultFactory.deploy();
    await mockMultiVault.waitForDeployment();

    // Deploy Implementation
    const IntuitionFeeProxyFactory = await ethers.getContractFactory("IntuitionFeeProxy");
    const implementation = await IntuitionFeeProxyFactory.deploy(await mockMultiVault.getAddress());
    await implementation.waitForDeployment();

    // Deploy Factory
    const FeeProxyFactoryFactory = await ethers.getContractFactory("FeeProxyFactory");
    const factory = await FeeProxyFactoryFactory.deploy(await implementation.getAddress());
    await factory.waitForDeployment();

    return { factory, implementation, mockMultiVault, owner, admin };
  }

  describe("Deployment", function () {
    it("Should deploy new proxy successfully and initialize it", async function () {
      const { factory, admin } = await loadFixture(deployFixture);

      const tx = await factory.deployProxy(FEE_RECIPIENT, DEPOSIT_FEE, DEPOSIT_PERCENTAGE, [admin.address]);
      const receipt = await tx.wait();
      
      const event = receipt?.logs.find((e: any) => e.fragment?.name === "ProxyDeployed");
      expect(event).to.not.be.undefined;

      const proxyAddress = (event as any).args[0];

      const IntuitionFeeProxyFactory = await ethers.getContractFactory("IntuitionFeeProxy");
      const clientProxy = IntuitionFeeProxyFactory.attach(proxyAddress) as IntuitionFeeProxy;

      expect(await clientProxy.feeRecipient()).to.equal(FEE_RECIPIENT);
      expect(await clientProxy.whitelistedAdmins(admin.address)).to.be.true;
    });
  });
});
