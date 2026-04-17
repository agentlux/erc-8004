import { ethers, upgrades } from 'hardhat';

function getRuntimeSubmitterAddress(): string | null {
  if (process.env.ERC8004_REGISTRAR_ADDRESS) {
    return ethers.getAddress(process.env.ERC8004_REGISTRAR_ADDRESS);
  }
  return null;
}

async function main() {
  const [deployer] = await ethers.getSigners();
  const network = await ethers.provider.getNetwork();
  const runtimeSubmitter = getRuntimeSubmitterAddress();

  if (!runtimeSubmitter) {
    throw new Error('ERC8004_REGISTRAR_ADDRESS must be set');
  }

  console.log('Deploying ERC-8004 Reputation Registry');
  console.log('Network:', network.name, network.chainId.toString());
  console.log('Deployer:', deployer.address);
  console.log('Runtime submitter:', runtimeSubmitter);

  const Factory = await ethers.getContractFactory('Erc8004ReputationRegistry');
  const registry = await upgrades.deployProxy(Factory, [], {
    initializer: 'initialize',
    kind: 'uups',
  });
  await registry.waitForDeployment();

  if (runtimeSubmitter.toLowerCase() !== deployer.address.toLowerCase()) {
    const tx = await registry.grantRole(await registry.SUBMITTER_ROLE(), runtimeSubmitter);
    await tx.wait();
  }

  console.log('Proxy:', await registry.getAddress());
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
