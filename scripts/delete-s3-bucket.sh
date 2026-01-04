#!/bin/bash

# S3バケットを安全に削除するスクリプト

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

if [ -z "$1" ]; then
    echo -e "${RED}使用方法: $0 <バケット名> [--force]${NC}"
    echo ""
    echo "オプション:"
    echo "  --force    確認なしで削除（危険）"
    echo ""
    echo "例: $0 my-bucket-name"
    echo "例: $0 my-bucket-name --force"
    exit 1
fi

BUCKET=$1
FORCE=false

if [ "$2" = "--force" ]; then
    FORCE=true
fi

echo -e "${RED}警告: このスクリプトはS3バケットとそのすべてのオブジェクトを削除します！${NC}\n"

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

# バケット情報を表示
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}削除対象バケット: ${RED}$BUCKET${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

# オブジェクト情報を取得
OBJECT_INFO=$(aws s3 ls s3://$BUCKET --recursive --summarize 2>/dev/null | tail -2)
OBJECT_COUNT=$(echo "$OBJECT_INFO" | grep "Total Objects:" | awk '{print $3}' || echo "0")
TOTAL_SIZE=$(echo "$OBJECT_INFO" | grep "Total Size:" | awk '{print $3, $4}' || echo "0 Bytes")

echo -e "${YELLOW}オブジェクト数:${NC} $OBJECT_COUNT"
echo -e "${YELLOW}合計サイズ:${NC} $TOTAL_SIZE"

# バージョニング設定を確認
VERSIONING=$(aws s3api get-bucket-versioning --bucket "$BUCKET" --query 'Status' --output text 2>/dev/null || echo "無効")
if [ "$VERSIONING" = "Enabled" ]; then
    echo -e "${RED}警告: バージョニングが有効です。すべてのバージョンと削除マーカーも削除されます。${NC}"
    
    VERSION_COUNT=$(aws s3api list-object-versions --bucket "$BUCKET" --query 'length(Versions)' --output text 2>/dev/null || echo "0")
    DELETE_MARKER_COUNT=$(aws s3api list-object-versions --bucket "$BUCKET" --query 'length(DeleteMarkers)' --output text 2>/dev/null || echo "0")
    echo -e "${YELLOW}  オブジェクトバージョン数:${NC} $VERSION_COUNT"
    echo -e "${YELLOW}  削除マーカー数:${NC} $DELETE_MARKER_COUNT"
fi

echo ""

# 確認
if [ "$FORCE" != true ]; then
    echo -e "${RED}この操作は取り消せません！${NC}"
    echo -e "${YELLOW}バケット名を入力して確認してください:${NC}"
    read -p "削除するバケット名: " CONFIRM_BUCKET
    
    if [ "$CONFIRM_BUCKET" != "$BUCKET" ]; then
        echo -e "${RED}バケット名が一致しません。削除を中止しました。${NC}"
        exit 1
    fi
    
    read -p "本当に削除しますか？ (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "削除を中止しました。"
        exit 0
    fi
fi

# 削除処理
echo ""
echo -e "${YELLOW}削除処理を開始します...${NC}"

# バージョニングが有効な場合、すべてのバージョンと削除マーカーを削除
if [ "$VERSIONING" = "Enabled" ]; then
    echo -e "${YELLOW}バージョニングされたオブジェクトを削除中...${NC}"
    
    # すべてのオブジェクトバージョンを削除
    aws s3api list-object-versions --bucket "$BUCKET" \
        --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' \
        --output json > /tmp/delete-versions.json 2>/dev/null
    
    if [ -s /tmp/delete-versions.json ] && [ "$(cat /tmp/delete-versions.json)" != "null" ]; then
        DELETE_COUNT=$(cat /tmp/delete-versions.json | grep -o '"VersionId"' | wc -l | tr -d ' ')
        if [ "$DELETE_COUNT" -gt 0 ]; then
            echo "  $DELETE_COUNT 個のオブジェクトバージョンを削除中..."
            aws s3api delete-objects --bucket "$BUCKET" \
                --delete file:///tmp/delete-versions.json \
                --output text 2>/dev/null || echo "  エラー: 一部のバージョンを削除できませんでした"
        fi
    fi
    
    # すべての削除マーカーを削除
    aws s3api list-object-versions --bucket "$BUCKET" \
        --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' \
        --output json > /tmp/delete-markers.json 2>/dev/null
    
    if [ -s /tmp/delete-markers.json ] && [ "$(cat /tmp/delete-markers.json)" != "null" ]; then
        MARKER_COUNT=$(cat /tmp/delete-markers.json | grep -o '"VersionId"' | wc -l | tr -d ' ')
        if [ "$MARKER_COUNT" -gt 0 ]; then
            echo "  $MARKER_COUNT 個の削除マーカーを削除中..."
            aws s3api delete-objects --bucket "$BUCKET" \
                --delete file:///tmp/delete-markers.json \
                --output text 2>/dev/null || echo "  エラー: 一部の削除マーカーを削除できませんでした"
        fi
    fi
    
    rm -f /tmp/delete-versions.json /tmp/delete-markers.json
fi

# 通常のオブジェクトを削除
echo -e "${YELLOW}オブジェクトを削除中...${NC}"
aws s3 rm s3://$BUCKET --recursive 2>/dev/null || {
    echo -e "${RED}エラー: オブジェクトの削除に失敗しました${NC}"
    exit 1
}

# バケットを削除
echo -e "${YELLOW}バケットを削除中...${NC}"
if aws s3 rb s3://$BUCKET 2>/dev/null; then
    echo -e "${GREEN}✓ バケット '$BUCKET' を削除しました${NC}"
else
    echo -e "${RED}エラー: バケットの削除に失敗しました${NC}"
    echo -e "${YELLOW}バケットが空でない可能性があります。手動で確認してください。${NC}"
    exit 1
fi

echo ""
echo -e "${GREEN}=== 削除完了 ===${NC}"







