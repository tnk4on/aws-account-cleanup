#!/bin/bash

# AWS Config の設定とコストを確認するスクリプト

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== AWS Config 設定確認 ===${NC}\n"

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

# Configuration Recorder の確認（全リージョン）
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}Configuration Recorder の状態（全リージョン）${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

# リージョン一覧を取得
REGIONS=$(aws ec2 describe-regions --query 'Regions[].RegionName' --output text 2>/dev/null || echo "ap-northeast-1")
TOTAL_RECORDERS=0
ACTIVE_RECORDERS=0

for REGION in $REGIONS; do
    RECORDERS=$(aws configservice describe-configuration-recorders --region $REGION 2>/dev/null)
    if [ $? -eq 0 ] && [ -n "$RECORDERS" ]; then
        RECORDER_COUNT=$(echo "$RECORDERS" | grep -o "ConfigurationRecorderName" 2>/dev/null | wc -l | tr -d ' ')
        if [ -z "$RECORDER_COUNT" ]; then
            RECORDER_COUNT=0
        fi
        if [ "$RECORDER_COUNT" -gt 0 ] 2>/dev/null; then
            TOTAL_RECORDERS=$((TOTAL_RECORDERS + RECORDER_COUNT))
            echo -e "${YELLOW}リージョン $REGION:${NC} ${GREEN}有効 (Recorder数: $RECORDER_COUNT)${NC}"
            
            # Recorder の状態を確認
            RECORDER_STATUS=$(aws configservice describe-configuration-recorder-status --region $REGION 2>/dev/null)
            if [ $? -eq 0 ] && [ -n "$RECORDER_STATUS" ]; then
                RECORDING=$(echo "$RECORDER_STATUS" | grep -o '"recording": true' 2>/dev/null | wc -l | tr -d ' ')
                if [ "$RECORDING" -gt 0 ] 2>/dev/null; then
                    ACTIVE_RECORDERS=$((ACTIVE_RECORDERS + 1))
                    echo "  → 記録中"
                else
                    echo "  → 停止中"
                fi
            fi
        fi
    fi
done

if [ "$TOTAL_RECORDERS" -eq 0 ]; then
    echo -e "${GREEN}すべてのリージョンで AWS Config は無効です${NC}"
else
    echo ""
    echo -e "${YELLOW}合計: $TOTAL_RECORDERS 個の Configuration Recorder が見つかりました${NC}"
    if [ "$ACTIVE_RECORDERS" -gt 0 ]; then
        echo -e "${RED}警告: $ACTIVE_RECORDERS 個の Recorder が記録中です（課金の原因）${NC}"
    fi
fi

echo ""

# Config Rules の確認（全リージョン）
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}Config Rules（全リージョン）${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

TOTAL_RULES=0
for REGION in $REGIONS; do
    RULES=$(aws configservice describe-config-rules --region $REGION 2>/dev/null)
    if [ $? -eq 0 ] && [ -n "$RULES" ]; then
        RULE_COUNT=$(echo "$RULES" | grep -o "ConfigRuleName" 2>/dev/null | wc -l | tr -d ' ')
        if [ -z "$RULE_COUNT" ]; then
            RULE_COUNT=0
        fi
        if [ "$RULE_COUNT" -gt 0 ] 2>/dev/null; then
            TOTAL_RULES=$((TOTAL_RULES + RULE_COUNT))
            echo -e "${YELLOW}リージョン $REGION:${NC} $RULE_COUNT 件のルール"
        fi
    fi
done

if [ "$TOTAL_RULES" -eq 0 ]; then
    echo -e "${GREEN}すべてのリージョンで設定されているルールはありません${NC}"
else
    echo -e "${YELLOW}合計: $TOTAL_RULES 件のルールが見つかりました${NC}"
fi

echo ""

# Delivery Channel の確認（全リージョン）
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}Delivery Channel（全リージョン）${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

TOTAL_CHANNELS=0
for REGION in $REGIONS; do
    CHANNELS=$(aws configservice describe-delivery-channels --region $REGION 2>/dev/null)
    if [ $? -eq 0 ] && [ -n "$CHANNELS" ]; then
        CHANNEL_COUNT=$(echo "$CHANNELS" | grep -o "DeliveryChannelName" 2>/dev/null | wc -l | tr -d ' ')
        if [ -z "$CHANNEL_COUNT" ]; then
            CHANNEL_COUNT=0
        fi
        if [ "$CHANNEL_COUNT" -gt 0 ] 2>/dev/null; then
            TOTAL_CHANNELS=$((TOTAL_CHANNELS + CHANNEL_COUNT))
            echo -e "${YELLOW}リージョン $REGION:${NC} $CHANNEL_COUNT 個のChannel"
            # S3バケット名を表示
            S3_BUCKET=$(echo "$CHANNELS" | grep -o '"s3BucketName": "[^"]*"' | sed 's/.*"s3BucketName": "\([^"]*\)".*/\1/' | head -1)
            if [ -n "$S3_BUCKET" ]; then
                echo "  → S3バケット: $S3_BUCKET"
            fi
        fi
    fi
done

if [ "$TOTAL_CHANNELS" -eq 0 ]; then
    echo -e "${GREEN}すべてのリージョンで設定されているDelivery Channelはありません${NC}"
else
    echo -e "${YELLOW}合計: $TOTAL_CHANNELS 個のChannelが見つかりました${NC}"
    echo -e "${YELLOW}注意: Delivery Channelで使用されているS3バケットの保存コストも発生します${NC}"
fi

echo ""

# コスト情報
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}コスト情報${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

echo -e "${YELLOW}今月のAWS Configコストを確認中...${NC}"
TODAY=$(date +%Y-%m-%d)
START_DATE=$(date -v1d +%Y-%m-%d 2>/dev/null || date -d "$(date +%Y-%m-01)" +%Y-%m-%d)

# サービス別コストからAWS Configを抽出
SERVICE_COSTS=$(aws ce get-cost-and-usage \
    --time-period Start=${START_DATE},End=${TODAY} \
    --granularity MONTHLY \
    --metrics BlendedCost \
    --group-by Type=DIMENSION,Key=SERVICE \
    --query 'ResultsByTime[0].Groups[*].[Keys[0],Metrics.BlendedCost.Amount]' \
    --output text 2>/dev/null || echo "")

if [ -n "$SERVICE_COSTS" ]; then
    # AWS Config のコストを抽出（サービス名に "Config" が含まれる行を探す）
    CONFIG_LINE=$(echo "$SERVICE_COSTS" | grep -i "config" | head -1)
    if [ -n "$CONFIG_LINE" ]; then
        CONFIG_COST=$(echo "$CONFIG_LINE" | awk '{print $NF}' | head -1)
        # 数値かどうかを確認
        if [ -n "$CONFIG_COST" ] && echo "$CONFIG_COST" | grep -qE '^[0-9]+\.?[0-9]*$'; then
            echo -e "${GREEN}今月のAWS Configコスト: USD $(printf "%.2f" $CONFIG_COST 2>/dev/null || echo "$CONFIG_COST")${NC}"
        else
            echo -e "${GREEN}今月のAWS Configコスト: USD 0.00 (データなし)${NC}"
        fi
    else
        echo -e "${GREEN}今月のAWS Configコスト: USD 0.00 (データなし)${NC}"
    fi
else
    echo -e "${YELLOW}コスト情報を取得できませんでした${NC}"
    echo -e "${YELLOW}（Cost Explorer APIが有効化されていない可能性があります）${NC}"
fi

echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${BLUE}=== 確認完了 ===${NC}"
echo ""
echo -e "${YELLOW}課金が発生する主な理由:${NC}"
echo "1. 他のリージョンで有効になっている可能性"
echo "2. 過去に有効だった期間の課金（遅延して反映される場合がある）"
echo "3. S3バケットへの保存コスト（Delivery Channelで使用されている場合）"
echo "4. 過去のConfiguration Itemsの保存コスト"
echo ""
echo -e "${YELLOW}次のステップ:${NC}"
echo "1. すべてのリージョンで無効化: ./scripts/disable-aws-config.sh"
echo "2. S3バケットを確認: ./scripts/check-s3-buckets.sh"
echo "3. 詳細情報: docs/aws-config-explanation.md"

