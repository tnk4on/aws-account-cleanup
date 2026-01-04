#!/bin/bash

# AWS CLIのインストールスクリプト (macOS用)

set -e

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== AWS CLI インストールスクリプト ===${NC}\n"

# macOSの確認
if [[ "$OSTYPE" != "darwin"* ]]; then
    echo -e "${YELLOW}警告: このスクリプトはmacOS用です${NC}"
    echo "他のOSの場合は、公式ドキュメントを参照してください:"
    echo "https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
    exit 1
fi

# AWS CLIのインストール状況を確認
if command -v aws &> /dev/null; then
    CURRENT_VERSION=$(aws --version 2>&1 | awk '{print $1}' | cut -d'/' -f2)
    echo -e "${GREEN}AWS CLIは既にインストールされています${NC}"
    echo "現在のバージョン: $CURRENT_VERSION"
    read -p "再インストールしますか？ (yes/no): " REINSTALL
    if [ "$REINSTALL" != "yes" ]; then
        echo "インストールをスキップしました。"
        exit 0
    fi
fi

# Homebrewの確認
if ! command -v brew &> /dev/null; then
    echo -e "${YELLOW}Homebrewがインストールされていません${NC}"
    echo "Homebrewをインストールしますか？ (yes/no): "
    read INSTALL_BREW
    
    if [ "$INSTALL_BREW" = "yes" ]; then
        echo -e "${BLUE}Homebrewをインストール中...${NC}"
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        
        # Apple Silicon Macの場合のパス設定
        if [[ $(uname -m) == "arm64" ]]; then
            echo -e "${YELLOW}Apple Silicon Macを検出しました${NC}"
            echo "以下のコマンドを実行してパスを設定してください:"
            echo 'eval "$(/opt/homebrew/bin/brew shellenv)"'
            echo ""
            read -p "今すぐパスを設定しますか？ (yes/no): " SET_PATH
            if [ "$SET_PATH" = "yes" ]; then
                eval "$(/opt/homebrew/bin/brew shellenv)"
            fi
        fi
    else
        echo "Homebrewが必要です。手動でインストールしてください:"
        echo "https://brew.sh"
        exit 1
    fi
fi

# AWS CLIのインストール
echo -e "${BLUE}AWS CLIをインストール中...${NC}"
brew install awscli

# インストール確認
if command -v aws &> /dev/null; then
    INSTALLED_VERSION=$(aws --version 2>&1)
    echo -e "${GREEN}✓ インストール成功！${NC}"
    echo "バージョン: $INSTALLED_VERSION"
    echo ""
    echo -e "${YELLOW}次のステップ:${NC}"
    echo "1. AWS認証情報を設定: aws configure"
    echo "2. アカウント情報を確認: aws sts get-caller-identity"
    echo "3. リソースを確認: ./scripts/check-aws-resources.sh"
else
    echo -e "${RED}エラー: インストールに失敗しました${NC}"
    exit 1
fi







