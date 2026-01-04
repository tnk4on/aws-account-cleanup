#!/bin/bash

# AWSアカウントの現在のリソース状況を確認するスクリプト

set -e

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== AWSアカウント リソース確認 ===${NC}\n"

# AWS CLIの確認
if ! command -v aws &> /dev/null; then
    echo -e "${RED}エラー: AWS CLIがインストールされていません${NC}"
    echo "インストール方法: brew install awscli"
    exit 1
fi

# AWS認証情報の確認
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}エラー: AWS認証情報が設定されていません${NC}"
    echo "設定方法: aws configure"
    exit 1
fi

# アカウント情報の表示
echo -e "${GREEN}アカウント情報:${NC}"
aws sts get-caller-identity
echo ""

# リージョン一覧の取得
REGIONS=$(aws ec2 describe-regions --query 'Regions[].RegionName' --output text 2>/dev/null || echo "ap-northeast-1")

echo -e "${BLUE}確認対象リージョン:${NC} $REGIONS"
echo ""

# 各リージョンでリソースを確認
for REGION in $REGIONS; do
    echo -e "${YELLOW}--- リージョン: $REGION ---${NC}"
    
    # EC2インスタンス
    echo -e "${GREEN}EC2インスタンス:${NC}"
    INSTANCES=$(aws ec2 describe-instances --region $REGION --query 'Reservations[*].Instances[*].[InstanceId,State.Name,InstanceType,Tags[?Key==`Name`].Value|[0]]' --output table 2>/dev/null || echo "確認できませんでした")
    if [ "$INSTANCES" != "確認できませんでした" ]; then
        echo "$INSTANCES"
    else
        echo "  なし"
    fi
    echo ""
    
    # EBSボリューム
    echo -e "${GREEN}EBSボリューム (未接続):${NC}"
    VOLUMES=$(aws ec2 describe-volumes --region $REGION --filters Name=status,Values=available --query 'Volumes[*].[VolumeId,Size,CreateTime]' --output table 2>/dev/null || echo "確認できませんでした")
    if [ "$VOLUMES" != "確認できませんでした" ] && [ -n "$VOLUMES" ]; then
        echo "$VOLUMES"
    else
        echo "  なし"
    fi
    echo ""
    
    # スナップショット
    echo -e "${GREEN}EBSスナップショット:${NC}"
    SNAPSHOTS=$(aws ec2 describe-snapshots --region $REGION --owner-ids self --query 'Snapshots[*].[SnapshotId,VolumeSize,StartTime]' --output table 2>/dev/null | head -20 || echo "確認できませんでした")
    if [ "$SNAPSHOTS" != "確認できませんでした" ] && [ -n "$SNAPSHOTS" ]; then
        echo "$SNAPSHOTS"
        echo "  (最初の20件のみ表示)"
    else
        echo "  なし"
    fi
    echo ""
    
    # セキュリティグループ
    echo -e "${GREEN}セキュリティグループ:${NC}"
    SG_COUNT=$(aws ec2 describe-security-groups --region $REGION --query 'length(SecurityGroups)' --output text 2>/dev/null || echo "0")
    echo "  総数: $SG_COUNT"
    echo ""
    
    # VPC
    echo -e "${GREEN}VPC:${NC}"
    VPC_COUNT=$(aws ec2 describe-vpcs --region $REGION --query 'length(Vpcs)' --output text 2>/dev/null || echo "0")
    echo "  総数: $VPC_COUNT"
    echo ""
    
    # Lambda関数
    echo -e "${GREEN}Lambda関数:${NC}"
    LAMBDA_FUNCTIONS=$(aws lambda list-functions --region $REGION --query 'Functions[*].[FunctionName,Runtime,CodeSize]' --output table 2>/dev/null || echo "確認できませんでした")
    if [ "$LAMBDA_FUNCTIONS" != "確認できませんでした" ] && [ -n "$LAMBDA_FUNCTIONS" ]; then
        echo "$LAMBDA_FUNCTIONS"
    else
        echo "  なし"
    fi
    echo ""
    
    # RDSインスタンス
    echo -e "${GREEN}RDSインスタンス:${NC}"
    RDS_INSTANCES=$(aws rds describe-db-instances --region $REGION --query 'DBInstances[*].[DBInstanceIdentifier,DBInstanceStatus,Engine]' --output table 2>/dev/null || echo "確認できませんでした")
    if [ "$RDS_INSTANCES" != "確認できませんでした" ] && [ -n "$RDS_INSTANCES" ]; then
        echo "$RDS_INSTANCES"
    else
        echo "  なし"
    fi
    echo ""
    
    echo ""
done

# リージョン非依存のリソース

# S3バケット
echo -e "${YELLOW}--- S3バケット (全リージョン) ---${NC}"
S3_BUCKETS=$(aws s3 ls 2>/dev/null || echo "確認できませんでした")
if [ "$S3_BUCKETS" != "確認できませんでした" ] && [ -n "$S3_BUCKETS" ]; then
    echo "$S3_BUCKETS"
else
    echo "  なし"
fi
echo ""

# IAMユーザー
echo -e "${YELLOW}--- IAMユーザー ---${NC}"
IAM_USERS=$(aws iam list-users --query 'Users[*].[UserName,CreateDate]' --output table 2>/dev/null || echo "確認できませんでした")
if [ "$IAM_USERS" != "確認できませんでした" ] && [ -n "$IAM_USERS" ]; then
    echo "$IAM_USERS"
else
    echo "  なし"
fi
echo ""

# IAMロール
echo -e "${YELLOW}--- IAMロール ---${NC}"
IAM_ROLES=$(aws iam list-roles --query 'Roles[*].[RoleName,CreateDate]' --output table 2>/dev/null | head -20 || echo "確認できませんでした")
if [ "$IAM_ROLES" != "確認できませんでした" ] && [ -n "$IAM_ROLES" ]; then
    echo "$IAM_ROLES"
    echo "  (最初の20件のみ表示)"
else
    echo "  なし"
fi
echo ""

# CloudFormationスタック
echo -e "${YELLOW}--- CloudFormationスタック (全リージョン) ---${NC}"
for REGION in $REGIONS; do
    STACKS=$(aws cloudformation list-stacks --region $REGION --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE --query 'StackSummaries[*].[StackName,StackStatus]' --output table 2>/dev/null || echo "")
    if [ -n "$STACKS" ]; then
        echo -e "${GREEN}リージョン: $REGION${NC}"
        echo "$STACKS"
    fi
done
echo ""

echo -e "${BLUE}=== 確認完了 ===${NC}"







