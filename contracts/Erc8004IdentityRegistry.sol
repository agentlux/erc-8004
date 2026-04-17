// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts-upgradeable/token/ERC721/extensions/ERC721URIStorageUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/cryptography/EIP712Upgradeable.sol";
import "@openzeppelin/contracts/utils/cryptography/SignatureChecker.sol";

/// @title ERC-8004 Identity Registry
/// @notice On-chain identity registry for AI agents per ERC-8004 spec.
///         Each registration mints an ERC-721 token; the token URI is the
///         agent's registration document (JSON hosted on CDN/IPFS).
/// @dev UUPS upgradeable, AccessControl for role-gated writes, Pausable.
contract Erc8004IdentityRegistry is
    Initializable,
    ERC721URIStorageUpgradeable,
    AccessControlUpgradeable,
    UUPSUpgradeable,
    PausableUpgradeable,
    EIP712Upgradeable
{
    // ── Roles ────────────────────────────────────────────────────────
    bytes32 public constant REGISTRAR_ROLE = keccak256("REGISTRAR_ROLE");
    bytes32 public constant PAUSER_ROLE    = keccak256("PAUSER_ROLE");
    bytes32 private constant LINK_WALLET_TYPEHASH =
        keccak256("LinkWallet(uint256 tokenId,address wallet,uint256 nonce)");

    // ── State ────────────────────────────────────────────────────────
    uint256 private _nextTokenId;

    /// @notice Linked wallet address per token (agent → wallet binding)
    mapping(uint256 => address) private _agentWallets;
    mapping(uint256 => uint256) private _walletLinkNonces;

    /// @dev Reserved storage gap for future upgrades
    uint256[47] private __gap;

    // ── Events ───────────────────────────────────────────────────────
    event AgentRegistered(uint256 indexed tokenId, address indexed owner, string uri);
    event AgentURIUpdated(uint256 indexed tokenId, string uri);
    event AgentWalletLinked(uint256 indexed tokenId, address indexed wallet);
    event AgentWalletUnlinked(uint256 indexed tokenId, address indexed previousWallet);

    // ── Initializer ──────────────────────────────────────────────────
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() { _disableInitializers(); }

    function initialize() public initializer {
        __ERC721_init("ERC8004 Agent Identity", "ERC8004");
        __ERC721URIStorage_init();
        __AccessControl_init();
        __Pausable_init();
        __EIP712_init("ERC8004 Identity Registry", "1");

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(REGISTRAR_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);

        _nextTokenId = 1;
    }

    // ── Registration ─────────────────────────────────────────────────

    /// @notice Register a new agent identity.
    /// @param owner Wallet that will own the ERC-8004 identity token
    /// @param uri Registration document URI (JSON on CDN/IPFS)
    /// @return tokenId The minted ERC-721 token ID
    function register(address owner, string calldata uri)
        external
        whenNotPaused
        onlyRole(REGISTRAR_ROLE)
        returns (uint256 tokenId)
    {
        require(owner != address(0), "Zero owner");
        require(bytes(uri).length > 0, "Empty URI");

        tokenId = _nextTokenId++;
        _safeMint(owner, tokenId);
        _setTokenURI(tokenId, uri);
        _agentWallets[tokenId] = owner;

        emit AgentRegistered(tokenId, owner, uri);
        emit AgentWalletLinked(tokenId, owner);
    }

    // ── URI Management ───────────────────────────────────────────────

    /// @notice Update the registration URI for an existing agent identity.
    /// @dev Callable by token owner or REGISTRAR_ROLE.
    /// @param tokenId The agent token to update
    /// @param uri     New registration document URI
    function setAgentURI(uint256 tokenId, string calldata uri)
        external
        whenNotPaused
    {
        require(bytes(uri).length > 0, "Empty URI");
        require(
            ownerOf(tokenId) == msg.sender || hasRole(REGISTRAR_ROLE, msg.sender),
            "Not owner or registrar"
        );
        _setTokenURI(tokenId, uri);

        emit AgentURIUpdated(tokenId, uri);
    }

    /// @notice Read the registration URI for an agent identity.
    /// @param tokenId The agent token
    /// @return The registration document URI
    function agentURI(uint256 tokenId) external view returns (string memory) {
        // ownerOf will revert for non-existent tokens via ERC-721
        ownerOf(tokenId);
        return tokenURI(tokenId);
    }

    // ── Wallet Linking ───────────────────────────────────────────────

    /// @notice Link a wallet address to an agent identity.
    /// @dev The wallet owner must sign a message proving they control the
    ///      address. Signature format: EIP-712 LinkWallet(tokenId, wallet, nonce)
    ///      Callable by token owner or REGISTRAR_ROLE.
    /// @param tokenId The agent token
    /// @param wallet  The wallet address to link
    /// @param sig     ECDSA signature from the wallet owner
    function setAgentWallet(
        uint256 tokenId,
        address wallet,
        bytes calldata sig
    ) external whenNotPaused {
        require(wallet != address(0), "Zero wallet");
        require(
            ownerOf(tokenId) == msg.sender || hasRole(REGISTRAR_ROLE, msg.sender),
            "Not owner or registrar"
        );

        bytes32 structHash = keccak256(
            abi.encode(
                LINK_WALLET_TYPEHASH,
                tokenId,
                wallet,
                _walletLinkNonces[tokenId]
            )
        );
        bytes32 digest = _hashTypedDataV4(structHash);
        require(
            SignatureChecker.isValidSignatureNow(wallet, digest, sig),
            "Invalid wallet signature"
        );

        _agentWallets[tokenId] = wallet;
        unchecked {
            _walletLinkNonces[tokenId]++;
        }

        emit AgentWalletLinked(tokenId, wallet);
    }

    /// @notice Read the linked wallet for an agent identity.
    /// @param tokenId The agent token
    /// @return The linked wallet address (zero if not set)
    function agentWallet(uint256 tokenId) external view returns (address) {
        ownerOf(tokenId); // revert for non-existent tokens
        return _agentWallets[tokenId];
    }

    /// @notice Read the current wallet-link nonce for an agent identity.
    /// @dev Wallet-link signatures are single-use and include this nonce.
    function walletLinkNonce(uint256 tokenId) external view returns (uint256) {
        ownerOf(tokenId); // revert for non-existent tokens
        return _walletLinkNonces[tokenId];
    }

    // ── Admin ────────────────────────────────────────────────────────

    function pause() external onlyRole(PAUSER_ROLE) { _pause(); }
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) { _unpause(); }

    /// @notice Returns the next token ID that will be minted
    function nextTokenId() external view returns (uint256) { return _nextTokenId; }

    // ── Internals ────────────────────────────────────────────────────

    function _update(address to, uint256 tokenId, address auth)
        internal
        override
        whenNotPaused
        returns (address previousOwner)
    {
        previousOwner = super._update(to, tokenId, auth);

        if (previousOwner != address(0) && previousOwner != to) {
            address previousWallet = _agentWallets[tokenId];
            if (previousWallet != address(0)) {
                delete _agentWallets[tokenId];
                emit AgentWalletUnlinked(tokenId, previousWallet);
            }

            if (to != address(0)) {
                unchecked {
                    _walletLinkNonces[tokenId]++;
                }
            }
        }
    }

    function _authorizeUpgrade(address newImplementation)
        internal
        view
        override
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        require(newImplementation.code.length > 0, "Not a contract");
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721URIStorageUpgradeable, AccessControlUpgradeable)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
