#!/bin/bash

# Complete Safe Deployment + Safe L2 Proxy Creation Script for Hetu Chain
# This script:
# 1. Deploys all Safe contracts (if not already deployed)
# 2. Creates a new Safe proxy using SafeL2 singleton
# 3. Registers SafeL2 in the database
# 4. Provides configuration for Safe Web

set -e

echo "=========================================="
echo "Safe L2 Complete Deployment & Setup"
echo "=========================================="
echo ""

# Check if .env file exists
if [ ! -f .env ]; then
    echo "Error: .env file not found!"
    echo "Please create a .env file with your Hetu chain configuration."
    exit 1
fi

# Load environment variables
source .env

# Validate required variables
if [ -z "$NODE_URL" ]; then
    echo "Error: NODE_URL is not set in .env file"
    exit 1
fi

if [ -z "$PK" ] && [ -z "$MNEMONIC" ]; then
    echo "Error: Either PK or MNEMONIC must be set in .env file"
    exit 1
fi

RPC_URL="${NODE_URL}"
PRIVATE_KEY="${PK}"

echo "Configuration:"
echo "  RPC URL: $RPC_URL"
echo "  Chain ID: ${CHAIN_ID:-560000}"
echo ""

# Get deployer address
DEPLOYER_ADDRESS=$(cast wallet address $PRIVATE_KEY)
echo "Deployer address: $DEPLOYER_ADDRESS"

# Check balance
BALANCE=$(cast balance $DEPLOYER_ADDRESS --rpc-url $RPC_URL)
BALANCE_ETH=$(cast --from-wei $BALANCE)
echo "Balance: $BALANCE_ETH HETU"

if [ "$BALANCE" == "0" ]; then
  echo ""
  echo "❌ Error: Deployer has no balance"
  exit 1
fi

echo ""
echo "=========================================="
echo "Step 1: Deploy Safe Contracts"
echo "=========================================="
echo ""

# Check if contracts are already deployed
if [ -f "hetu-safe-addresses.json" ]; then
    echo "⚠️  Contracts already deployed (hetu-safe-addresses.json exists)"
    echo ""
    read -p "Do you want to redeploy all contracts? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo "Redeploying contracts..."
        npx hardhat run scripts/deploy-safe.js --network custom
    else
        echo "Skipping contract deployment..."
    fi
else
    echo "Deploying Safe contracts..."
    npx hardhat run scripts/deploy-safe.js --network custom
fi

echo ""
echo "✅ Contracts deployed"
echo ""

# Load deployed addresses
if [ ! -f "hetu-safe-addresses.json" ]; then
    echo "❌ Error: hetu-safe-addresses.json not found"
    echo "Contract deployment may have failed"
    exit 1
fi

SAFE_L2_ADDRESS=$(node -e "console.log(require('./hetu-safe-addresses.json').SafeL2)")
PROXY_FACTORY=$(node -e "console.log(require('./hetu-safe-addresses.json').SafeProxyFactory)")

echo "SafeL2 Singleton: $SAFE_L2_ADDRESS"
echo "ProxyFactory: $PROXY_FACTORY"

echo ""
echo "=========================================="
echo "Step 2: Register SafeL2 in Database"
echo "=========================================="
echo ""

# Register SafeL2 in transaction service database
docker exec -i safe-postgres psql -U postgres -d safe_transaction_db <<EOF
-- Add SafeL2 as a valid master copy
INSERT INTO history_safemastercopy (address, initial_block_number, tx_block_number, version, deployer, l2)
VALUES ('$SAFE_L2_ADDRESS', 0, 0, '1.4.1', '0x0000000000000000000000000000000000000000', true)
ON CONFLICT (address) DO UPDATE SET l2 = true, version = '1.4.1';

SELECT '✅ SafeL2 registered' as status;
EOF

echo ""
echo "=========================================="
echo "Step 3: Create Safe Proxy with SafeL2"
echo "=========================================="
echo ""

# Generate random salt
SALT=$(openssl rand -hex 32)
echo "Random salt: 0x$SALT"
echo ""

# Encode setup() parameters
# setup(address[] _owners, uint256 _threshold, address to, bytes data, 
#       address fallbackHandler, address paymentToken, uint256 payment, address paymentReceiver)
echo "Creating Safe with:"
echo "  Owner: $DEPLOYER_ADDRESS"
echo "  Threshold: 1"
echo ""

# Create Safe proxy
echo "🚀 Creating Safe proxy..."
TX_HASH=$(cast send $PROXY_FACTORY \
  "createProxyWithNonce(address,bytes,uint256)" \
  $SAFE_L2_ADDRESS \
  "0x" \
  0x$SALT \
  --private-key $PRIVATE_KEY \
  --rpc-url $RPC_URL \
  --json | jq -r '.transactionHash')

echo "Transaction hash: $TX_HASH"
echo "Waiting for confirmation..."

# Wait for transaction
cast receipt $TX_HASH --rpc-url $RPC_URL > /dev/null

# Get Safe address from ProxyCreation event
SAFE_ADDRESS=$(cast logs \
  --rpc-url $RPC_URL \
  --from-block latest \
  --to-block latest \
  --address $PROXY_FACTORY \
  "ProxyCreation(address,address)" | jq -r '.[0].topics[1]' | cast parse-bytes32-address)

echo ""
echo "=========================================="
echo "✅ Safe L2 Created Successfully!"
echo "=========================================="
echo ""
echo "Safe Address: $SAFE_ADDRESS"
echo "Master Copy: $SAFE_L2_ADDRESS (SafeL2)"
echo "Owner: $DEPLOYER_ADDRESS"
echo "Threshold: 1"
echo ""
echo "Transaction: $TX_HASH"
echo ""

# Now setup the Safe with proper initialization
echo "=========================================="
echo "Step 4: Initialize Safe"
echo "=========================================="
echo ""

# Encode setup call
SETUP_DATA=$(cast abi-encode "setup(address[],uint256,address,bytes,address,address,uint256,address)" \
  "[$DEPLOYER_ADDRESS]" \
  "1" \
  "0x0000000000000000000000000000000000000000" \
  "0x" \
  "0x0000000000000000000000000000000000000000" \
  "0x0000000000000000000000000000000000000000" \
  "0" \
  "0x0000000000000000000000000000000000000000")

echo "Calling setup() on Safe..."
SETUP_TX=$(cast send $SAFE_ADDRESS \
  $SETUP_DATA \
  --private-key $PRIVATE_KEY \
  --rpc-url $RPC_URL \
  --json | jq -r '.transactionHash')

echo "Setup transaction: $SETUP_TX"

# Wait for confirmation
cast receipt $SETUP_TX --rpc-url $RPC_URL > /dev/null

echo ""
echo "✅ Safe initialized"

# Verify Safe is set up
OWNERS=$(cast call $SAFE_ADDRESS "getOwners()(address[])" --rpc-url $RPC_URL)
THRESHOLD=$(cast call $SAFE_ADDRESS "getThreshold()(uint256)" --rpc-url $RPC_URL)

echo ""
echo "Verification:"
echo "  Owners: $OWNERS"
echo "  Threshold: $THRESHOLD"

echo ""
echo "=========================================="
echo "Step 5: Verify in Transaction Service"
echo "=========================================="
echo ""

# Wait a bit for indexing
echo "Waiting 5 seconds for indexing..."
sleep 5

# Check Safe in transaction service
echo "Checking Safe in Transaction Service..."
curl -s http://localhost:8000/api/v1/safes/$SAFE_ADDRESS/ | jq '.' || echo "⚠️  Safe not yet indexed (this is normal, it will be indexed shortly)"

echo ""
echo "=========================================="
echo "🎉 All Done!"
echo "=========================================="
echo ""
echo "Your new Safe (using SafeL2) is ready!"
echo ""
echo "Safe Address: $SAFE_ADDRESS"
echo "Master Copy: $SAFE_L2_ADDRESS (SafeL2 ✅)"
echo ""
echo "Next Steps:"
echo "==========="
echo ""
echo "1. Verify Safe singleton type:"
echo "   cd ../safe-deploy-guide/scripts"
echo "   ./verify-safe-singleton.sh $SAFE_ADDRESS"
echo ""
echo "2. Update Safe Web configuration:"
echo "   Edit: safe-wallet-web/apps/web/src/hooks/coreSDK/safeCoreSDK.ts"
echo "   Update safeSingletonAddress to: $SAFE_L2_ADDRESS"
echo ""
echo "3. Test transaction creation in Safe Web:"
echo "   - Open Safe: $SAFE_ADDRESS"
echo "   - Create a test transaction"
echo "   - Execute it"
echo "   - Verify ethereum_tx_id is updated in database"
echo ""
echo "4. Check database after transaction:"
echo "   docker exec -i safe-postgres psql -U postgres -d safe_transaction_db <<EOF"
echo "   SELECT safe_tx_hash, ethereum_tx_id, failed, nonce"
echo "   FROM history_multisigtransaction"
echo "   WHERE safe = '$SAFE_ADDRESS'"
echo "   ORDER BY nonce DESC;"
echo "   EOF"
echo ""
echo "The ethereum_tx_id should be populated (not NULL) ✅"
echo ""
echo "=========================================="
echo ""

# Save configuration
cat > safe-l2-config.txt <<EOF
Safe L2 Configuration
====================

Safe Address: $SAFE_ADDRESS
SafeL2 Singleton: $SAFE_L2_ADDRESS
ProxyFactory: $PROXY_FACTORY
Owner: $DEPLOYER_ADDRESS
Threshold: 1

Deployment TX: $TX_HASH
Setup TX: $SETUP_TX

Safe Web Configuration (safeCoreSDK.ts):
'560000': {
  safeSingletonAddress: '$SAFE_L2_ADDRESS',
  safeProxyFactoryAddress: '$PROXY_FACTORY',
  // ... other addresses from hetu-safe-addresses.json
}
EOF

echo "Configuration saved to: safe-l2-config.txt"
echo ""
