#!/bin/bash

# S3バケットの詳細を確認するスクリプト

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== S3バケット詳細確認 ===${NC}\n"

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

# バケット一覧の取得
BUCKETS=$(aws s3 ls 2>/dev/null | awk '{print $3}' || echo "")

if [ -z "$BUCKETS" ]; then
    echo -e "${YELLOW}S3バケットは見つかりませんでした${NC}"
    exit 0
fi

echo -e "${GREEN}見つかったバケット数: $(echo "$BUCKETS" | wc -l | tr -d ' ')${NC}\n"

# 各バケットの詳細を確認
for BUCKET in $BUCKETS; do
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}バケット名: ${GREEN}$BUCKET${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    
    # バケットのリージョンを取得
    REGION=$(aws s3api get-bucket-location --bucket "$BUCKET" --query 'LocationConstraint' --output text 2>/dev/null || echo "us-east-1")
    if [ "$REGION" = "None" ] || [ -z "$REGION" ]; then
        REGION="us-east-1"
    fi
    echo -e "${YELLOW}リージョン:${NC} $REGION"
    
    # オブジェクト数とサイズを取得
    echo -e "${YELLOW}内容を確認中...${NC}"
    OBJECT_INFO=$(aws s3 ls s3://$BUCKET --recursive --summarize 2>/dev/null | tail -2)
    OBJECT_COUNT=$(echo "$OBJECT_INFO" | grep "Total Objects:" | awk '{print $3}' || echo "0")
    TOTAL_SIZE=$(echo "$OBJECT_INFO" | grep "Total Size:" | awk '{print $3, $4}' || echo "0 Bytes")
    
    if [ "$OBJECT_COUNT" = "0" ] || [ -z "$OBJECT_COUNT" ]; then
        echo -e "${GREEN}  オブジェクト数:${NC} 0 (空のバケット)"
        echo -e "${GREEN}  合計サイズ:${NC} 0 Bytes"
    else
        echo -e "${GREEN}  オブジェクト数:${NC} $OBJECT_COUNT"
        echo -e "${GREEN}  合計サイズ:${NC} $TOTAL_SIZE"
        
        # サイズを数値に変換してMB/GBで表示
        SIZE_BYTES=$(echo "$OBJECT_INFO" | grep "Total Size:" | awk '{print $3}' || echo "0")
        if [ "$SIZE_BYTES" != "0" ] && [ -n "$SIZE_BYTES" ]; then
            SIZE_MB=$(echo "scale=2; $SIZE_BYTES / 1024 / 1024" | bc 2>/dev/null || echo "N/A")
            SIZE_GB=$(echo "scale=2; $SIZE_BYTES / 1024 / 1024 / 1024" | bc 2>/dev/null || echo "N/A")
            if [ "$SIZE_MB" != "N/A" ]; then
                echo -e "${GREEN}  サイズ (MB):${NC} $SIZE_MB MB"
                if [ "$(echo "$SIZE_GB >= 1" | bc 2>/dev/null)" = "1" ]; then
                    echo -e "${GREEN}  サイズ (GB):${NC} $SIZE_GB GB"
                fi
            fi
        fi
    fi
    
    # バケットの作成日を取得
    CREATION_DATE=$(aws s3api list-buckets --query "Buckets[?Name=='$BUCKET'].CreationDate" --output text 2>/dev/null || echo "不明")
    if [ "$CREATION_DATE" != "不明" ] && [ -n "$CREATION_DATE" ]; then
        echo -e "${YELLOW}  作成日:${NC} $CREATION_DATE"
    fi
    
    # バージョニング設定を確認
    VERSIONING=$(aws s3api get-bucket-versioning --bucket "$BUCKET" --query 'Status' --output text 2>/dev/null || echo "無効")
    if [ "$VERSIONING" = "Enabled" ]; then
        echo -e "${YELLOW}  バージョニング:${NC} ${GREEN}有効${NC} ${RED}(注意: バージョニングが有効な場合、削除コストが高くなる可能性があります)${NC}"
    else
        echo -e "${YELLOW}  バージョニング:${NC} 無効"
    fi
    
    # ライフサイクル設定を確認
    LIFECYCLE=$(aws s3api get-bucket-lifecycle-configuration --bucket "$BUCKET" 2>/dev/null || echo "")
    if [ -n "$LIFECYCLE" ]; then
        echo -e "${YELLOW}  ライフサイクル設定:${NC} ${GREEN}あり${NC}"
    else
        echo -e "${YELLOW}  ライフサイクル設定:${NC} なし"
    fi
    
    # 最近のオブジェクト（最大10件）を表示
    echo ""
    echo -e "${YELLOW}  最近のオブジェクト (最大10件):${NC}"
    RECENT_OBJECTS=$(aws s3 ls s3://$BUCKET --recursive 2>/dev/null | sort -k1,2 | tail -10)
    if [ -n "$RECENT_OBJECTS" ]; then
        echo "$RECENT_OBJECTS" | while read LINE; do
            if [ -n "$LINE" ]; then
                DATE=$(echo "$LINE" | awk '{print $1, $2}')
                SIZE=$(echo "$LINE" | awk '{print $3}')
                NAME=$(echo "$LINE" | awk '{for(i=4;i<=NF;i++) printf "%s ", $i; print ""}' | sed 's/ $//')
                echo "    [$DATE] ${SIZE} bytes - $NAME"
            fi
        done
    else
        echo "    (オブジェクトなし)"
    fi
    
    echo ""
done

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${BLUE}=== 確認完了 ===${NC}"
echo ""
echo -e "${YELLOW}次のステップ:${NC}"
echo "1. バケットの内容を詳細に確認: ./scripts/inspect-s3-bucket.sh <バケット名>"
echo "2. 不要なバケットを削除: ./scripts/delete-s3-bucket.sh <バケット名>"







