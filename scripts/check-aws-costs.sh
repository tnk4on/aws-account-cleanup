#!/bin/bash

# AWSアカウントのコストを確認するスクリプト

# set -e を削除（エラーを適切に処理するため）

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== AWSアカウント コスト確認 ===${NC}\n"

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

# 今日の日付
TODAY=$(date +%Y-%m-%d)
# 今月の初日
START_DATE=$(date -v1d +%Y-%m-%d 2>/dev/null || date -d "$(date +%Y-%m-01)" +%Y-%m-%d)
# 先月の初日
LAST_MONTH_START=$(date -v1d -v-1m +%Y-%m-%d 2>/dev/null || date -d "$(date -d 'last month' +%Y-%m-01)" +%Y-%m-%d)
# 先月の末日
LAST_MONTH_END=$(date -v1d +%Y-%m-%d 2>/dev/null || date -d "$(date +%Y-%m-01) -1 day" +%Y-%m-%d)

# Cost Explorer APIが有効化されているか確認
check_cost_explorer() {
    # まずエラー出力を取得
    local TEMP_FILE=$(mktemp)
    local ERROR_OUTPUT=$(aws ce get-cost-and-usage \
        --time-period Start=${START_DATE},End=${TODAY} \
        --granularity MONTHLY \
        --metrics BlendedCost \
        --query 'ResultsByTime[*].[TimePeriod.Start,TimePeriod.End,Metrics.BlendedCost.Amount]' \
        --output table 2>"$TEMP_FILE")
    local EXIT_CODE=$?
    local STDERR_CONTENT=$(cat "$TEMP_FILE" 2>/dev/null)
    rm -f "$TEMP_FILE"
    
    # エラーコードを確認
    if [ $EXIT_CODE -ne 0 ]; then
        # JSONエラーメッセージを確認（stderrから）
        local JSON_ERROR="$STDERR_CONTENT"
        
        # エラーメッセージの種類を判定
        if echo "$JSON_ERROR" | grep -qiE "not subscribed|not enabled|subscription|DataUnavailableException"; then
            echo -e "${RED}エラー: Cost Explorer APIが有効化されていません${NC}"
            echo ""
            echo -e "${YELLOW}Cost Explorer APIを有効化する方法:${NC}"
            echo "1. AWSマネジメントコンソールにログイン"
            echo "2. Cost Explorer にアクセス:"
            echo "   https://console.aws.amazon.com/cost-management/home#/cost-explorer"
            echo "3. 初回アクセス時に Cost Explorer を有効化（「Get started」ボタンをクリック）"
            echo "4. 有効化後、24時間待つ必要があります（データの準備に時間がかかります）"
            echo ""
            echo -e "${YELLOW}注意: AdministratorAccess の権限があっても、Cost Explorer API は別途有効化が必要です${NC}"
            echo ""
            echo -e "${YELLOW}エラー詳細:${NC}"
            echo "$JSON_ERROR" | head -5
            return 1
        elif echo "$JSON_ERROR" | grep -qiE "AccessDenied|UnauthorizedOperation|Forbidden"; then
            echo -e "${RED}エラー: Cost Explorer APIへのアクセス権限がありません${NC}"
            echo ""
            echo -e "${YELLOW}必要な権限:${NC}"
            echo "  - ce:GetCostAndUsage"
            echo "  - ce:GetDimensionValues"
            echo ""
            echo -e "${YELLOW}現在の権限を確認:${NC}"
            echo "  aws iam get-user"
            echo "  aws iam list-attached-user-policies --user-name <ユーザー名>"
            echo ""
            echo -e "${YELLOW}エラー詳細:${NC}"
            echo "$JSON_ERROR" | head -5
            return 1
        else
            echo -e "${RED}エラー: コスト情報の取得に失敗しました${NC}"
            echo ""
            echo -e "${YELLOW}エラー詳細:${NC}"
            echo "$JSON_ERROR" | head -10
            echo ""
            echo -e "${YELLOW}トラブルシューティング:${NC}"
            echo "1. Cost Explorer APIが有効化されているか確認"
            echo "   https://console.aws.amazon.com/cost-management/home#/cost-explorer"
            echo "2. 有効化後24時間以上経過しているか確認"
            echo "3. 適切な権限があるか確認（AdministratorAccess でも Cost Explorer API は別途有効化が必要）"
            return 1
        fi
    else
        # "None" を "USD 0.00" に置換して表示
        echo "$ERROR_OUTPUT" | sed 's/None/USD 0.00/g'
        return 0
    fi
}

echo -e "${GREEN}今月のコスト (${START_DATE} ～ ${TODAY}):${NC}"
COST_EXPLORER_AVAILABLE=true
if ! check_cost_explorer; then
    COST_EXPLORER_AVAILABLE=false
fi

echo ""

if [ "$COST_EXPLORER_AVAILABLE" = true ]; then
    echo -e "${GREEN}先月のコスト (${LAST_MONTH_START} ～ ${LAST_MONTH_END}):${NC}"
    LAST_MONTH_OUTPUT=$(aws ce get-cost-and-usage \
        --time-period Start=${LAST_MONTH_START},End=${LAST_MONTH_END} \
        --granularity MONTHLY \
        --metrics BlendedCost \
        --query 'ResultsByTime[*].[TimePeriod.Start,TimePeriod.End,Metrics.BlendedCost.Amount]' \
        --output table 2>/dev/null)
    
    if [ -n "$LAST_MONTH_OUTPUT" ]; then
        # "None" を "USD 0.00" に置換
        echo "$LAST_MONTH_OUTPUT" | sed 's/None/USD 0.00/g'
    else
        echo -e "${YELLOW}先月のコスト情報を取得できませんでした${NC}"
    fi
    
    echo ""
    
    echo -e "${GREEN}サービス別コスト (今月):${NC}"
    SERVICE_COST_OUTPUT=$(aws ce get-cost-and-usage \
        --time-period Start=${START_DATE},End=${TODAY} \
        --granularity MONTHLY \
        --metrics BlendedCost \
        --group-by Type=DIMENSION,Key=SERVICE \
        --query 'ResultsByTime[0].Groups[*].[Keys[0],Metrics.BlendedCost.Amount]' \
        --output table 2>/dev/null)
    
    if [ -n "$SERVICE_COST_OUTPUT" ]; then
        # "None" を "USD 0.00" に置換して表示
        echo "$SERVICE_COST_OUTPUT" | sed 's/None/USD 0.00/g'
        
        # 合計金額を取得して表示
        TOTAL_COST=$(aws ce get-cost-and-usage \
            --time-period Start=${START_DATE},End=${TODAY} \
            --granularity MONTHLY \
            --metrics BlendedCost \
            --query 'ResultsByTime[0].Total.BlendedCost.Amount' \
            --output text 2>/dev/null)
        
        if [ -n "$TOTAL_COST" ] && [ "$TOTAL_COST" != "None" ] && [ "$TOTAL_COST" != "null" ]; then
            echo ""
            echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            echo -e "${GREEN}今月の合計コスト: ${YELLOW}USD $(printf "%.2f" $TOTAL_COST)${NC}"
            echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        fi
    else
        echo -e "${YELLOW}サービス別コスト情報を取得できませんでした${NC}"
    fi
fi

echo ""

echo ""
echo -e "${BLUE}=== 確認完了 ===${NC}"

if [ "$COST_EXPLORER_AVAILABLE" = false ]; then
    echo ""
    echo -e "${YELLOW}代替方法:${NC}"
    echo "1. AWSマネジメントコンソールの Cost Explorer で確認:"
    echo "   https://console.aws.amazon.com/cost-management/home#/cost-explorer"
    echo ""
    echo "2. AWS CLIで請求情報を確認:"
    echo "   aws budgets describe-budgets (Budgetsが設定されている場合)"
    echo ""
    echo "3. Cost Explorer APIを有効化後、24時間待ってから再度実行してください"
else
    echo ""
    echo -e "${YELLOW}より詳細なコスト情報は、AWSマネジメントコンソールの Cost Explorer で確認できます:${NC}"
    echo "   https://console.aws.amazon.com/cost-management/home#/cost-explorer"
fi

