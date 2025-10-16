#!/bin/bash

# Safe Wallet 完整部署流程
# 按正确顺序执行所有部署步骤

set -e

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

print_step() {
    echo ""
    echo "=========================================="
    echo -e "${BLUE}$1${NC}"
    echo "=========================================="
    echo ""
}

# 工作目录
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
DEPLOYMENT_DIR="$SCRIPT_DIR"
SAFE_DEPLOY_GUIDE_DIR="$SCRIPT_DIR/../safe-deploy-guide/scripts"

echo "=========================================="
echo "  Safe Wallet 完整部署流程"
echo "=========================================="
echo ""

# ============================================
# 环境检测和警告
# ============================================
print_warning "正在检测部署环境..."
echo ""

# 检测是否为生产环境
IS_PRODUCTION=false

# 检查 .env 文件中的配置
if [ -f .env ]; then
    # 检查是否包含主网配置
    if grep -q "mainnet\|MAINNET" .env 2>/dev/null || \
       grep -q "infura.io/v3" .env 2>/dev/null || \
       grep -q "CHAIN_ID=1\|CHAIN_ID=137\|CHAIN_ID=10\|CHAIN_ID=42161" .env 2>/dev/null; then
        IS_PRODUCTION=true
    fi
    
    # 检查是否有明文私钥（生产环境禁止）
    if grep -q "^PK=0x" .env 2>/dev/null && [ "$IS_PRODUCTION" = true ]; then
        echo ""
        print_error "============================================"
        print_error "  ⚠️  检测到生产环境配置问题！"
        print_error "============================================"
        echo ""
        print_error "发现问题："
        echo "  1. 检测到主网配置"
        echo "  2. 使用明文私钥（PK=0x...）"
        echo ""
        print_error "生产环境绝对禁止使用明文私钥！"
        echo ""
        echo "生产环境必须使用："
        echo "  ✅ 硬件钱包 (Ledger/Trezor)"
        echo "  ✅ HSM (Hardware Security Module)"
        echo "  ✅ AWS KMS / Azure Key Vault"
        echo ""
        print_error "部署已终止，请修改配置后重试"
        echo ""
        echo "详细说明: safe-deploy-final-guide/PRODUCTION-DEPLOYMENT-GUIDE.md"
        exit 1
    fi
fi

# 如果是生产环境，显示特殊警告
if [ "$IS_PRODUCTION" = true ]; then
    echo ""
    echo "╔════════════════════════════════════════════════════════════╗"
    echo "║                                                            ║"
    echo "║              ⚠️  ⚠️  ⚠️  警告  ⚠️  ⚠️  ⚠️                 ║"
    echo "║                                                            ║"
    echo "║            检测到这可能是 生产环境 部署！                  ║"
    echo "║                                                            ║"
    echo "╚════════════════════════════════════════════════════════════╝"
    echo ""
    print_error "本脚本主要为 测试环境 设计，不推荐直接用于生产环境！"
    echo ""
    echo "生产环境部署的关键差异："
    echo ""
    echo "  ❌ 本脚本的限制："
    echo "     - 使用本地 Docker（不适合生产）"
    echo "     - 缺少高可用配置"
    echo "     - 缺少监控和告警"
    echo "     - 缺少备份策略"
    echo "     - 缺少安全加固"
    echo ""
    echo "  ✅ 生产环境需要："
    echo "     - 硬件钱包/HSM 管理私钥"
    echo "     - 生产级服务器/云服务"
    echo "     - 高可用数据库集群"
    echo "     - 负载均衡 + CDN"
    echo "     - 完整监控告警系统"
    echo "     - 自动备份和恢复"
    echo "     - 安全审计和加固"
    echo "     - 7x24 应急响应"
    echo ""
    echo "  📚 必读文档："
    echo "     - safe-deploy-final-guide/PRODUCTION-DEPLOYMENT-GUIDE.md"
    echo "     - safe-deploy-final-guide/TESTNET-VS-PRODUCTION.md"
    echo ""
    echo "  💰 预计成本："
    echo "     - 首次部署: \$11,850 - \$56,800"
    echo "     - 月度运维: \$1,350 - \$4,800"
    echo ""
    print_warning "强烈建议："
    echo "  1. 先阅读生产部署文档"
    echo "  2. 聘请专业安全审计"
    echo "  3. 准备专业运维团队"
    echo "  4. 使用生产级基础设施"
    echo ""
    
    read -p "你确定要继续使用此脚本部署到生产环境吗？(输入 'I UNDERSTAND THE RISKS' 继续): " prod_confirm
    if [ "$prod_confirm" != "I UNDERSTAND THE RISKS" ]; then
        echo ""
        print_info "部署已取消，这是明智的选择！"
        echo ""
        echo "建议："
        echo "  1. 先在测试网完整验证"
        echo "  2. 阅读生产部署文档"
        echo "  3. 准备生产级基础设施"
        echo "  4. 寻求专业帮助"
        exit 0
    fi
    
    echo ""
    print_warning "你已选择继续，请确保："
    echo "  ✅ 已阅读生产部署文档"
    echo "  ✅ 已准备硬件钱包/HSM"
    echo "  ✅ 已进行安全审计"
    echo "  ✅ 已准备应急预案"
    echo ""
    read -p "按 Enter 继续..."
fi

# 显示部署步骤
echo ""
print_info "本脚本将按以下顺序执行部署："
echo "  1. 部署 Safe 合约"
echo "  2. 启动后端服务（Transaction Service 等）"
echo "  3. 添加链配置到 Config Service"
echo "  4. 更新合约地址并注册 SafeL2"
echo "  5. 验证部署"
echo ""

if [ "$IS_PRODUCTION" != true ]; then
    read -p "是否继续？(y/n): " continue_deploy
    if [ "$continue_deploy" != "y" ] && [ "$continue_deploy" != "Y" ]; then
        echo "部署已取消"
        exit 0
    fi
fi

# ============================================
# 步骤 1: 部署合约
# ============================================
print_step "步骤 1/5: 部署 Safe 合约"

if [ ! -f "$DEPLOYMENT_DIR/deploy-production.sh" ]; then
    print_error "找不到 deploy-production.sh"
    exit 1
fi

cd "$DEPLOYMENT_DIR"
./deploy-production.sh

DEPLOY_EXIT_CODE=$?
if [ $DEPLOY_EXIT_CODE -ne 0 ]; then
    print_error "合约部署失败"
    exit 1
fi

print_success "合约部署完成"

# 检查部署地址文件
ADDRESSES_FILE="$DEPLOYMENT_DIR/hetu-safe-addresses.json"
if [ ! -f "$ADDRESSES_FILE" ]; then
    print_error "未找到部署地址文件: $ADDRESSES_FILE"
    exit 1
fi

# 显示所有部署的合约地址
echo ""
print_info "运行 get-addresses.js 显示部署摘要..."
echo ""
node get-addresses.js
echo ""

# 提取关键地址
SAFEL2_ADDRESS=$(node -p "try { require('$ADDRESSES_FILE').SafeL2 } catch(e) { '' }")
PROXY_FACTORY=$(node -p "try { require('$ADDRESSES_FILE').SafeProxyFactory } catch(e) { '' }")

if [ -z "$SAFEL2_ADDRESS" ] || [ "$SAFEL2_ADDRESS" = "undefined" ]; then
    print_error "SafeL2 地址未找到"
    exit 1
fi

print_info "SafeL2: $SAFEL2_ADDRESS"
print_info "ProxyFactory: $PROXY_FACTORY"

# 等待用户确认
echo ""
print_warning "请确认部署的合约地址正确"
read -p "按 Enter 继续..."

# ============================================
# 步骤 2: 启动后端服务
# ============================================
print_step "步骤 2/5: 启动后端服务"

if [ ! -d "$SAFE_DEPLOY_GUIDE_DIR" ]; then
    print_error "找不到 safe-deploy-guide/scripts 目录"
    exit 1
fi

cd "$SAFE_DEPLOY_GUIDE_DIR"

# 检查服务是否已经在运行
if docker ps | grep -q "safe-transaction-service"; then
    print_warning "服务已经在运行"
    read -p "是否重启服务？(y/n): " restart_services
    if [ "$restart_services" = "y" ] || [ "$restart_services" = "Y" ]; then
        print_info "重启服务..."
        ./restart-safe-services.sh || true
    fi
else
    print_info "启动服务..."
    ./start-safe-services.sh
fi

# 等待服务启动
print_info "等待服务启动（30秒）..."
sleep 30

# 验证服务
print_info "验证服务状态..."
if curl -s http://localhost:8000/api/v1/about/ > /dev/null 2>&1; then
    print_success "Transaction Service 运行正常"
else
    print_error "Transaction Service 未响应"
    exit 1
fi

if curl -s http://localhost:8001/api/ > /dev/null 2>&1; then
    print_success "Config Service 运行正常"
else
    print_error "Config Service 未响应"
    exit 1
fi

# ============================================
# 步骤 3: 添加链配置
# ============================================
print_step "步骤 3/5: 添加链配置"

# 检查链配置是否已存在
CHAIN_EXISTS=$(curl -s http://localhost:8001/api/v1/chains/560000/ 2>&1)
if echo "$CHAIN_EXISTS" | grep -q "chainId"; then
    print_warning "Hetu 链配置已存在"
    read -p "是否重新添加？(y/n): " readd_chain
    if [ "$readd_chain" = "y" ] || [ "$readd_chain" = "Y" ]; then
        ./add-hetu-chain.sh
    fi
else
    print_info "添加 Hetu 链配置..."
    ./add-hetu-chain.sh
fi

# 验证链配置
CHAIN_CONFIG=$(curl -s http://localhost:8001/api/v1/chains/560000/)
if echo "$CHAIN_CONFIG" | grep -q "chainId"; then
    print_success "链配置添加成功"
else
    print_error "链配置添加失败"
    exit 1
fi

# ============================================
# 步骤 4: 更新合约地址
# ============================================
print_step "步骤 4/5: 更新合约地址并注册 SafeL2"

print_warning "需要更新 update-contract-addresses.sh 中的合约地址"
echo ""
echo "当前部署的合约地址："
cat "$ADDRESSES_FILE" | jq '.'
echo ""

print_info "请编辑 update-contract-addresses.sh，替换以下变量："
echo "  - SAFE_SINGLETON"
echo "  - SAFE_L2"
echo "  - SAFE_PROXY_FACTORY"
echo "  - 等其他合约地址"
echo ""

read -p "是否现在编辑脚本？(y/n): " edit_script
if [ "$edit_script" = "y" ] || [ "$edit_script" = "Y" ]; then
    ${EDITOR:-vim} ./update-contract-addresses.sh
fi

echo ""
read -p "确认已更新脚本中的合约地址，按 Enter 继续..."

print_info "运行 update-contract-addresses.sh..."
./update-contract-addresses.sh

UPDATE_EXIT_CODE=$?
if [ $UPDATE_EXIT_CODE -ne 0 ]; then
    print_error "更新合约地址失败"
    exit 1
fi

print_success "合约地址更新完成"

# ============================================
# 步骤 4.5: 提醒更新 Safe Web 配置
# ============================================
echo ""
print_warning "⚠️  重要：需要更新 Safe Wallet Web 配置！"
echo ""
print_info "请执行以下步骤更新 Safe Web："
echo ""
echo "1. 编辑 SDK 配置文件："
echo "   文件: safe-wallet-web/apps/web/src/hooks/coreSDK/safeCoreSDK.ts"
echo ""
echo "2. 在 contractNetworks 中添加或更新链 560000 的配置："
echo "   contractNetworks: {"
echo "     [560000]: {"
echo "       safeSingletonAddress: '$SAFEL2_ADDRESS',  // ⚠️ 使用 SafeL2"
echo "       safeProxyFactoryAddress: '$PROXY_FACTORY',"
echo "       multiSendAddress: '从 hetu-safe-addresses.json 复制',"
echo "       multiSendCallOnlyAddress: '从 hetu-safe-addresses.json 复制',"
echo "       fallbackHandlerAddress: '从 hetu-safe-addresses.json 复制',"
echo "       signMessageLibAddress: '从 hetu-safe-addresses.json 复制',"
echo "       createCallAddress: '从 hetu-safe-addresses.json 复制',"
echo "       simulateTxAccessorAddress: '从 hetu-safe-addresses.json 复制',"
echo "       safeSingletonL2Address: '$SAFEL2_ADDRESS',  // 与 safeSingletonAddress 相同"
echo "     }"
echo "   }"
echo ""
echo "3. （推荐）修复交易 Indexing 自动刷新问题："
echo "   文件: safe-wallet-web/apps/web/src/components/transactions/TxDetails/index.tsx"
echo "   修改 shouldPoll 逻辑以支持所有非最终状态的轮询"
echo "   详见: safe-deploy-final-guide/safe-web/REQUIRED-CHANGES.md"
echo ""
echo "4. 重启 Safe Web："
echo "   cd safe-deploy-guide/scripts"
echo "   ./restart-safe-web-clean.sh"
echo ""

read -p "是否查看完整的 Safe Web 配置指南？(y/n): " view_guide
if [ "$view_guide" = "y" ] || [ "$view_guide" = "Y" ]; then
    GUIDE_FILE="$SCRIPT_DIR/../safe-deploy-final-guide/safe-web/REQUIRED-CHANGES.md"
    if [ -f "$GUIDE_FILE" ]; then
        less "$GUIDE_FILE"
    else
        print_warning "配置指南文件未找到: $GUIDE_FILE"
        echo "请手动查看 safe-deploy-final-guide/safe-web/REQUIRED-CHANGES.md"
    fi
fi

echo ""
read -p "确认已了解 Safe Web 配置要求，按 Enter 继续..."

# 验证 SafeL2 注册
print_info "验证 SafeL2 注册..."
SAFEL2_HEX=$(echo $SAFEL2_ADDRESS | sed 's/0x//g' | tr '[:upper:]' '[:lower:]')
REGISTERED=$(docker exec safe-postgres psql -U postgres -d safe_transaction_db -t -c "
SELECT encode(address, 'hex'), l2 
FROM history_safemastercopy 
WHERE encode(address, 'hex') = '$SAFEL2_HEX';
" 2>&1)

if echo "$REGISTERED" | grep -q "$SAFEL2_HEX"; then
    if echo "$REGISTERED" | grep -q "t"; then
        print_success "SafeL2 已正确注册 (l2=true)"
    else
        print_warning "SafeL2 已注册但 l2=false"
    fi
else
    print_error "SafeL2 未注册"
    echo "尝试手动注册..."
    
    docker exec safe-postgres psql -U postgres -d safe_transaction_db -c "
    INSERT INTO history_safemastercopy (address, initial_block_number, tx_block_number, l2)
    VALUES (decode('$SAFEL2_HEX', 'hex'), 0, 0, true)
    ON CONFLICT (address) DO UPDATE SET l2 = true;
    "
    
    if [ $? -eq 0 ]; then
        print_success "手动注册成功"
    else
        print_error "手动注册失败"
        exit 1
    fi
fi

# ============================================
# 步骤 5: 验证部署
# ============================================
print_step "步骤 5/5: 验证部署"

echo "运行部署验证脚本..."
cd "$DEPLOYMENT_DIR"

if [ -f "./verify-deployment.sh" ]; then
    ./verify-deployment.sh
else
    print_warning "verify-deployment.sh 未找到，跳过自动验证"
fi

# ============================================
# 完成
# ============================================
echo ""
echo "=========================================="
print_success "部署流程完成！🎉"
echo "=========================================="
echo ""

print_warning "⚠️  部署完成，但还需要配置 Safe Wallet Web！"
echo ""
print_info "必须执行的后续步骤："
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "1️⃣  更新 Safe Web SDK 配置 (必须)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "   文件: safe-wallet-web/apps/web/src/hooks/coreSDK/safeCoreSDK.ts"
echo ""
echo "   更新 contractNetworks[560000] 配置："
echo "   - safeSingletonAddress: $SAFEL2_ADDRESS  ⚠️ 使用 SafeL2！"
echo "   - safeProxyFactoryAddress: $PROXY_FACTORY"
echo "   - 其他合约地址: 参考 hetu-safe-addresses.json"
echo ""
echo "   详细说明: safe-deploy-final-guide/safe-web/REQUIRED-CHANGES.md"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "2️⃣  修复前端 Indexing 问题 (强烈推荐)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "   文件: safe-wallet-web/apps/web/src/components/transactions/TxDetails/index.tsx"
echo ""
echo "   修改 shouldPoll 逻辑，添加对所有非最终状态的轮询支持"
echo "   效果: 交易执行后 15-30秒 自动显示 SUCCESS（无需手动刷新）"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "3️⃣  重启 Safe Web"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "   cd safe-deploy-guide/scripts"
echo "   ./restart-safe-web-clean.sh"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "4️⃣  测试验证"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "   a) 在 Safe Web 中创建新 Safe"
echo "      URL: http://localhost:3000/new-safe/create"
echo ""
echo "   b) 验证 Safe 使用 SafeL2："
echo "      cd safe-deployment"
echo "      ../safe-deploy-guide/scripts/verify-new-safe.sh <SAFE_ADDRESS>"
echo ""
echo "   c) 执行测试交易并验证自动刷新"
echo "      - 创建并执行一笔转账"
echo "      - 观察是否在 15-30秒 内自动显示 SUCCESS"
echo "      - 如果一直显示 Indexing，说明前端修复未生效"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

print_info "部署摘要："
echo "  SafeL2: $SAFEL2_ADDRESS"
echo "  Safe (L1): $(node -p "require('$ADDRESSES_FILE').Safe")"
echo "  ProxyFactory: $PROXY_FACTORY"
echo "  Transaction Service: http://localhost:8000"
echo "  Config Service: http://localhost:8001"
echo "  Client Gateway: http://localhost:3001"
echo "  Safe Web: http://localhost:3000 (需要配置并重启)"
echo ""

print_info "重要文档："
echo "  完整配置指南: safe-deploy-final-guide/safe-web/REQUIRED-CHANGES.md"
echo "  部署文档目录: safe-deploy-final-guide/safe-deploy-docs/"
echo "  验证脚本目录: safe-deploy-final-guide/verify-scripts/"
echo ""

print_warning "⚠️  在配置完 Safe Web 之前，系统尚未完全就绪！"
print_info "请按照上述步骤完成 Safe Web 配置后再使用系统"
echo ""
