#!/bin/bash

# AWS Config を無効化するスクリプト

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo -e "${RED}警告: このスクリプトはAWS Configを無効化します${NC}"
echo -e "${YELLOW}AWS Configを無効化すると、設定変更の記録とコンプライアンス評価が停止します。${NC}\n"

# AWS CLIの確認
if ! command -v aws &> /dev/null; then
    echo -e "${RED}エラー: AWS CLIがインストールされていません${NC}"
    exit 1
fi

# AWS認証情報の確認
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}エラー: AWS認証情報が設定されていません${NC}"
    exit 1
fi

# 現在の設定を確認（全リージョン）
echo -e "${BLUE}現在のAWS Config設定を確認中（全リージョン）...${NC}\n"

# リージョン一覧を取得
REGIONS=$(aws ec2 describe-regions --query 'Regions[].RegionName' --output text 2>/dev/null || echo "ap-northeast-1")

TOTAL_RECORDERS=0
TOTAL_RULES=0
TOTAL_CHANNELS=0

for REGION in $REGIONS; do
    RECORDERS=$(aws configservice describe-configuration-recorders --region $REGION 2>/dev/null)
    if [ $? -eq 0 ] && [ -n "$RECORDERS" ]; then
        RECORDER_NAMES=$(echo "$RECORDERS" | grep "ConfigurationRecorderName" | sed 's/.*"ConfigurationRecorderName": "\([^"]*\)".*/\1/' || echo "")
        if [ -n "$RECORDER_NAMES" ]; then
            TOTAL_RECORDERS=$((TOTAL_RECORDERS + $(echo "$RECORDER_NAMES" | wc -l | tr -d ' ')))
        fi
    fi
    
    RULES=$(aws configservice describe-config-rules --region $REGION 2>/dev/null)
    if [ $? -eq 0 ] && [ -n "$RULES" ]; then
        RULE_COUNT=$(echo "$RULES" | grep -o "ConfigRuleName" | wc -l | tr -d ' ')
        TOTAL_RULES=$((TOTAL_RULES + RULE_COUNT))
    fi
    
    CHANNELS=$(aws configservice describe-delivery-channels --region $REGION 2>/dev/null)
    if [ $? -eq 0 ] && [ -n "$CHANNELS" ]; then
        CHANNEL_COUNT=$(echo "$CHANNELS" | grep -o "DeliveryChannelName" | wc -l | tr -d ' ')
        TOTAL_CHANNELS=$((TOTAL_CHANNELS + CHANNEL_COUNT))
    fi
done

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}現在の設定（全リージョン）${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

echo -e "${YELLOW}Configuration Recorder:${NC} $TOTAL_RECORDERS 個"
echo -e "${YELLOW}Config Rules:${NC} $TOTAL_RULES 件"
echo -e "${YELLOW}Delivery Channel:${NC} $TOTAL_CHANNELS 個"

if [ "$TOTAL_RECORDERS" -eq 0 ] && [ "$TOTAL_RULES" -eq 0 ] && [ "$TOTAL_CHANNELS" -eq 0 ]; then
    echo ""
    echo -e "${GREEN}すべてのリージョンで AWS Config は既に無効です${NC}"
    exit 0
fi

echo ""

# 確認
echo -e "${RED}この操作は以下の影響があります:${NC}"
echo "  - 設定変更の記録が停止します"
echo "  - コンプライアンス評価が停止します"
echo "  - 設定変更履歴が記録されなくなります"
echo ""
read -p "本当にAWS Configを無効化しますか？ (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "処理を中止しました。"
    exit 0
fi

echo ""
echo -e "${YELLOW}無効化処理を開始します...${NC}\n"

# ステップ1: Config Rules を削除（全リージョン）
if [ "$TOTAL_RULES" -gt 0 ]; then
    echo -e "${YELLOW}ステップ1: Config Rules を削除中（全リージョン）...${NC}"
    
    for REGION in $REGIONS; do
        RULES=$(aws configservice describe-config-rules --region $REGION 2>/dev/null)
        if [ $? -eq 0 ] && [ -n "$RULES" ]; then
            RULE_NAMES=$(echo "$RULES" | grep "ConfigRuleName" | sed 's/.*"ConfigRuleName": "\([^"]*\)".*/\1/')
            if [ -n "$RULE_NAMES" ]; then
                echo "  リージョン $REGION:"
                for RULE_NAME in $RULE_NAMES; do
                    echo "    ルール '$RULE_NAME' を削除中..."
                    if aws configservice delete-config-rule --config-rule-name "$RULE_NAME" --region $REGION 2>/dev/null; then
                        echo -e "      ${GREEN}✓ 削除完了${NC}"
                    else
                        echo -e "      ${RED}✗ 削除失敗${NC}"
                    fi
                done
            fi
        fi
    done
    echo ""
fi

# ステップ2: Configuration Recorder を停止（全リージョン）
if [ "$TOTAL_RECORDERS" -gt 0 ]; then
    echo -e "${YELLOW}ステップ2: Configuration Recorder を停止中（全リージョン）...${NC}"
    
    for REGION in $REGIONS; do
        RECORDERS=$(aws configservice describe-configuration-recorders --region $REGION 2>/dev/null)
        if [ $? -eq 0 ] && [ -n "$RECORDERS" ]; then
            RECORDER_NAMES=$(echo "$RECORDERS" | grep "ConfigurationRecorderName" | sed 's/.*"ConfigurationRecorderName": "\([^"]*\)".*/\1/')
            if [ -n "$RECORDER_NAMES" ]; then
                echo "  リージョン $REGION:"
                for RECORDER_NAME in $RECORDER_NAMES; do
                    echo "    Recorder '$RECORDER_NAME' を停止中..."
                    if aws configservice stop-configuration-recorder --configuration-recorder-name "$RECORDER_NAME" --region $REGION 2>/dev/null; then
                        echo -e "      ${GREEN}✓ 停止完了${NC}"
                    else
                        echo -e "      ${YELLOW}既に停止している可能性があります${NC}"
                    fi
                done
            fi
        fi
    done
    echo ""
fi

# ステップ3: Delivery Channel を削除（全リージョン）
if [ "$TOTAL_CHANNELS" -gt 0 ]; then
    echo -e "${YELLOW}ステップ3: Delivery Channel を削除中（全リージョン）...${NC}"
    
    for REGION in $REGIONS; do
        CHANNELS=$(aws configservice describe-delivery-channels --region $REGION 2>/dev/null)
        if [ $? -eq 0 ] && [ -n "$CHANNELS" ]; then
            CHANNEL_NAMES=$(echo "$CHANNELS" | grep "DeliveryChannelName" | sed 's/.*"DeliveryChannelName": "\([^"]*\)".*/\1/')
            if [ -n "$CHANNEL_NAMES" ]; then
                echo "  リージョン $REGION:"
                for CHANNEL_NAME in $CHANNEL_NAMES; do
                    echo "    Channel '$CHANNEL_NAME' を削除中..."
                    if aws configservice delete-delivery-channel --delivery-channel-name "$CHANNEL_NAME" --region $REGION 2>/dev/null; then
                        echo -e "      ${GREEN}✓ 削除完了${NC}"
                    else
                        echo -e "      ${RED}✗ 削除失敗${NC}"
                    fi
                done
            fi
        fi
    done
    echo ""
fi

# ステップ4: Configuration Recorder を削除（全リージョン）
if [ "$TOTAL_RECORDERS" -gt 0 ]; then
    echo -e "${YELLOW}ステップ4: Configuration Recorder を削除中（全リージョン）...${NC}"
    
    for REGION in $REGIONS; do
        RECORDERS=$(aws configservice describe-configuration-recorders --region $REGION 2>/dev/null)
        if [ $? -eq 0 ] && [ -n "$RECORDERS" ]; then
            RECORDER_NAMES=$(echo "$RECORDERS" | grep "ConfigurationRecorderName" | sed 's/.*"ConfigurationRecorderName": "\([^"]*\)".*/\1/')
            if [ -n "$RECORDER_NAMES" ]; then
                echo "  リージョン $REGION:"
                for RECORDER_NAME in $RECORDER_NAMES; do
                    echo "    Recorder '$RECORDER_NAME' を削除中..."
                    if aws configservice delete-configuration-recorder --configuration-recorder-name "$RECORDER_NAME" --region $REGION 2>/dev/null; then
                        echo -e "      ${GREEN}✓ 削除完了${NC}"
                    else
                        echo -e "      ${RED}✗ 削除失敗（先に停止が必要な場合があります）${NC}"
                    fi
                done
            fi
        fi
    done
    echo ""
fi

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${GREEN}=== 処理完了 ===${NC}"
echo ""
echo -e "${YELLOW}確認:${NC}"
echo "  ./scripts/check-aws-config.sh を実行して、AWS Configが無効化されたことを確認してください"

