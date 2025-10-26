#[test_only]
module iconyield::iconyield_tests {
    use sui::test_scenario::{Self as ts};
    use sui::coin::{Self};
    use sui::sui::SUI;
    use sui::clock::{Self};
    use iconyield::iconyield::{Self, StakingPool, AdminCap};

    // Test constants
    const ADMIN: address = @0xAD;
    const USER1: address = @0x1;
    const USER2: address = @0x2;
    
    // Error codes for testing
    const EInsufficientBalance: u64 = 1;
    const ENoStake: u64 = 2;
    const EInvalidRewardRate: u64 = 3;
    const EZeroAmount: u64 = 4;

    // ═══════════════════════════════════════════════════════════════════════
    // BASIC FUNCTIONALITY TESTS
    // ═══════════════════════════════════════════════════════════════════════

    #[test]
    fun test_initialization() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, ADMIN);
        {
            let pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            
            // Verify initial pool state
            assert!(iconyield::get_total_staked(&pool) == 0, 0);
            assert!(iconyield::get_reward_rate(&pool) == 0, 1);
            assert!(iconyield::get_reward_balance(&pool) == 0, 2);
            
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_stake_basic() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            assert!(iconyield::get_staked_amount(&pool, USER1) == 1000, 0);
            assert!(iconyield::get_total_staked(&pool) == 1000, 1);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_stake_and_unstake() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            assert!(iconyield::get_staked_amount(&pool, USER1) == 1000, 0);
            
            clock::increment_for_testing(&mut clock_obj, 1000);
            
            iconyield::unstake(&mut pool, 500, &clock_obj, ts::ctx(&mut scenario));
            
            assert!(iconyield::get_staked_amount(&pool, USER1) == 500, 1);
            assert!(iconyield::get_total_staked(&pool) == 500, 2);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_complete_unstake() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            iconyield::unstake(&mut pool, 1000, &clock_obj, ts::ctx(&mut scenario));
            
            assert!(iconyield::get_staked_amount(&pool, USER1) == 0, 0);
            assert!(iconyield::get_total_staked(&pool) == 0, 1);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // REWARD MECHANISM TESTS
    // ═══════════════════════════════════════════════════════════════════════

    #[test]
    fun test_reward_accumulation() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        // Admin sets up reward rate
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let reward_coin = coin::mint_for_testing<SUI>(10000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward_coin, ts::ctx(&mut scenario));
            
            iconyield::set_reward_rate(&admin_cap, &mut pool, 10, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        // User stakes
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            // Wait 100 seconds
            clock::increment_for_testing(&mut clock_obj, 100000);
            
            let pending = iconyield::get_pending_rewards(&pool, USER1, 100);
            assert!(pending == 1000, 0); // 10 tokens/sec * 100 sec = 1000
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_claim_rewards() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        // Admin setup
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let reward_coin = coin::mint_for_testing<SUI>(10000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward_coin, ts::ctx(&mut scenario));
            
            iconyield::set_reward_rate(&admin_cap, &mut pool, 10, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        // User stakes and claims
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::increment_for_testing(&mut clock_obj, 100000);
            
            iconyield::claim_rewards(&mut pool, &clock_obj, ts::ctx(&mut scenario));
            
            // After claiming, pending should be 0
            let pending = iconyield::get_pending_rewards(&pool, USER1, 100);
            assert!(pending == 0, 0);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // MULTI-USER TESTS
    // ═══════════════════════════════════════════════════════════════════════

    #[test]
    fun test_multiple_stakers_equal_stakes() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        // Admin setup
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let reward_coin = coin::mint_for_testing<SUI>(20000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward_coin, ts::ctx(&mut scenario));
            iconyield::set_reward_rate(&admin_cap, &mut pool, 100, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        // User1 stakes
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // User2 stakes same amount
        ts::next_tx(&mut scenario, USER2);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // Check rewards after 100 seconds - should be split 50/50
        ts::next_tx(&mut scenario, USER1);
        {
            let pool = ts::take_shared<StakingPool>(&scenario);
            
            let user1_rewards = iconyield::get_pending_rewards(&pool, USER1, 100);
            let user2_rewards = iconyield::get_pending_rewards(&pool, USER2, 100);
            
            // Both should earn roughly 5000 (100 tokens/sec * 100 sec / 2 users)
            assert!(user1_rewards == 5000, 0);
            assert!(user2_rewards == 5000, 1);
            
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_multiple_stakers_different_stakes() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        // Admin setup
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let reward_coin = coin::mint_for_testing<SUI>(50000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward_coin, ts::ctx(&mut scenario));
            iconyield::set_reward_rate(&admin_cap, &mut pool, 100, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        // User1 stakes 3000
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(3000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // User2 stakes 1000
        ts::next_tx(&mut scenario, USER2);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // Check rewards - User1 should get 75%, User2 should get 25%
        ts::next_tx(&mut scenario, USER1);
        {
            let pool = ts::take_shared<StakingPool>(&scenario);
            
            let user1_rewards = iconyield::get_pending_rewards(&pool, USER1, 100);
            let user2_rewards = iconyield::get_pending_rewards(&pool, USER2, 100);
            
            // User1: 75% of 10000 = 7500
            // User2: 25% of 10000 = 2500
            assert!(user1_rewards == 7500, 0);
            assert!(user2_rewards == 2500, 1);
            
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_stake_multiple_times() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            // First stake
            let stake_coin1 = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin1, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_staked_amount(&pool, USER1) == 1000, 0);
            
            clock::increment_for_testing(&mut clock_obj, 1000);
            
            // Second stake
            let stake_coin2 = coin::mint_for_testing<SUI>(500, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin2, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_staked_amount(&pool, USER1) == 1500, 1);
            
            clock::increment_for_testing(&mut clock_obj, 1000);
            
            // Third stake
            let stake_coin3 = coin::mint_for_testing<SUI>(300, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin3, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_staked_amount(&pool, USER1) == 1800, 2);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // ADMIN FUNCTION TESTS
    // ═══════════════════════════════════════════════════════════════════════

    #[test]
    fun test_change_reward_rate() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            // Set initial rate
            iconyield::set_reward_rate(&admin_cap, &mut pool, 50, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_reward_rate(&pool) == 50, 0);
            
            clock::increment_for_testing(&mut clock_obj, 1000);
            
            // Change rate
            iconyield::set_reward_rate(&admin_cap, &mut pool, 100, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_reward_rate(&pool) == 100, 1);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_fund_rewards_multiple_times() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            
            let reward1 = coin::mint_for_testing<SUI>(5000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward1, ts::ctx(&mut scenario));
            assert!(iconyield::get_reward_balance(&pool) == 5000, 0);
            
            let reward2 = coin::mint_for_testing<SUI>(3000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward2, ts::ctx(&mut scenario));
            assert!(iconyield::get_reward_balance(&pool) == 8000, 1);
            
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // ERROR CONDITION TESTS
    // ═══════════════════════════════════════════════════════════════════════

    #[test]
    #[expected_failure(abort_code = 1)] // EInsufficientBalance from iconyield module
    fun test_unstake_more_than_staked() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            // Try to unstake more than staked
            iconyield::unstake(&mut pool, 1500, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 2)] // ENoStake from iconyield module
    fun test_unstake_without_staking() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            // Try to unstake without staking first
            iconyield::unstake(&mut pool, 100, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 2)] // ENoStake from iconyield module
    fun test_claim_without_staking() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            // Try to claim without staking first
            iconyield::claim_rewards(&mut pool, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 4)] // EZeroAmount from iconyield module
    fun test_stake_zero_amount() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(0, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 4)] // EZeroAmount from iconyield module
    fun test_unstake_zero_amount() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            iconyield::unstake(&mut pool, 0, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    #[expected_failure(abort_code = 3)] // EInvalidRewardRate from iconyield module
    fun test_set_invalid_reward_rate() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            // Try to set rate above max
            iconyield::set_reward_rate(&admin_cap, &mut pool, 20_000_000_000_000, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    // ═══════════════════════════════════════════════════════════════════════
    // EDGE CASE AND INTEGRATION TESTS
    // ═══════════════════════════════════════════════════════════════════════

    #[test]
    fun test_rewards_before_any_stake() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        // Admin sets reward rate before anyone stakes
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            iconyield::set_reward_rate(&admin_cap, &mut pool, 100, &clock_obj, ts::ctx(&mut scenario));
            
            // Time passes with no stakers
            clock::increment_for_testing(&mut clock_obj, 50000);
            
            // No rewards should accumulate
            assert!(iconyield::get_reward_rate(&pool) == 100, 0);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        // User stakes after reward rate was set
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let mut clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(1000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            // From this point onwards, rewards should accumulate
            clock::increment_for_testing(&mut clock_obj, 10000);
            
            let pending = iconyield::get_pending_rewards(&pool, USER1, 10);
            assert!(pending == 1000, 1); // 100 tokens/sec * 10 sec
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }

    #[test]
    fun test_full_lifecycle() {
        let mut scenario = ts::begin(ADMIN);
        
        {
            iconyield::init_for_testing(ts::ctx(&mut scenario));
        };
        
        // Setup
        ts::next_tx(&mut scenario, ADMIN);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let reward_coin = coin::mint_for_testing<SUI>(100000, ts::ctx(&mut scenario));
            iconyield::fund_rewards(&mut pool, reward_coin, ts::ctx(&mut scenario));
            iconyield::set_reward_rate(&admin_cap, &mut pool, 50, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_to_sender(&scenario, admin_cap);
            ts::return_shared(pool);
        };
        
        // User1 stakes
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(2000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // User2 stakes
        ts::next_tx(&mut scenario, USER2);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            let stake_coin = coin::mint_for_testing<SUI>(3000, ts::ctx(&mut scenario));
            iconyield::stake(&mut pool, stake_coin, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // User1 claims rewards
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            iconyield::claim_rewards(&mut pool, &clock_obj, ts::ctx(&mut scenario));
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // User1 partially unstakes
        ts::next_tx(&mut scenario, USER1);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            iconyield::unstake(&mut pool, 1000, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_staked_amount(&pool, USER1) == 1000, 0);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        // User2 fully unstakes and claims
        ts::next_tx(&mut scenario, USER2);
        {
            let mut pool = ts::take_shared<StakingPool>(&scenario);
            let clock_obj = clock::create_for_testing(ts::ctx(&mut scenario));
            
            iconyield::claim_rewards(&mut pool, &clock_obj, ts::ctx(&mut scenario));
            iconyield::unstake(&mut pool, 3000, &clock_obj, ts::ctx(&mut scenario));
            assert!(iconyield::get_staked_amount(&pool, USER2) == 0, 1);
            
            clock::destroy_for_testing(clock_obj);
            ts::return_shared(pool);
        };
        
        ts::end(scenario);
    }
}

