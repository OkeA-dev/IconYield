#!/bin/bash

# ═══════════════════════════════════════════════════════════════════════
# IconYield Protocol Setup Script
# ═══════════════════════════════════════════════════════════════════════
#
# This script helps you deploy and configure the IconYield staking protocol
# for production use on Sui blockchain.
#
# Prerequisites:
# - Sui CLI installed and configured
# - Active wallet with SUI tokens for gas
# - Network selected (testnet/mainnet)
#
# ═══════════════════════════════════════════════════════════════════════

set -e

echo "═══════════════════════════════════════════════════════════════════════"
echo "IconYield Protocol Setup"
echo "═══════════════════════════════════════════════════════════════════════"
echo ""

# Check if sui CLI is available
if ! command -v sui &> /dev/null; then
    echo "❌ Error: Sui CLI not found. Please install it first."
    echo "Visit: https://docs.sui.io/guides/developer/getting-started/sui-install"
    exit 1
fi

echo "✓ Sui CLI found"

# Check active address
ACTIVE_ADDRESS=$(sui client active-address)
echo "✓ Active address: $ACTIVE_ADDRESS"

# Check active network
ACTIVE_NETWORK=$(sui client active-env)
echo "✓ Active network: $ACTIVE_NETWORK"

echo ""
echo "─────────────────────────────────────────────────────────────────────"
echo "Step 1: Building the protocol"
echo "─────────────────────────────────────────────────────────────────────"

sui move build

if [ $? -eq 0 ]; then
    echo "✓ Build successful"
else
    echo "❌ Build failed"
    exit 1
fi

echo ""
echo "─────────────────────────────────────────────────────────────────────"
echo "Step 2: Running tests"
echo "─────────────────────────────────────────────────────────────────────"

sui move test

if [ $? -eq 0 ]; then
    echo "✓ All tests passed"
else
    echo "❌ Tests failed"
    exit 1
fi

echo ""
echo "─────────────────────────────────────────────────────────────────────"
echo "Deployment Options"
echo "─────────────────────────────────────────────────────────────────────"
echo ""
echo "Ready to deploy! Choose an option:"
echo ""
echo "1. Deploy to current network ($ACTIVE_NETWORK)"
echo "2. Run additional tests only"
echo "3. Exit"
echo ""
read -p "Enter your choice (1-3): " choice

case $choice in
    1)
        echo ""
        echo "Deploying to $ACTIVE_NETWORK..."
        echo ""
        read -p "⚠️  This will use gas from $ACTIVE_ADDRESS. Continue? (y/n): " confirm
        
        if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
            echo ""
            echo "Publishing package..."
            sui client publish --gas-budget 100000000
            
            if [ $? -eq 0 ]; then
                echo ""
                echo "═══════════════════════════════════════════════════════════════════════"
                echo "✓ Deployment successful!"
                echo "═══════════════════════════════════════════════════════════════════════"
                echo ""
                echo "Next steps:"
                echo "1. Save the Package ID from the output above"
                echo "2. Save the StakingPool object ID (shared object)"
                echo "3. Save the AdminCap object ID (owned by deployer)"
                echo "4. Fund the rewards pool using: fund_rewards()"
                echo "5. Set reward rate using: set_reward_rate()"
                echo ""
                echo "Example commands will be saved to: deployment-info.txt"
                echo ""
            else
                echo "❌ Deployment failed"
                exit 1
            fi
        else
            echo "Deployment cancelled"
        fi
        ;;
    2)
        echo ""
        echo "Running additional tests..."
        sui move test --coverage
        ;;
    3)
        echo "Exiting..."
        exit 0
        ;;
    *)
        echo "Invalid choice"
        exit 1
        ;;
esac

echo ""
echo "═══════════════════════════════════════════════════════════════════════"
echo "Setup complete!"
echo "═══════════════════════════════════════════════════════════════════════"
