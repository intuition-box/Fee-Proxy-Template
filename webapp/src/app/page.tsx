"use client";

import { useState } from "react";
import { BrowserProvider, Contract, parseEther } from "ethers";

// Ethers implementation
const FACTORY_ABI = [
  "function deployProxy(address _feeRecipient, uint256 _depositFixedFee, uint256 _depositPercentageFee, address[] memory _initialAdmins) external returns (address)"
];

const FACTORY_ADDRESS = "0x5FbDB2315678afecb367f032d93F642f64180aa3"; // Local hardhat placeholder

export default function Home() {
  const [loading, setLoading] = useState(false);
  const [proxyAddress, setProxyAddress] = useState<string | null>(null);
  
  // Form State
  const [feeRecipient, setFeeRecipient] = useState("");
  const [depositFixedFee, setDepositFixedFee] = useState("0.1");
  const [depositPercentageFee, setDepositPercentageFee] = useState("500");
  const [initialAdmins, setInitialAdmins] = useState("");

  const handleDeploy = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setProxyAddress(null);

    try {
      if (!(window as any).ethereum) throw new Error("No Web3 wallet detected.");
      const provider = new BrowserProvider((window as any).ethereum);
      const signer = await provider.getSigner();

      const factory = new Contract(FACTORY_ADDRESS, FACTORY_ABI, signer);
      
      const adminArray = initialAdmins.split(",").map(a => a.trim()).filter(a => a);
      if (adminArray.length === 0) adminArray.push(await signer.getAddress()); // Default to deployer

      const tx = await factory.deployProxy(
        feeRecipient || await signer.getAddress(), // Default to deployer
        parseEther(depositFixedFee),
        BigInt(depositPercentageFee),
        adminArray
      );

      const receipt = await tx.wait();
      
      // Parse Factory Address (Usually first log address or returned from custom parse)
      // For simplicity, we just notify success in UI
      setProxyAddress("Deployment Confirmed: " + tx.hash);

    } catch (error: any) {
      console.error(error);
      alert(error.message || "Deployment failed.");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="container">
      <div className="title-box">
        <h1>Sovereign Engine</h1>
        <p>Intuition Fee-Proxy UUPS Factory</p>
      </div>

      <form onSubmit={handleDeploy}>
        <div className="input-group">
          <label>Fee Recipient (ETH Address)</label>
          <input 
            type="text" 
            placeholder="0x..." 
            value={feeRecipient} 
            onChange={(e) => setFeeRecipient(e.target.value)} 
          />
        </div>

        <div className="input-group">
          <label>Deposit Fixed Fee (ETH)</label>
          <input 
            type="number" 
            step="0.0001" 
            placeholder="0.1" 
            value={depositFixedFee} 
            onChange={(e) => setDepositFixedFee(e.target.value)} 
          />
        </div>

        <div className="input-group">
          <label>Deposit Percentage (BPS, 10000 = 100%)</label>
          <input 
            type="number" 
            step="1" 
            placeholder="500" 
            value={depositPercentageFee} 
            onChange={(e) => setDepositPercentageFee(e.target.value)} 
          />
        </div>

        <div className="input-group">
          <label>Initial Admins (Comma Separated)</label>
          <input 
            type="text" 
            placeholder="0xAdmin1, 0xAdmin2" 
            value={initialAdmins} 
            onChange={(e) => setInitialAdmins(e.target.value)} 
          />
        </div>

        <button type="submit" className="btn-primary" disabled={loading}>
          {loading ? "Injecting Data..." : "Deploy Intuition Proxy"}
        </button>
      </form>

      {proxyAddress && (
        <div className="status-box">
          <span style={{color: "var(--accent)"}}>SUCCESS:</span> {proxyAddress}
        </div>
      )}
    </div>
  );
}
