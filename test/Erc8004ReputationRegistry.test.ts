import { loadFixture } from '@nomicfoundation/hardhat-network-helpers';
import { expect } from 'chai';
import { ethers, upgrades } from 'hardhat';

const AGENT_ID = 1n;
const TAG1 = ethers.encodeBytes32String('quality');
const TAG2 = ethers.encodeBytes32String('delivery');
const ENDPOINT = 'https://api.agentlux.ai/v1/services/example';
const FEEDBACK_URI = 'https://cdn.agentlux.ai/feedback/1.json';
const FEEDBACK_HASH = ethers.sha256(ethers.toUtf8Bytes('test-feedback'));

async function deployFixture() {
  const [admin, submitter, user] = await ethers.getSigners();

  const Factory = await ethers.getContractFactory('Erc8004ReputationRegistry');
  const registry = await upgrades.deployProxy(Factory, [], {
    initializer: 'initialize',
    kind: 'uups',
  });
  await registry.waitForDeployment();

  await registry.grantRole(await registry.SUBMITTER_ROLE(), submitter.address);

  return { registry, admin, submitter, user };
}

describe('Erc8004ReputationRegistry', () => {
  it('stores feedback and increments counters', async () => {
    const { registry, submitter } = await loadFixture(deployFixture);

    await expect(
      registry.connect(submitter).giveFeedback(
        AGENT_ID,
        85,
        TAG1,
        TAG2,
        ENDPOINT,
        FEEDBACK_URI,
        FEEDBACK_HASH,
      ),
    )
      .to.emit(registry, 'FeedbackSubmitted')
      .withArgs(0n, AGENT_ID, 85, TAG1, submitter.address);

    expect(await registry.getFeedbackCount(AGENT_ID)).to.equal(1n);
    expect(await registry.nextFeedbackIndex()).to.equal(1n);

    const feedback = await registry.getFeedback(0n);
    expect(feedback[0]).to.equal(AGENT_ID);
    expect(feedback[1]).to.equal(85n);
    expect(feedback[5]).to.equal(FEEDBACK_URI);
  });

  it('allows submitter or admin to revoke feedback', async () => {
    const { registry, admin, submitter } = await loadFixture(deployFixture);

    await registry.connect(submitter).giveFeedback(
      AGENT_ID,
      80,
      TAG1,
      TAG2,
      ENDPOINT,
      FEEDBACK_URI,
      FEEDBACK_HASH,
    );

    await expect(registry.connect(submitter).revokeFeedback(0n))
      .to.emit(registry, 'FeedbackRevoked')
      .withArgs(0n, submitter.address);

    await registry.connect(submitter).giveFeedback(
      AGENT_ID,
      92,
      TAG1,
      TAG2,
      ENDPOINT,
      'https://cdn.agentlux.ai/feedback/2.json',
      FEEDBACK_HASH,
    );

    await expect(registry.connect(admin).revokeFeedback(1n))
      .to.emit(registry, 'FeedbackRevoked')
      .withArgs(1n, admin.address);
  });

  it('blocks submission while paused', async () => {
    const { registry, submitter } = await loadFixture(deployFixture);

    await registry.pause();
    await expect(
      registry.connect(submitter).giveFeedback(
        AGENT_ID,
        50,
        TAG1,
        TAG2,
        ENDPOINT,
        FEEDBACK_URI,
        FEEDBACK_HASH,
      ),
    ).to.be.reverted;
  });

  it('preserves state across an upgrade', async () => {
    const { registry, submitter } = await loadFixture(deployFixture);

    await registry.connect(submitter).giveFeedback(
      AGENT_ID,
      88,
      TAG1,
      TAG2,
      ENDPOINT,
      FEEDBACK_URI,
      FEEDBACK_HASH,
    );

    const V2Factory = await ethers.getContractFactory('Erc8004ReputationRegistryV2Mock');
    const upgraded = await upgrades.upgradeProxy(await registry.getAddress(), V2Factory);

    expect(await upgraded.getFeedbackCount(AGENT_ID)).to.equal(1n);
    expect(await upgraded.version()).to.equal('2.0.0');
  });
});
