#!/bin/bash

# 特定のS3バケットの内容を詳細に確認するスクリプト

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

if [ -z "$1" ]; then
    echo -e "${RED}使用方法: $0 <バケット名>${NC}"
    echo ""
    echo "例: $0 my-bucket-name"
    exit 1
fi

BUCKET=$1

echo -e "${BLUE}=== S3バケット詳細確認: $BUCKET ===${NC}\n"

# AWS CLIの確認
if ! command -v aws &> /dev/null; then
    echo -e "${RED}エラー: AWS CLIがインストールされていません${NC}"
    exit 1
fi

# バケットの存在確認
if ! aws s3 ls s3://$BUCKET &>/dev/null; then
    echo -e "${RED}エラー: バケット '$BUCKET' が見つかりませんまたはアクセス権限がありません${NC}"
    exit 1
fi

# バケット情報
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}バケット情報${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

REGION=$(aws s3api get-bucket-location --bucket "$BUCKET" --query 'LocationConstraint' --output text 2>/dev/null || echo "us-east-1")
if [ "$REGION" = "None" ] || [ -z "$REGION" ]; then
    REGION="us-east-1"
fi
echo -e "${YELLOW}リージョン:${NC} $REGION"

CREATION_DATE=$(aws s3api list-buckets --query "Buckets[?Name=='$BUCKET'].CreationDate" --output text 2>/dev/null || echo "不明")
echo -e "${YELLOW}作成日:${NC} $CREATION_DATE"

# オブジェクトの統計
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}オブジェクト統計${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

OBJECT_INFO=$(aws s3 ls s3://$BUCKET --recursive --summarize 2>/dev/null | tail -2)
OBJECT_COUNT=$(echo "$OBJECT_INFO" | grep "Total Objects:" | awk '{print $3}' || echo "0")
TOTAL_SIZE=$(echo "$OBJECT_INFO" | grep "Total Size:" | awk '{print $3, $4}' || echo "0 Bytes")
SIZE_BYTES=$(echo "$OBJECT_INFO" | grep "Total Size:" | awk '{print $3}' || echo "0")

echo -e "${GREEN}オブジェクト数:${NC} $OBJECT_COUNT"
echo -e "${GREEN}合計サイズ:${NC} $TOTAL_SIZE"

if [ "$SIZE_BYTES" != "0" ] && [ -n "$SIZE_BYTES" ] && command -v bc &> /dev/null; then
    SIZE_MB=$(echo "scale=2; $SIZE_BYTES / 1024 / 1024" | bc 2>/dev/null)
    SIZE_GB=$(echo "scale=2; $SIZE_BYTES / 1024 / 1024 / 1024" | bc 2>/dev/null)
    if [ -n "$SIZE_MB" ]; then
        echo -e "${GREEN}サイズ (MB):${NC} $SIZE_MB MB"
        if [ "$(echo "$SIZE_GB >= 1" | bc 2>/dev/null)" = "1" ]; then
            echo -e "${GREEN}サイズ (GB):${NC} $SIZE_GB GB"
        fi
    fi
fi

# バージョニング設定
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}バケット設定${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

VERSIONING=$(aws s3api get-bucket-versioning --bucket "$BUCKET" --query 'Status' --output text 2>/dev/null || echo "無効")
if [ "$VERSIONING" = "Enabled" ]; then
    echo -e "${YELLOW}バージョニング:${NC} ${GREEN}有効${NC} ${RED}(注意: 削除コストが高くなる可能性があります)${NC}"
    
    # バージョン数を確認
    VERSION_COUNT=$(aws s3api list-object-versions --bucket "$BUCKET" --query 'length(Versions)' --output text 2>/dev/null || echo "0")
    DELETE_MARKER_COUNT=$(aws s3api list-object-versions --bucket "$BUCKET" --query 'length(DeleteMarkers)' --output text 2>/dev/null || echo "0")
    echo -e "${YELLOW}  オブジェクトバージョン数:${NC} $VERSION_COUNT"
    echo -e "${YELLOW}  削除マーカー数:${NC} $DELETE_MARKER_COUNT"
else
    echo -e "${YELLOW}バージョニング:${NC} 無効"
fi

# パブリックアクセス設定
PUBLIC_ACCESS=$(aws s3api get-public-access-block --bucket "$BUCKET" 2>/dev/null || echo "")
if [ -z "$PUBLIC_ACCESS" ]; then
    echo -e "${YELLOW}パブリックアクセスブロック:${NC} ${RED}設定されていません${NC}"
else
    echo -e "${YELLOW}パブリックアクセスブロック:${NC} ${GREEN}設定されています${NC}"
fi

# 暗号化設定
ENCRYPTION=$(aws s3api get-bucket-encryption --bucket "$BUCKET" 2>/dev/null || echo "")
if [ -n "$ENCRYPTION" ]; then
    echo -e "${YELLOW}暗号化:${NC} ${GREEN}有効${NC}"
else
    echo -e "${YELLOW}暗号化:${NC} 無効"
fi

# オブジェクト一覧（最大50件）
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}オブジェクト一覧 (最大50件)${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

OBJECTS=$(aws s3 ls s3://$BUCKET --recursive 2>/dev/null | head -50)
if [ -n "$OBJECTS" ]; then
    echo "$OBJECTS" | while read LINE; do
        if [ -n "$LINE" ]; then
            DATE=$(echo "$LINE" | awk '{print $1, $2}')
            SIZE=$(echo "$LINE" | awk '{print $3}')
            NAME=$(echo "$LINE" | awk '{for(i=4;i<=NF;i++) printf "%s ", $i; print ""}' | sed 's/ $//')
            
            # サイズを読みやすい形式に変換
            if [ "$SIZE" -gt 1073741824 ]; then
                SIZE_DISPLAY=$(echo "scale=2; $SIZE / 1073741824" | bc 2>/dev/null | xargs printf "%.2f GB")
            elif [ "$SIZE" -gt 1048576 ]; then
                SIZE_DISPLAY=$(echo "scale=2; $SIZE / 1048576" | bc 2>/dev/null | xargs printf "%.2f MB")
            elif [ "$SIZE" -gt 1024 ]; then
                SIZE_DISPLAY=$(echo "scale=2; $SIZE / 1024" | bc 2>/dev/null | xargs printf "%.2f KB")
            else
                SIZE_DISPLAY="$SIZE bytes"
            fi
            
            echo "  [$DATE] $SIZE_DISPLAY - $NAME"
        fi
    done
    
    TOTAL_OBJECTS=$(aws s3 ls s3://$BUCKET --recursive 2>/dev/null | wc -l | tr -d ' ')
    if [ "$TOTAL_OBJECTS" -gt 50 ]; then
        echo ""
        echo -e "${YELLOW}  ... 他 $(($TOTAL_OBJECTS - 50)) 件のオブジェクトがあります${NC}"
    fi
else
    echo "  (オブジェクトなし)"
fi

echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${BLUE}=== 確認完了 ===${NC}"







