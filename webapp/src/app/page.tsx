"use client";

import { useState, useEffect, useCallback } from "react";
import { BrowserProvider, Contract, parseEther, formatEther } from "ethers";

// Factory ABI (minimal — just what we need)
const FACTORY_ABI = [
  "function deployProxy(address _feeRecipient, uint256 _depositFixedFee, uint256 _depositPercentageFee, address[] _initialAdmins) external returns (address)",
  "function getProxiesByDeployer(address deployer) external view returns (address[])",
  "function getProxyCount(address deployer) external view returns (uint256)",
  "event ProxyDeployed(address indexed proxyAddress, address indexed deployer, address feeRecipient, uint256 depositFixedFee, uint256 depositPercentageFee)",
];

// Proxy ABI (for reading state of deployed proxies)
const PROXY_ABI = [
  "function feeRecipient() external view returns (address)",
  "function depositFixedFee() external view returns (uint256)",
  "function depositPercentageFee() external view returns (uint256)",
];

const CHAINS: Record<number, { name: string; explorer: string }> = {
  1155:  { name: "Intuition Mainnet", explorer: "https://explorer.intuition.systems" },
  13579: { name: "Intuition Testnet",  explorer: "https://explorer.testnet.intuition.systems" },
  31337: { name: "Hardhat Local",      explorer: "" },
};

const FACTORY_ADDRESSES: Record<number, string> = {
  // Replace with actual deployed addresses
  31337: "0x5FbDB2315678afecb367f032d93F642f64180aa3",
};

interface DeployedProxy {
  address: string;
  feeRecipient: string;
  fixedFee: string;
  percentageFee: number;
}

export default function Home() {
  const [provider, setProvider] = useState<BrowserProvider | null>(null);
  const [signer, setSigner] = useState<string | null>(null);
  const [chainId, setChainId] = useState<number | null>(null);
  const [factoryAddress, setFactoryAddress] = useState<string>("");

  // Form state
  const [feeRecipient, setFeeRecipient] = useState("");
  const [depositFixedFee, setDepositFixedFee] = useState("0.1");
  const [depositPercentageFee, setDepositPercentageFee] = useState("500");
  const [initialAdmins, setInitialAdmins] = useState("");

  // UI state
  const [loading, setLoading] = useState(false);
  const [result, setResult] = useState<{ txHash: string; proxyAddress: string } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [deployedProxies, setDeployedProxies] = useState<DeployedProxy[]>([]);

  // Connect wallet
  const connect = useCallback(async () => {
    if (!(window as any).ethereum) {
      setError("No Web3 wallet detected. Install MetaMask or similar.");
      return;
    }
    try {
      const eth = (window as any).ethereum;
      const p = new BrowserProvider(eth);
      const accounts = await p.send("eth_requestAccounts", []);
      const network = await p.getNetwork();
      const signerAddr = accounts[0];

      setProvider(p);
      setSigner(signerAddr);
      setChainId(Number(network.chainId));

      // Set factory address for known chains
      const fa = FACTORY_ADDRESSES[Number(network.chainId)];
      if (fa) setFactoryAddress(fa);
    } catch (e: any) {
      setError(e.message || "Failed to connect wallet");
    }
  }, []);

  // Listen for chain/account changes
  useEffect(() => {
    const eth = (window as any).ethereum;
    if (!eth) return;

    const handleChainChanged = (id: string) => {
      const chainIdNum = parseInt(id, 16);
      setChainId(chainIdNum);
      const fa = FACTORY_ADDRESSES[chainIdNum];
      setFactoryAddress(fa || "");
      setResult(null);
      setDeployedProxies([]);
    };

    const handleAccountsChanged = (accounts: string[]) => {
      if (accounts.length === 0) {
        setSigner(null);
      } else {
        setSigner(accounts[0]);
      }
      setDeployedProxies([]);
    };

    eth.on("chainChanged", handleChainChanged);
    eth.on("accountsChanged", handleAccountsChanged);

    return () => {
      eth.removeListener("chainChanged", handleChainChanged);
      eth.removeListener("accountsChanged", handleAccountsChanged);
    };
  }, []);

  // Load deployed proxies when signer/factory changes
  useEffect(() => {
    if (!provider || !signer || !factoryAddress) return;

    async function load() {
      try {
        const factory = new Contract(factoryAddress, FACTORY_ABI, provider);
        const addrs: string[] = await factory.getProxiesByDeployer(signer);

        const proxies: DeployedProxy[] = [];
        for (const addr of addrs) {
          try {
            const p = new Contract(addr, PROXY_ABI, provider);
            const fr = await p.feeRecipient();
            const ff = await p.depositFixedFee();
            const pf = await p.depositPercentageFee();
            proxies.push({
              address: addr,
              feeRecipient: fr,
              fixedFee: formatEther(ff),
              percentageFee: Number(pf),
            });
          } catch {
            // skip broken proxies
          }
        }
        setDeployedProxies(proxies);
      } catch {
        // factory not deployed yet
      }
    }
    load();
  }, [provider, signer, factoryAddress]);

  // Deploy proxy
  const handleDeploy = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!provider || !signer || !factoryAddress) {
      setError("Connect wallet and set factory address first.");
      return;
    }

    setLoading(true);
    setError(null);
    setResult(null);

    try {
      const signerInstance = await provider.getSigner();
      const factory = new Contract(factoryAddress, FACTORY_ABI, signerInstance);

      const adminArray = initialAdmins
        .split(",")
        .map((a) => a.trim())
        .filter((a) => a.length > 0);

      if (adminArray.length === 0) {
        adminArray.push(signer);
      }

      const recipient = feeRecipient || signer;

      const tx = await factory.deployProxy(
        recipient,
        parseEther(depositFixedFee || "0.1"),
        BigInt(depositPercentageFee || "500"),
        adminArray,
      );

      const receipt = await tx.wait();

      // Parse ProxyDeployed event
      const event = receipt.logs.find(
        (log: any) => {
          try {
            const parsed = factory.interface.parseLog({ topics: log.topics as string[], data: log.data });
            return parsed?.name === "ProxyDeployed";
          } catch {
            return false;
          }
        }
      );

      let proxyAddress = "";
      if (event) {
        const parsed = factory.interface.parseLog({ topics: event.topics as string[], data: event.data });
        proxyAddress = parsed?.args.proxyAddress || "";
      }

      setResult({ txHash: tx.hash, proxyAddress });
      setDeployedProxies([]); // force refresh on next load
    } catch (e: any) {
      setError(e.reason || e.message || "Deployment failed");
    } finally {
      setLoading(false);
    }
  };

  const chain = chainId ? CHAINS[chainId] : null;
  const truncated = (addr: string) => addr.slice(0, 6) + "..." + addr.slice(-4);

  return (
    <main className="min-h-screen flex flex-col items-center justify-center p-4">
      <div className="w-full max-w-lg">
        {/* Header */}
        <div className="text-center mb-10">
          <h1 className="text-2xl font-bold text-accent mb-2">Fee Proxy Factory</h1>
          <p className="text-xs text-muted uppercase tracking-widest">
            Intuition MultiVault · UUPS Proxy Deployer
          </p>
        </div>

        {/* Wallet Connection */}
        <div className="bg-card border border-border rounded p-4 mb-6">
          {!signer ? (
            <button
              onClick={connect}
              className="w-full py-3 border border-accent text-accent font-bold text-xs uppercase tracking-widest
                         hover:bg-accent hover:text-black transition-colors rounded"
            >
              Connect Wallet
            </button>
          ) : (
            <div className="space-y-2 text-xs">
              <div className="flex justify-between">
                <span className="text-muted">Wallet</span>
                <span className="text-foreground font-bold">{truncated(signer)}</span>
              </div>
              <div className="flex justify-between">
                <span className="text-muted">Network</span>
                <span className={chain ? "text-accent font-bold" : "text-error"}>
                  {chain ? chain.name : `Unknown (${chainId})`}
                </span>
              </div>
              {chainId && !FACTORY_ADDRESSES[chainId] && (
                <div className="mt-2">
                  <label className="block text-muted mb-1">Factory Address (manual)</label>
                  <input
                    type="text"
                    value={factoryAddress}
                    onChange={(e) => setFactoryAddress(e.target.value)}
                    placeholder="0x..."
                    className="w-full bg-black border border-border rounded px-3 py-2 text-foreground font-mono text-xs
                               focus:border-accent outline-none"
                  />
                </div>
              )}
            </div>
          )}
        </div>

        {/* Deploy Form */}
        {signer && factoryAddress && (
          <form onSubmit={handleDeploy} className="bg-card border border-border rounded p-4 space-y-4">
            <h2 className="text-xs font-bold text-accent uppercase tracking-widest mb-4">Deploy Proxy</h2>

            <div>
              <label className="block text-[10px] text-muted uppercase tracking-widest mb-1">Fee Recipient</label>
              <input
                type="text"
                value={feeRecipient}
                onChange={(e) => setFeeRecipient(e.target.value)}
                placeholder={signer}
                className="w-full bg-black border border-border rounded px-3 py-2 text-foreground font-mono text-xs
                           focus:border-accent outline-none"
              />
              <p className="text-[10px] text-muted mt-1">Defaults to your address if empty</p>
            </div>

            <div>
              <label className="block text-[10px] text-muted uppercase tracking-widest mb-1">
                Fixed Fee (ETH per deposit)
              </label>
              <input
                type="number"
                step="0.0001"
                value={depositFixedFee}
                onChange={(e) => setDepositFixedFee(e.target.value)}
                className="w-full bg-black border border-border rounded px-3 py-2 text-foreground font-mono text-xs
                           focus:border-accent outline-none"
              />
            </div>

            <div>
              <label className="block text-[10px] text-muted uppercase tracking-widest mb-1">
                Percentage Fee (BPS · 500 = 5%)
              </label>
              <input
                type="number"
                step="1"
                min="0"
                max="10000"
                value={depositPercentageFee}
                onChange={(e) => setDepositPercentageFee(e.target.value)}
                className="w-full bg-black border border-border rounded px-3 py-2 text-foreground font-mono text-xs
                           focus:border-accent outline-none"
              />
            </div>

            <div>
              <label className="block text-[10px] text-muted uppercase tracking-widest mb-1">
                Admin Addresses (comma separated)
              </label>
              <input
                type="text"
                value={initialAdmins}
                onChange={(e) => setInitialAdmins(e.target.value)}
                placeholder="0xAdmin1, 0xAdmin2"
                className="w-full bg-black border border-border rounded px-3 py-2 text-foreground font-mono text-xs
                           focus:border-accent outline-none"
              />
            </div>

            <button
              type="submit"
              disabled={loading}
              className="w-full py-3 border border-accent text-accent font-bold text-xs uppercase tracking-widest
                         hover:bg-accent hover:text-black transition-colors rounded
                         disabled:opacity-40 disabled:cursor-not-allowed"
            >
              {loading ? "Deploying..." : "Deploy Proxy"}
            </button>

            {/* Result */}
            {result && (
              <div className="border-l-2 border-accent pl-3 py-2 mt-2 space-y-1">
                <p className="text-[10px] text-accent uppercase tracking-widest">Deployed</p>
                <p className="text-xs font-mono break-all">
                  <span className="text-muted">Tx: </span>
                  {chain?.explorer ? (
                    <a
                      href={`${chain.explorer}/tx/${result.txHash}`}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-foreground hover:text-accent underline"
                    >
                      {truncated(result.txHash)}
                    </a>
                  ) : (
                    <span className="text-foreground">{truncated(result.txHash)}</span>
                  )}
                </p>
                {result.proxyAddress && (
                  <p className="text-xs font-mono break-all">
                    <span className="text-muted">Proxy: </span>
                    <span className="text-accent font-bold">{result.proxyAddress}</span>
                  </p>
                )}
              </div>
            )}

            {/* Error */}
            {error && (
              <div className="border-l-2 border-error pl-3 py-2">
                <p className="text-xs text-error font-mono">{error}</p>
              </div>
            )}
          </form>
        )}

        {/* Deployed Proxies */}
        {signer && factoryAddress && deployedProxies.length > 0 && (
          <div className="mt-8 bg-card border border-border rounded p-4">
            <h2 className="text-xs font-bold text-accent uppercase tracking-widest mb-4">
              Your Proxies ({deployedProxies.length})
            </h2>
            <div className="space-y-3">
              {deployedProxies.map((p) => (
                <div key={p.address} className="bg-black border border-border rounded p-3 space-y-1">
                  <p className="text-xs font-mono text-accent break-all">{p.address}</p>
                  <p className="text-[10px] text-muted">
                    Fee: {p.fixedFee} ETH + {p.percentageFee / 100}% · Recipient: {truncated(p.feeRecipient)}
                  </p>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* Footer */}
        <div className="mt-12 text-center">
          <p className="text-[10px] text-muted uppercase tracking-widest">
            Fee Proxy Template V2 · UUPS Upgradeable
          </p>
          <p className="text-[10px] text-muted mt-1">
            Intuition Network · Mainnet 1155 · Testnet 13579
          </p>
        </div>
      </div>
    </main>
  );
}
