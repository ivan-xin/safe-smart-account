#!/bin/bash

# Safe Wallet Direct Deployment Script for Hetu Chain
# This script uses Hardhat's native deployment, bypassing hardhat-deploy plugin

set -e

echo "=========================================="
echo "Safe Wallet Direct Deployment"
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

echo "Configuration:"
echo "  RPC URL: $NODE_URL"
echo "  Chain ID: ${CHAIN_ID:-auto-detect}"
echo ""

echo "Starting deployment..."
echo ""

# Run the direct deployment script
npx hardhat run scripts/deploy-safe.js --network custom

echo ""
echo "=========================================="
echo "Deployment process completed!"
echo "=========================================="
echo ""
echo "Run 'node get-addresses.js' to view all deployed addresses"
echo ""
