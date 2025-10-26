# IconYield - Synthetix-Style Staking Protocol on Sui

A staking protocol built on Sui blockchain, implementing the battle-tested Synthetix reward distribution model.

## 🌟 Features

- **Time-Based Rewards**: Earn rewards proportional to stake and duration
- **Flexible Staking**: Stake and unstake anytime without lock periods
- **Multi-User Support**: Fair reward distribution across all stakers
- **Synthetix Model**: Proven reward calculation mechanism
- **Gas Efficient**: Optimized for low transaction costs
- **Audited Logic**: Comprehensive test coverage

## 📊 How It Works

### Reward Calculation

The protocol uses an accumulated "reward per token" approach:

```
reward_per_token = accumulated_rewards / total_staked
user_rewards = user_stake × (current_rpt - user_rpt_snapshot)
```

**Key Benefits:**
- Constant-time reward updates (O(1))
- Fair distribution regardless of when users join
- Prevents gaming through early/late entry

### State Management

```
Global Pool State:
├── total_staked: Sum of all user stakes
├── reward_per_token_stored: Accumulated rewards/token
├── last_update_time: Last accounting checkpoint
├── reward_rate: Tokens distributed per second
├── reward_balance: Reserve for payouts
└── staked_balance: Total staked tokens

User State:
├── amount: Tokens staked
├── reward_per_token_paid: User's rpt snapshot
└── rewards: Unclaimed rewards
```

## 🚀 Quick Start

### Prerequisites

```bash
# Install Sui CLI
cargo install --locked --git https://github.com/MystenLabs/sui.git --branch mainnet sui

# Verify installation
sui --version
```

### Build & Test

```bash
cd IconYield

# Build the project
sui move build

# Run comprehensive test suite
sui move test

# Run with coverage
sui move test --coverage
```

### Deploy

```bash
# Use the automated setup script
chmod +x scripts/setup.sh
./scripts/setup.sh

# Or manually publish
sui client publish --gas-budget 100000000
```

## 📖 Usage Guide

### For Protocol Administrators

#### 1. Fund the Rewards Pool

```bash
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function fund_rewards \
  --args $POOL_ID $REWARD_COIN_ID \
  --gas-budget 10000000
```

#### 2. Set Reward Rate

```bash
# Set rate to 100 tokens per second
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function set_reward_rate \
  --args $ADMIN_CAP_ID $POOL_ID 100 $CLOCK_ID \
  --gas-budget 10000000
```

#### 3. Adjust Rate Dynamically

Change the reward rate anytime to control APY:
- Higher rate = Higher APY
- Lower rate = Lower APY (conserve rewards)
- Zero rate = Pause emissions

### For Stakers

#### 1. Stake Tokens

```bash
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function stake \
  --args $POOL_ID $COIN_ID $CLOCK_ID \
  --gas-budget 10000000
```

#### 2. Check Pending Rewards

```bash
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function get_pending_rewards \
  --args $POOL_ID $YOUR_ADDRESS $CURRENT_TIME \
  --gas-budget 10000000
```

#### 3. Claim Rewards

```bash
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function claim_rewards \
  --args $POOL_ID $CLOCK_ID \
  --gas-budget 10000000
```

#### 4. Unstake Tokens

```bash
# Partial unstake
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function unstake \
  --args $POOL_ID 500 $CLOCK_ID \
  --gas-budget 10000000

# Full unstake
sui client call \
  --package $PACKAGE_ID \
  --module iconyield \
  --function unstake \
  --args $POOL_ID $YOUR_FULL_STAKE $CLOCK_ID \
  --gas-budget 10000000
```

## 🧪 Test Suite

The protocol includes 20+ comprehensive tests covering:

### Basic Operations
- ✓ Initialization
- ✓ Staking
- ✓ Unstaking
- ✓ Claiming rewards
- ✓ Multiple stakes

### Reward Mechanics
- ✓ Reward accumulation
- ✓ Rate changes
- ✓ Multi-user distribution
- ✓ Proportional rewards
- ✓ Pre-stake rewards

### Edge Cases
- ✓ Zero-stake scenarios
- ✓ Overflow prevention
- ✓ Precision handling
- ✓ Concurrent operations

### Error Conditions
- ✓ Insufficient balance
- ✓ Invalid amounts
- ✓ Unauthorized access
- ✓ Rate limits

Run all tests:
```bash
sui move test
```

Expected output:
```
Test result: OK. Total tests: 20+; passed: 20+; failed: 0
```

## 🏗️ Architecture

### Module Structure

```
sources/
├── iconyield.move      # Main staking protocol
└── icon_token.move     # Custom token implementation

tests/
└── iconyield_tests.move # Comprehensive test suite

scripts/
└── setup.sh            # Deployment automation
```

### Key Functions

| Function                | Visibility | Description                    |
| ----------------------- | ---------- | ------------------------------ |
| `stake()`               | Public     | Deposit tokens to earn rewards |
| `unstake()`             | Public     | Withdraw staked tokens         |
| `claim_rewards()`       | Public     | Claim accumulated rewards      |
| `fund_rewards()`        | Public     | Add rewards to pool            |
| `set_reward_rate()`     | Admin      | Adjust emission rate           |
| `get_staked_amount()`   | View       | Check user's stake             |
| `get_pending_rewards()` | View       | Calculate claimable rewards    |
| `get_total_staked()`    | View       | Get pool TVL                   |

## 🔐 Security

### Invariants

The protocol maintains critical invariants:

1. **Conservation**: `total_staked = Σ(user_stakes)`
2. **Solvency**: `reward_balance ≥ Σ(claimable_rewards)`
3. **Monotonicity**: Rewards only increase over time
4. **Atomicity**: All state updates are transactional

### Access Control

- **Admin Operations**: Require `AdminCap` ownership
  - `set_reward_rate()`
  
- **User Operations**: No special permissions
  - `stake()`, `unstake()`, `claim_rewards()`

- **Public Operations**: Anyone can execute
  - `fund_rewards()`

### Safety Features

- ✓ Integer overflow prevention
- ✓ Division by zero checks
- ✓ Reentrancy protection (Move guarantees)
- ✓ State consistency validation
- ✓ Maximum rate limits

## 📊 Economics

### APY Calculation

```
APY = (reward_rate × seconds_per_year × 100) / total_staked

Example:
- Reward Rate: 100 tokens/sec
- Total Staked: 1,000,000 tokens
- Seconds/Year: 31,536,000

APY = (100 × 31,536,000 × 100) / 1,000,000 = 315,360%
```

### Optimal Parameters

| Network | Suggested Reward Rate | Target APY |
| ------- | --------------------- | ---------- |
| Testnet | 100 tokens/sec        | ~300%      |
| Mainnet | 1-10 tokens/sec       | 30-300%    |

Adjust based on:
- Treasury size
- Expected TVL
- Token economics
- Market conditions

## 🛠️ Development

### Project Structure

```
IconYield/
├── Move.toml              # Package manifest
├── sources/
│   ├── iconyield.move     # Protocol logic (500+ lines)
│   └── icon_token.move    # Token implementation
├── tests/
│   └── iconyield_tests.move # 20+ test cases
├── scripts/
│   └── setup.sh           # Deployment helper
└── README.md              # This file
```

### Adding Custom Tokens

To use your own token instead of SUI:

1. Update imports in `iconyield.move`:
```move
use your_package::your_token::YOUR_TOKEN;
```

2. Change struct fields:
```move
reward_balance: Balance<YOUR_TOKEN>,
staked_balance: Balance<YOUR_TOKEN>,
```

3. Update function signatures:
```move
public fun stake(
    pool: &mut StakingPool,
    stake_coin: Coin<YOUR_TOKEN>,  // Changed
    ...
)
```

### Extending Functionality

Common extensions:

**Lock Periods:**
```move
public struct UserStake has store {
    amount: u64,
    unlock_time: u64,  // Add this
    ...
}
```

**Multipliers:**
```move
public struct UserStake has store {
    amount: u64,
    boost_multiplier: u64,  // Add this
    ...
}
```

**Multi-Token Rewards:**
```move
public struct StakingPool has key {
    ...
    reward_balance_a: Balance<TOKEN_A>,
    reward_balance_b: Balance<TOKEN_B>,
}
```

## 📈 Monitoring

### Key Metrics

Track these on-chain:

```bash
# Total Value Locked
sui client call --function get_total_staked

# Reward Rate
sui client call --function get_reward_rate

# Available Rewards
sui client call --function get_reward_balance

# User Metrics
sui client call --function get_staked_amount
sui client call --function get_pending_rewards
```

### Events

Future enhancement: Add event emissions for off-chain tracking

```move
public struct StakeEvent has copy, drop {
    user: address,
    amount: u64,
    timestamp: u64,
}
```

## 🤝 Contributing

Contributions welcome! Areas for improvement:

- [ ] Add event emissions
- [ ] Implement emergency pause
- [ ] Add lock period options
- [ ] Multi-token reward support
- [ ] Governance integration
- [ ] Frontend SDK

## 📄 License

MIT License - see LICENSE file for details

## 🔗 Resources

- [Sui Documentation](https://docs.sui.io)
- [Synthetix Staking Rewards](https://github.com/Synthetixio/synthetix/blob/develop/contracts/StakingRewards.sol)
- [Move Language Book](https://move-language.github.io/move/)

## 💬 Support

- GitHub Issues: [Report bugs](https://github.com/yourusername/iconyield/issues)
- Discord: [Join community](https://discord.gg/sui)
- Twitter: [@IconYield](https://twitter.com/iconyield)

---

**Built with ❤️ for the Sui ecosystem**
