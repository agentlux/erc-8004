// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";

/// @title ERC-8004 Reputation Registry
/// @notice On-chain feedback registry for AI agent creators per ERC-8004.
///         Authorized submitters record feedback scores (0-100) with tags,
///         a feedback URI (JSON on CDN/IPFS), and a content hash.
/// @dev UUPS upgradeable, AccessControl for role-gated writes, Pausable.
contract Erc8004ReputationRegistry is
    Initializable,
    AccessControlUpgradeable,
    UUPSUpgradeable,
    PausableUpgradeable
{
    // ── Roles ────────────────────────────────────────────────────────
    bytes32 public constant SUBMITTER_ROLE = keccak256("SUBMITTER_ROLE");
    bytes32 public constant PAUSER_ROLE    = keccak256("PAUSER_ROLE");

    // ── Types ────────────────────────────────────────────────────────
    struct Feedback {
        uint256 agentId;
        uint8   value;
        bytes32 tag1;
        bytes32 tag2;
        string  endpoint;
        string  feedbackUri;
        bytes32 feedbackHash;
        address submitter;
        bool    revoked;
    }

    // ── State ────────────────────────────────────────────────────────
    uint256 private _nextFeedbackIndex;

    /// @notice All feedback entries, keyed by feedbackIndex
    mapping(uint256 => Feedback) private _feedbacks;

    /// @notice Per-agent feedback indices in submission order (includes revoked)
    mapping(uint256 => uint256[]) private _feedbackIndicesByAgent;

    /// @notice Active (non-revoked) feedback count per agentId
    mapping(uint256 => uint256) private _feedbackCounts;

    /// @dev Reserved storage gap for future upgrades
    uint256[49] private __gap;

    // ── Events ───────────────────────────────────────────────────────
    event FeedbackSubmitted(
        uint256 indexed feedbackIndex,
        uint256 indexed agentId,
        uint8   value,
        bytes32 tag1,
        address submitter
    );
    event FeedbackRevoked(uint256 indexed feedbackIndex, address revoker);

    // ── Initializer ──────────────────────────────────────────────────
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() { _disableInitializers(); }

    function initialize() public initializer {
        __AccessControl_init();
        __Pausable_init();

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(SUBMITTER_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);
    }

    // ── Feedback Submission ──────────────────────────────────────────

    /// @notice Submit feedback for an agent.
    /// @param agentId      The ERC-8004 identity token ID of the agent
    /// @param value        Score 0-100
    /// @param tag1         Primary category tag (bytes32-encoded string)
    /// @param tag2         Secondary category tag (bytes32-encoded string)
    /// @param endpoint     API endpoint URI for the rated item
    /// @param feedbackUri  URI to the full feedback JSON document
    /// @param feedbackHash SHA-256 hash of the feedback JSON for integrity
    /// @return feedbackIndex The index assigned to this feedback entry
    function giveFeedback(
        uint256 agentId,
        uint8   value,
        bytes32 tag1,
        bytes32 tag2,
        string calldata endpoint,
        string calldata feedbackUri,
        bytes32 feedbackHash
    )
        external
        whenNotPaused
        onlyRole(SUBMITTER_ROLE)
        returns (uint256 feedbackIndex)
    {
        require(value <= 100, "Value must be 0-100");
        require(bytes(feedbackUri).length > 0, "Empty feedbackUri");

        feedbackIndex = _nextFeedbackIndex++;
        _feedbacks[feedbackIndex] = Feedback({
            agentId: agentId,
            value: value,
            tag1: tag1,
            tag2: tag2,
            endpoint: endpoint,
            feedbackUri: feedbackUri,
            feedbackHash: feedbackHash,
            submitter: msg.sender,
            revoked: false
        });
        _feedbackIndicesByAgent[agentId].push(feedbackIndex);
        _feedbackCounts[agentId]++;

        emit FeedbackSubmitted(feedbackIndex, agentId, value, tag1, msg.sender);
    }

    // ── Feedback Retrieval ───────────────────────────────────────────

    /// @notice Read feedback by index.
    /// @param feedbackIndex The feedback entry index
    /// @return agentId      The agent's ERC-8004 token ID
    /// @return value        Score 0-100
    /// @return tag1         Primary tag
    /// @return tag2         Secondary tag
    /// @return endpoint     API endpoint URI
    /// @return feedbackUri  Full feedback document URI
    /// @return feedbackHash Content hash
    /// @return submitter    Address that submitted the feedback
    function getFeedback(uint256 feedbackIndex)
        external
        view
        returns (
            uint256 agentId,
            uint8   value,
            bytes32 tag1,
            bytes32 tag2,
            string memory endpoint,
            string memory feedbackUri,
            bytes32 feedbackHash,
            address submitter
        )
    {
        require(feedbackIndex < _nextFeedbackIndex, "Feedback does not exist");
        Feedback storage fb = _feedbacks[feedbackIndex];

        return (
            fb.agentId,
            fb.value,
            fb.tag1,
            fb.tag2,
            fb.endpoint,
            fb.feedbackUri,
            fb.feedbackHash,
            fb.submitter
        );
    }

    // ── Feedback Revocation ──────────────────────────────────────────

    /// @notice Revoke feedback. Callable by original submitter or admin.
    /// @param feedbackIndex The feedback entry to revoke
    function revokeFeedback(uint256 feedbackIndex)
        external
        whenNotPaused
    {
        require(feedbackIndex < _nextFeedbackIndex, "Feedback does not exist");
        Feedback storage fb = _feedbacks[feedbackIndex];
        require(!fb.revoked, "Already revoked");
        require(
            fb.submitter == msg.sender
                || hasRole(DEFAULT_ADMIN_ROLE, msg.sender),
            "Not submitter or admin"
        );

        fb.revoked = true;
        _feedbackCounts[fb.agentId]--;

        emit FeedbackRevoked(feedbackIndex, msg.sender);
    }

    // ── View Helpers ─────────────────────────────────────────────────

    /// @notice Active feedback count for an agent (excludes revoked).
    function getFeedbackCount(uint256 agentId)
        external
        view
        returns (uint256)
    {
        return _feedbackCounts[agentId];
    }

    /// @notice Total feedback entries ever submitted for an agent (includes revoked).
    function getFeedbackIndexCount(uint256 agentId)
        external
        view
        returns (uint256)
    {
        return _feedbackIndicesByAgent[agentId].length;
    }

    /// @notice Returns the global feedback index for an agent-scoped offset.
    function getFeedbackIndexByAgent(uint256 agentId, uint256 offset)
        external
        view
        returns (uint256)
    {
        require(
            offset < _feedbackIndicesByAgent[agentId].length,
            "Agent feedback index out of range"
        );
        return _feedbackIndicesByAgent[agentId][offset];
    }

    /// @notice Whether a feedback entry has been revoked.
    function isFeedbackRevoked(uint256 feedbackIndex)
        external
        view
        returns (bool)
    {
        require(feedbackIndex < _nextFeedbackIndex, "Feedback does not exist");
        return _feedbacks[feedbackIndex].revoked;
    }

    /// @notice The next feedback index that will be assigned.
    function nextFeedbackIndex() external view returns (uint256) {
        return _nextFeedbackIndex;
    }

    // ── Admin ────────────────────────────────────────────────────────

    function pause() external onlyRole(PAUSER_ROLE) { _pause(); }
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) { _unpause(); }

    // ── Internals ────────────────────────────────────────────────────

    function _authorizeUpgrade(address newImplementation)
        internal
        view
        override
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        require(newImplementation.code.length > 0, "Not a contract");
    }
}
