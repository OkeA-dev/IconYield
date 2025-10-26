module iconyield::icon_token {
    // ═══════════════════════════════════════════════════════════════════════
    // ICON TOKEN - Native Staking Token
    // ═══════════════════════════════════════════════════════════════════════
    //
    // A custom fungible token (ICON) that can be used for staking
    // Features:
    // - Fixed supply cap enforced by TreasuryCap
    // - Minting controlled by treasury holder
    // - Standard Sui Coin implementation
    // - Can be used in the IconYield staking protocol
    //
    // ═══════════════════════════════════════════════════════════════════════

    use sui::coin::{Self, Coin, TreasuryCap};
    use sui::url;

    /// One-time witness for token creation
    public struct ICON_TOKEN has drop {}

    /// Token metadata holder
    public struct TokenInfo has key {
        id: UID,
        total_supply: u64,
        max_supply: u64,
    }

    // ═══════════════════════════════════════════════════════════════════════
    // CONSTANTS
    // ═══════════════════════════════════════════════════════════════════════

    const MAX_SUPPLY: u64 = 1_000_000_000_000_000_000; // 1 billion tokens with 9 decimals
    const DECIMALS: u8 = 9;

    // Error codes
    const EMaxSupplyExceeded: u64 = 1;

    // ═══════════════════════════════════════════════════════════════════════
    // INITIALIZATION
    // ═══════════════════════════════════════════════════════════════════════

    /// Initialize the ICON token
    /// 
    /// Creates token metadata and treasury capability.
    /// Called once when module is published.
    fun init(witness: ICON_TOKEN, ctx: &mut TxContext) {
        let (treasury_cap, metadata) = coin::create_currency(
            witness,
            DECIMALS,
            b"ICON",
            b"Icon Token",
            b"Native token for IconYield staking protocol",
            option::some(url::new_unsafe_from_bytes(b"https://iconyield.io/icon.png")),
            ctx
        );

        // Make metadata immutable and shared
        transfer::public_freeze_object(metadata);

        // Create token info tracker
        let token_info = TokenInfo {
            id: object::new(ctx),
            total_supply: 0,
            max_supply: MAX_SUPPLY,
        };
        transfer::share_object(token_info);

        // Transfer treasury to deployer
        transfer::public_transfer(treasury_cap, ctx.sender());
    }

    // ═══════════════════════════════════════════════════════════════════════
    // PUBLIC FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════

    /// Mint new ICON tokens (treasury holder only)
    /// 
    /// Args:
    /// - treasury_cap: Proof of treasury ownership
    /// - info: Token info for supply tracking
    /// - amount: Number of tokens to mint
    /// - ctx: Transaction context
    /// 
    /// Returns: Newly minted Coin<ICON_TOKEN>
    /// 
    /// Aborts if: Minting would exceed max supply
    public fun mint(
        treasury_cap: &mut TreasuryCap<ICON_TOKEN>,
        info: &mut TokenInfo,
        amount: u64,
        ctx: &mut TxContext
    ): Coin<ICON_TOKEN> {
        assert!(info.total_supply + amount <= info.max_supply, EMaxSupplyExceeded);
        
        info.total_supply = info.total_supply + amount;
        coin::mint(treasury_cap, amount, ctx)
    }

    /// Burn ICON tokens
    /// 
    /// Reduces total supply by burning coins
    public fun burn(
        treasury_cap: &mut TreasuryCap<ICON_TOKEN>,
        info: &mut TokenInfo,
        coin: Coin<ICON_TOKEN>
    ) {
        let amount = coin::value(&coin);
        info.total_supply = info.total_supply - amount;
        coin::burn(treasury_cap, coin);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════

    /// Get current total supply
    public fun total_supply(info: &TokenInfo): u64 {
        info.total_supply
    }

    /// Get maximum supply cap
    public fun max_supply(info: &TokenInfo): u64 {
        info.max_supply
    }

    /// Get remaining mintable amount
    public fun remaining_supply(info: &TokenInfo): u64 {
        info.max_supply - info.total_supply
    }

    // ═══════════════════════════════════════════════════════════════════════
    // TEST-ONLY FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════

    #[test_only]
    public fun init_for_testing(ctx: &mut TxContext) {
        init(ICON_TOKEN {}, ctx);
    }
}
