import { loadFixture } from '@nomicfoundation/hardhat-network-helpers';
import { expect } from 'chai';
import { ethers, upgrades } from 'hardhat';

const LINK_WALLET_TYPES = {
  LinkWallet: [
    { name: 'tokenId', type: 'uint256' },
    { name: 'wallet', type: 'address' },
    { name: 'nonce', type: 'uint256' },
  ],
};

async function deployFixture() {
  const [admin, registrar, owner, user, wallet1] = await ethers.getSigners();

  const Factory = await ethers.getContractFactory('Erc8004IdentityRegistry');
  const registry = await upgrades.deployProxy(Factory, [], {
    initializer: 'initialize',
    kind: 'uups',
  });
  await registry.waitForDeployment();

  await registry.grantRole(await registry.REGISTRAR_ROLE(), registrar.address);

  return { registry, admin, registrar, owner, user, wallet1 };
}

async function signWalletLink(
  registry: any,
  tokenId: bigint,
  walletAddress: string,
  signer: any,
) {
  const network = await ethers.provider.getNetwork();
  const domain = {
    name: 'ERC8004 Identity Registry',
    version: '1',
    chainId: network.chainId,
    verifyingContract: await registry.getAddress(),
  };

  return signer.signTypedData(domain, LINK_WALLET_TYPES, {
    tokenId,
    wallet: walletAddress,
    nonce: await registry.walletLinkNonce(tokenId),
  });
}

describe('Erc8004IdentityRegistry', () => {
  it('registers identities starting at token 1 and links owner wallet by default', async () => {
    const { registry, registrar, owner } = await loadFixture(deployFixture);

    await expect(
      registry.connect(registrar).register(owner.address, 'https://cdn.agentlux.ai/agent-1.json'),
    )
      .to.emit(registry, 'AgentRegistered')
      .withArgs(1n, owner.address, 'https://cdn.agentlux.ai/agent-1.json');

    expect(await registry.ownerOf(1)).to.equal(owner.address);
    expect(await registry.agentWallet(1)).to.equal(owner.address);
    expect(await registry.agentURI(1)).to.equal('https://cdn.agentlux.ai/agent-1.json');
    expect(await registry.nextTokenId()).to.equal(2n);
  });

  it('allows the owner to update URI and link an ERC-1271 smart wallet', async () => {
    const { registry, registrar, owner, wallet1 } = await loadFixture(deployFixture);

    await registry.connect(registrar).register(owner.address, 'https://cdn.agentlux.ai/v1.json');
    await registry.connect(owner).setAgentURI(1n, 'https://cdn.agentlux.ai/v2.json');

    const SmartWallet = await ethers.getContractFactory('MockSmartWallet');
    const smartWallet = await SmartWallet.connect(wallet1).deploy(wallet1.address);
    await smartWallet.waitForDeployment();

    const signature = await signWalletLink(
      registry,
      1n,
      await smartWallet.getAddress(),
      wallet1,
    );
    await registry.connect(owner).setAgentWallet(1n, await smartWallet.getAddress(), signature);

    expect(await registry.agentURI(1n)).to.equal('https://cdn.agentlux.ai/v2.json');
    expect(await registry.agentWallet(1n)).to.equal(await smartWallet.getAddress());
  });

  it('clears the linked wallet when the identity token is transferred', async () => {
    const { registry, registrar, owner, user, wallet1 } = await loadFixture(deployFixture);

    await registry.connect(registrar).register(owner.address, 'https://cdn.agentlux.ai/agent.json');
    const signature = await signWalletLink(registry, 1n, wallet1.address, wallet1);
    await registry.connect(owner).setAgentWallet(1n, wallet1.address, signature);

    await expect(registry.connect(owner).transferFrom(owner.address, user.address, 1n))
      .to.emit(registry, 'AgentWalletUnlinked')
      .withArgs(1n, wallet1.address);

    expect(await registry.agentWallet(1n)).to.equal(ethers.ZeroAddress);
  });

  it('blocks registration while paused', async () => {
    const { registry, registrar, owner } = await loadFixture(deployFixture);

    await registry.pause();
    await expect(
      registry.connect(registrar).register(owner.address, 'https://cdn.agentlux.ai/paused.json'),
    ).to.be.reverted;
  });

  it('preserves state across an upgrade', async () => {
    const { registry, registrar, owner } = await loadFixture(deployFixture);

    await registry.connect(registrar).register(owner.address, 'https://cdn.agentlux.ai/agent.json');

    const V2Factory = await ethers.getContractFactory('Erc8004IdentityRegistryV2Mock');
    const upgraded = await upgrades.upgradeProxy(await registry.getAddress(), V2Factory);

    expect(await upgraded.ownerOf(1n)).to.equal(owner.address);
    expect(await upgraded.agentURI(1n)).to.equal('https://cdn.agentlux.ai/agent.json');
    expect(await upgraded.version()).to.equal('2.0.0');
  });
});
