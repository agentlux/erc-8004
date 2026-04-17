import { ethers, upgrades } from 'hardhat';

function getRuntimeRegistrarAddress(): string | null {
  if (process.env.ERC8004_REGISTRAR_ADDRESS) {
    return ethers.getAddress(process.env.ERC8004_REGISTRAR_ADDRESS);
  }
  return null;
}

async function main() {
  const [deployer] = await ethers.getSigners();
  const network = await ethers.provider.getNetwork();
  const runtimeRegistrar = getRuntimeRegistrarAddress();

  if (!runtimeRegistrar) {
    throw new Error('ERC8004_REGISTRAR_ADDRESS must be set');
  }

  console.log('Deploying ERC-8004 Identity Registry');
  console.log('Network:', network.name, network.chainId.toString());
  console.log('Deployer:', deployer.address);
  console.log('Runtime registrar:', runtimeRegistrar);

  const Factory = await ethers.getContractFactory('Erc8004IdentityRegistry');
  const registry = await upgrades.deployProxy(Factory, [], {
    initializer: 'initialize',
    kind: 'uups',
  });
  await registry.waitForDeployment();

  if (runtimeRegistrar.toLowerCase() !== deployer.address.toLowerCase()) {
    const tx = await registry.grantRole(await registry.REGISTRAR_ROLE(), runtimeRegistrar);
    await tx.wait();
  }

  console.log('Proxy:', await registry.getAddress());
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
