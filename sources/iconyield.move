module iconyield::iconyield {
    // ═══════════════════════════════════════════════════════════════════════
    // ICONYIELD STAKING PROTOCOL
    // ═══════════════════════════════════════════════════════════════════════
    // 
    // A staking protocol that allows users to:
    // 1. Stake SUI tokens into a shared pool
    // 2. Earn time-based rewards distributed proportionally to stake
    // 3. Withdraw stakes and claim accumulated rewards at any time
    //
    // REWARD MECHANISM (Synthetix Model):
    // - Rewards accumulate per second based on a configurable rate
    // - Each user earns proportional to their stake percentage
    // - Reward calculation uses "reward per token" stored globally
    // - User rewards = (user_stake * (current_rpt - user_rpt_paid)) + user_rewards
    // - Fixed-point arithmetic (multiplier: 1e9) maintains precision
    //
    // KEY INVARIANTS:
    // - Total staked always equals sum of all user stakes
    // - Reward balance must cover all claimable rewards
    // - Rewards update before any stake change to ensure accuracy
    //
    // ═══════════════════════════════════════════════════════════════════════

    use sui::coin::{Self, Coin};
    use sui::balance::{Self, Balance};
    use sui::sui::SUI;
    use sui::table::{Self, Table};

    // ═══════════════════════════════════════════════════════════════════════
    // ERROR CODES
    // ═══════════════════════════════════════════════════════════════════════
    
    const EInsufficientBalance: u64 = 1; // Attempted to unstake more than current stake
    const ENoStake: u64 = 2; // User has no active stake in the pool
    const EInvalidRewardRate: u64 = 3; // Reward rate exceeds maximum safe limit
    const EZeroAmount: u64 = 4; // Attempted operation with zero amount

    // ═══════════════════════════════════════════════════════════════════════
    // CONSTANTS - Reward Calculation Parameters
    // ═══════════════════════════════════════════════════════════════════════
    
    // Fixed-point precision multiplier for reward calculations
    // Prevents precision loss in division operations
    const PRECISION_MULTIPLIER: u256 = 1_000_000_000;
    
    // Maximum reward rate per second (10,000 tokens/sec)
    // Prevents overflow in reward calculations
    const MAX_REWARD_RATE: u64 = 10_000_000_000_000;

    // ═══════════════════════════════════════════════════════════════════════
    // STRUCTS
    // ═══════════════════════════════════════════════════════════════════════

    /// Global staking pool - shared object accessible by all users
    /// 
    /// Fields:
    /// - total_staked: Sum of all user stakes (used for reward distribution)
    /// - reward_per_token_stored: Accumulated rewards per staked token (with PRECISION_MULTIPLIER)
    /// - last_update_time: Last timestamp when reward_per_token_stored was updated
    /// - reward_rate: Reward tokens distributed per second to all stakers
    /// - reward_balance: Pool's reserve of reward tokens for distribution
    /// - staked_balance: Total tokens staked by all users
    /// - user_stakes: Mapping from user address to their stake record
    public struct StakingPool has key {
        id: UID,
        total_staked: u64,
        reward_per_token_stored: u256,
        last_update_time: u64,
        reward_rate: u64,
        reward_balance: Balance<SUI>,
        staked_balance: Balance<SUI>,
        user_stakes: Table<address, UserStake>,
    }

    /// Individual user's stake record
    /// 
    /// Fields:
    /// - amount: Number of tokens currently staked by this user
    /// - reward_per_token_paid: Snapshot of reward_per_token_stored when user last interacted
    /// - rewards: Accumulated but unclaimed rewards for this user
    public struct UserStake has store {
        amount: u64,
        reward_per_token_paid: u256,
        rewards: u64,
    }

    /// Administrative capability for privileged operations
    /// Only the holder can adjust protocol parameters (e.g., reward rate)
    public struct AdminCap has key, store {
        id: UID,
    }

    // ═══════════════════════════════════════════════════════════════════════
    // INITIALIZATION
    // ═══════════════════════════════════════════════════════════════════════

    /// Initialize the staking protocol
    /// 
    /// Creates:
    /// 1. A shared StakingPool object accessible to all users
    /// 2. An AdminCap owned by the deployer for protocol management
    /// 
    /// Called automatically once when the module is published
    fun init(ctx: &mut TxContext) {
        let pool = StakingPool {
            id: object::new(ctx),
            total_staked: 0,
            reward_per_token_stored: 0,
            last_update_time: 0,
            reward_rate: 0,
            reward_balance: balance::zero(),
            staked_balance: balance::zero(),
            user_stakes: table::new(ctx),
        };
        transfer::share_object(pool);

        let admin_cap = AdminCap {
            id: object::new(ctx),
        };
        transfer::transfer(admin_cap, ctx.sender());
    }

    #[test_only]
    public fun init_for_testing(ctx: &mut TxContext) {
        init(ctx);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // INTERNAL HELPER FUNCTIONS - Reward Accounting
    // ═══════════════════════════════════════════════════════════════════════

    /// Calculate the current "reward per token" value
    /// 
    /// This represents the cumulative rewards earned per staked token since inception.
    /// Formula: reward_per_token_stored + (time_delta * reward_rate * PRECISION) / total_staked
    /// 
    /// Args:
    /// - pool: Reference to the staking pool
    /// - current_time: Current timestamp in seconds
    /// 
    /// Returns: Updated reward per token value (with PRECISION_MULTIPLIER applied)
    /// 
    /// Note: If no tokens are staked, returns the stored value unchanged to avoid division by zero
    fun reward_per_token(pool: &StakingPool, current_time: u64): u256 {
        if (pool.total_staked == 0) {
            return pool.reward_per_token_stored
        };
        
        let time_delta = current_time - pool.last_update_time;
        let reward_delta = (time_delta as u256) * (pool.reward_rate as u256);
        let per_token_delta = (reward_delta * PRECISION_MULTIPLIER) / (pool.total_staked as u256);
        
        pool.reward_per_token_stored + per_token_delta
    }

    /// Calculate total earned rewards for a user
    /// 
    /// Formula: rewards + (stake * (current_rpt - user_rpt_paid)) / PRECISION
    /// Where:
    /// - rewards: Previously accumulated unclaimed rewards
    /// - stake: User's current staked amount
    /// - current_rpt: Current reward per token
    /// - user_rpt_paid: Reward per token when user last interacted
    /// 
    /// Args:
    /// - user_stake: User's stake record
    /// - reward_per_token: Current reward per token value
    /// 
    /// Returns: Total claimable rewards for the user
    fun earned(user_stake: &UserStake, reward_per_token: u256): u64 {
        let delta = reward_per_token - user_stake.reward_per_token_paid;
        let new_rewards = ((user_stake.amount as u256) * delta) / PRECISION_MULTIPLIER;
        user_stake.rewards + (new_rewards as u64)
    }

    /// Update pool and user reward accounting to current time
    /// 
    /// This critical function must be called before any stake changes to ensure
    /// accurate reward distribution. It:
    /// 1. Updates global reward_per_token_stored to current time
    /// 2. Sets last_update_time to now
    /// 3. Calculates and stores user's earned rewards
    /// 4. Updates user's reward_per_token_paid snapshot
    /// 
    /// Args:
    /// - pool: Mutable reference to staking pool
    /// - user: Address of user to update
    /// - current_time: Current timestamp in seconds
    fun update_reward(pool: &mut StakingPool, user: address, current_time: u64) {
        let rpt = reward_per_token(pool, current_time);
        pool.reward_per_token_stored = rpt;
        pool.last_update_time = current_time;

        if (table::contains(&pool.user_stakes, user)) {
            let user_stake = table::borrow_mut(&mut pool.user_stakes, user);
            user_stake.rewards = earned(user_stake, rpt);
            user_stake.reward_per_token_paid = rpt;
        };
    }

    // ═══════════════════════════════════════════════════════════════════════
    // PUBLIC FUNCTIONS - User Operations
    // ═══════════════════════════════════════════════════════════════════════

    /// Stake tokens into the pool to start earning rewards
    /// 
    /// Process:
    /// 1. Update reward accounting for this user
    /// 2. Create user stake record if first time staking
    /// 3. Add tokens to user's stake amount
    /// 4. Update total pool stake
    /// 5. Transfer tokens into pool's staked_balance
    /// 
    /// Args:
    /// - pool: Mutable staking pool reference
    /// - stake_coin: SUI tokens to stake
    /// - clock: Sui clock for timestamp
    /// - ctx: Transaction context
    /// 
    /// Aborts if: stake_coin value is zero
    public fun stake(
        pool: &mut StakingPool,
        stake_coin: Coin<SUI>,
        clock: &sui::clock::Clock,
        ctx: &mut TxContext
    ) {
        let amount = coin::value(&stake_coin);
        assert!(amount > 0, EZeroAmount);
        
        let user = ctx.sender();
        let current_time = sui::clock::timestamp_ms(clock) / 1000;

        // Sync rewards before changing user's stake
        update_reward(pool, user, current_time);

        if (!table::contains(&pool.user_stakes, user)) {
            table::add(&mut pool.user_stakes, user, UserStake {
                amount: 0,
                reward_per_token_paid: pool.reward_per_token_stored,
                rewards: 0,
            });
        };

        let user_stake = table::borrow_mut(&mut pool.user_stakes, user);
        user_stake.amount = user_stake.amount + amount;
        pool.total_staked = pool.total_staked + amount;

        coin::put(&mut pool.staked_balance, stake_coin);
    }

    /// Withdraw staked tokens from the pool
    /// 
    /// Process:
    /// 1. Verify user has sufficient stake
    /// 2. Update reward accounting (user earns rewards up to this moment)
    /// 3. Reduce user stake and total pool stake
    /// 4. Transfer tokens back to user
    /// 
    /// Args:
    /// - pool: Mutable staking pool reference
    /// - amount: Number of tokens to unstake
    /// - clock: Sui clock for timestamp
    /// - ctx: Transaction context
    /// 
    /// Aborts if:
    /// - User has no stake record
    /// - Amount exceeds user's current stake
    /// - Amount is zero
    #[allow(lint(self_transfer))]
    public fun unstake(
        pool: &mut StakingPool,
        amount: u64,
        clock: &sui::clock::Clock,
        ctx: &mut TxContext
    ) {
        assert!(amount > 0, EZeroAmount);
        
        let user = ctx.sender();
        let current_time = sui::clock::timestamp_ms(clock) / 1000;

        assert!(table::contains(&pool.user_stakes, user), ENoStake);
        // Sync rewards before withdrawing to capture earned amount
        
        update_reward(pool, user, current_time);

        let user_stake = table::borrow_mut(&mut pool.user_stakes, user);
        assert!(user_stake.amount >= amount, EInsufficientBalance);

        user_stake.amount = user_stake.amount - amount;
        pool.total_staked = pool.total_staked - amount;

        let unstaked_balance = balance::split(&mut pool.staked_balance, amount);
        let unstaked_coin = coin::from_balance(unstaked_balance, ctx);
        transfer::public_transfer(unstaked_coin, user);
    }

    /// Claim all accumulated rewards
    /// 
    /// Process:
    /// 1. Update reward accounting to calculate latest earnings
    /// 2. Get accumulated reward amount
    /// 3. Reset user's reward counter to zero
    /// 4. Transfer reward tokens to user
    /// 
    /// Args:
    /// - pool: Mutable staking pool reference
    /// - clock: Sui clock for timestamp
    /// - ctx: Transaction context
    /// 
    /// Aborts if: User has no stake record
    /// 
    /// Note: No-op if user has zero rewards (no transfer occurs)
    #[allow(lint(self_transfer))]
    public fun claim_rewards(
        pool: &mut StakingPool,
        clock: &sui::clock::Clock,
        ctx: &mut TxContext
    ) {
        let user = ctx.sender();
        let current_time = sui::clock::timestamp_ms(clock) / 1000;

        assert!(table::contains(&pool.user_stakes, user), ENoStake);
        // Update rewards and then transfer accumulated reward tokens to user
        
        update_reward(pool, user, current_time);

        let user_stake = table::borrow_mut(&mut pool.user_stakes, user);
        let reward_amount = user_stake.rewards;
        user_stake.rewards = 0;

        if (reward_amount > 0) {
            let reward_balance = balance::split(&mut pool.reward_balance, reward_amount);
            let reward_coin = coin::from_balance(reward_balance, ctx);
            transfer::public_transfer(reward_coin, user);
        };
    }

    // ═══════════════════════════════════════════════════════════════════════
    // ADMIN FUNCTIONS - Protocol Management
    // ═══════════════════════════════════════════════════════════════════════

    /// Add reward tokens to the pool's reserve
    /// 
    /// Anyone can fund the pool, but typically done by admin/treasury.
    /// Ensures pool has sufficient balance to pay out rewards.
    /// 
    /// Args:
    /// - pool: Mutable staking pool reference
    /// - reward_coin: SUI tokens to add to reward reserve
    /// - _ctx: Transaction context (unused)
    public fun fund_rewards(
        pool: &mut StakingPool,
        reward_coin: Coin<SUI>,
        _ctx: &mut TxContext
    ) {
        // Add reward tokens to pool reserve (used when users claim rewards)
        coin::put(&mut pool.reward_balance, reward_coin);
    }

    /// Update the reward emission rate (admin only)
    /// 
    /// Sets the number of reward tokens distributed per second across all stakers.
    /// Higher rate = faster reward accumulation.
    /// 
    /// Process:
    /// 1. Update accounting to current time (settles rewards at old rate)
    /// 2. Set new reward rate
    /// 3. Future rewards accumulate at new rate
    /// 
    /// Args:
    /// - _admin_cap: Proof of admin authority (ownership check)
    /// - pool: Mutable staking pool reference
    /// - reward_rate: New reward tokens per second
    /// - clock: Sui clock for timestamp
    /// - _ctx: Transaction context (unused)
    /// 
    /// Aborts if: reward_rate exceeds MAX_REWARD_RATE
    public fun set_reward_rate(
        _admin_cap: &AdminCap,
        pool: &mut StakingPool,
        reward_rate: u64,
        clock: &sui::clock::Clock,
        _ctx: &mut TxContext
    ) {
        assert!(reward_rate <= MAX_REWARD_RATE, EInvalidRewardRate);
        
        // Admin updates reward emission rate; first sync accounting
        let current_time = sui::clock::timestamp_ms(clock) / 1000;
        pool.reward_per_token_stored = reward_per_token(pool, current_time);
        pool.last_update_time = current_time;
        pool.reward_rate = reward_rate;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // VIEW FUNCTIONS - Read-Only Queries
    // ═══════════════════════════════════════════════════════════════════════

    /// Get user's current staked amount
    public fun get_staked_amount(pool: &StakingPool, user: address): u64 {
        if (!table::contains(&pool.user_stakes, user)) {
            return 0
        };
        table::borrow(&pool.user_stakes, user).amount
    }

    /// Calculate user's pending rewards without claiming
    /// 
    /// Useful for UI display of claimable rewards
    public fun get_pending_rewards(pool: &StakingPool, user: address, current_time: u64): u64 {
        // Return pending rewards without modifying state (view helper)
        if (!table::contains(&pool.user_stakes, user)) {
            return 0
        };
        let rpt = reward_per_token(pool, current_time);
        let user_stake = table::borrow(&pool.user_stakes, user);
        earned(user_stake, rpt)
    }

    /// Get total amount staked in the pool
    public fun get_total_staked(pool: &StakingPool): u64 {
        pool.total_staked
    }

    /// Get current reward rate (tokens per second)
    public fun get_reward_rate(pool: &StakingPool): u64 {
        pool.reward_rate
    }

    /// Get pool's available reward balance
    public fun get_reward_balance(pool: &StakingPool): u64 {
        balance::value(&pool.reward_balance)
    }
}


