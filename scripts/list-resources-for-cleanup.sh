#!/bin/bash

# 削除候補のリソースをリストアップするスクリプト

set -e

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== 削除候補リソースのリストアップ ===${NC}\n"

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

# リージョン一覧の取得
REGIONS=$(aws ec2 describe-regions --query 'Regions[].RegionName' --output text 2>/dev/null || echo "ap-northeast-1")

echo -e "${YELLOW}警告: このスクリプトは削除候補のリソースをリストアップします${NC}"
echo -e "${YELLOW}実際の削除は cleanup-aws-resources.sh を使用してください${NC}\n"

# 各リージョンで削除候補を確認
for REGION in $REGIONS; do
    echo -e "${BLUE}--- リージョン: $REGION ---${NC}"
    
    # 停止中のEC2インスタンス
    echo -e "${GREEN}停止中のEC2インスタンス:${NC}"
    STOPPED_INSTANCES=$(aws ec2 describe-instances --region $REGION \
        --filters Name=instance-state-name,Values=stopped \
        --query 'Reservations[*].Instances[*].[InstanceId,Tags[?Key==`Name`].Value|[0],InstanceType,State.Name]' \
        --output table 2>/dev/null || echo "")
    if [ -n "$STOPPED_INSTANCES" ]; then
        echo "$STOPPED_INSTANCES"
    else
        echo "  なし"
    fi
    echo ""
    
    # 未接続のEBSボリューム
    echo -e "${GREEN}未接続のEBSボリューム:${NC}"
    AVAILABLE_VOLUMES=$(aws ec2 describe-volumes --region $REGION \
        --filters Name=status,Values=available \
        --query 'Volumes[*].[VolumeId,Size,CreateTime,Attachments[0].InstanceId]' \
        --output table 2>/dev/null || echo "")
    if [ -n "$AVAILABLE_VOLUMES" ]; then
        echo "$AVAILABLE_VOLUMES"
    else
        echo "  なし"
    fi
    echo ""
    
    # 古いスナップショット (30日以上前)
    echo -e "${GREEN}古いEBSスナップショット (30日以上前):${NC}"
    OLD_DATE=$(date -u -v-30d +%Y-%m-%d 2>/dev/null || date -u -d '30 days ago' +%Y-%m-%d)
    OLD_SNAPSHOTS=$(aws ec2 describe-snapshots --region $REGION --owner-ids self \
        --query "Snapshots[?StartTime<=\`${OLD_DATE}\`].[SnapshotId,VolumeSize,StartTime,Description]" \
        --output table 2>/dev/null || echo "")
    if [ -n "$OLD_SNAPSHOTS" ]; then
        echo "$OLD_SNAPSHOTS"
        echo "  (最初の20件のみ表示)"
    else
        echo "  なし"
    fi
    echo ""
    
    # 空のセキュリティグループ (デフォルト以外)
    echo -e "${GREEN}空のセキュリティグループ:${NC}"
    EMPTY_SGS=$(aws ec2 describe-security-groups --region $REGION \
        --query 'SecurityGroups[?length(IpPermissions)==`0` && length(IpPermissionsEgress)==`0` && GroupName!=`default`].[GroupId,GroupName,Description]' \
        --output table 2>/dev/null || echo "")
    if [ -n "$EMPTY_SGS" ]; then
        echo "$EMPTY_SGS"
    else
        echo "  なし"
    fi
    echo ""
    
    # 未使用のElastic IP
    echo -e "${GREEN}未使用のElastic IP:${NC}"
    UNUSED_EIPS=$(aws ec2 describe-addresses --region $REGION \
        --query 'Addresses[?AssociationId==null].[PublicIp,AllocationId]' \
        --output table 2>/dev/null || echo "")
    if [ -n "$UNUSED_EIPS" ]; then
        echo "$UNUSED_EIPS"
    else
        echo "  なし"
    fi
    echo ""
    
    # 停止中のRDSインスタンス
    echo -e "${GREEN}停止中のRDSインスタンス:${NC}"
    STOPPED_RDS=$(aws rds describe-db-instances --region $REGION \
        --query 'DBInstances[?DBInstanceStatus==`stopped`].[DBInstanceIdentifier,DBInstanceStatus,Engine]' \
        --output table 2>/dev/null || echo "")
    if [ -n "$STOPPED_RDS" ]; then
        echo "$STOPPED_RDS"
    else
        echo "  なし"
    fi
    echo ""
    
    echo ""
done

# 空のS3バケット
echo -e "${BLUE}--- S3バケット (全リージョン) ---${NC}"
echo -e "${GREEN}空のS3バケット:${NC}"
BUCKETS=$(aws s3 ls 2>/dev/null | awk '{print $3}' || echo "")
if [ -n "$BUCKETS" ]; then
    for BUCKET in $BUCKETS; do
        OBJECT_COUNT=$(aws s3 ls s3://$BUCKET --recursive 2>/dev/null | wc -l | tr -d ' ')
        if [ "$OBJECT_COUNT" -eq 0 ]; then
            echo "  $BUCKET (空)"
        fi
    done
    if [ -z "$(aws s3 ls 2>/dev/null | awk '{print $3}' | while read b; do [ $(aws s3 ls s3://$b --recursive 2>/dev/null | wc -l) -eq 0 ] && echo $b; done)" ]; then
        echo "  なし"
    fi
else
    echo "  なし"
fi
echo ""

# 未使用のIAMアクセスキー
echo -e "${BLUE}--- IAMアクセスキー ---${NC}"
echo -e "${GREEN}90日以上未使用のアクセスキー:${NC}"
USERS=$(aws iam list-users --query 'Users[*].UserName' --output text 2>/dev/null || echo "")
if [ -n "$USERS" ]; then
    UNUSED_FOUND=false
    # 90日前のタイムスタンプを計算 (macOS用とLinux用)
    if [[ "$OSTYPE" == "darwin"* ]]; then
        CUTOFF_TIMESTAMP=$(date -u -v-90d +%s 2>/dev/null)
    else
        CUTOFF_TIMESTAMP=$(date -u -d '90 days ago' +%s 2>/dev/null)
    fi
    
    for USER in $USERS; do
        KEYS=$(aws iam list-access-keys --user-name $USER --query 'AccessKeyMetadata[*].[AccessKeyId,CreateDate,Status]' --output text 2>/dev/null || echo "")
        if [ -n "$KEYS" ]; then
            USER_HAS_UNUSED=false
            while read KEY_ID CREATE_DATE STATUS; do
                # 最終使用日を取得
                LAST_USED_INFO=$(aws iam get-access-key-last-used --access-key-id "$KEY_ID" --query 'AccessKeyLastUsed.LastUsedDate' --output text 2>/dev/null || echo "N/A")
                
                IS_UNUSED=false
                DISPLAY_DATE=""
                
                # 最終使用日が存在しない場合（一度も使用されていない）
                if [ "$LAST_USED_INFO" = "N/A" ] || [ "$LAST_USED_INFO" = "None" ] || [ -z "$LAST_USED_INFO" ]; then
                    # 一度も使用されていない場合は作成日から90日以上経過しているかチェック
                    CREATE_DATE_ONLY=$(echo "$CREATE_DATE" | cut -d'T' -f1)
                    if [[ "$OSTYPE" == "darwin"* ]]; then
                        CREATE_TIMESTAMP=$(date -j -f "%Y-%m-%d" "$CREATE_DATE_ONLY" +%s 2>/dev/null)
                    else
                        CREATE_TIMESTAMP=$(date -d "$CREATE_DATE_ONLY" +%s 2>/dev/null)
                    fi
                    
                    if [ -n "$CREATE_TIMESTAMP" ] && [ "$CREATE_TIMESTAMP" -lt "$CUTOFF_TIMESTAMP" ]; then
                        IS_UNUSED=true
                        DISPLAY_DATE="未使用 (作成日: $CREATE_DATE)"
                    fi
                else
                    # 最終使用日が90日以上前かチェック
                    LAST_USED_DATE_ONLY=$(echo "$LAST_USED_INFO" | cut -d'T' -f1)
                    if [[ "$OSTYPE" == "darwin"* ]]; then
                        LAST_USED_TIMESTAMP=$(date -j -f "%Y-%m-%d" "$LAST_USED_DATE_ONLY" +%s 2>/dev/null)
                    else
                        LAST_USED_TIMESTAMP=$(date -d "$LAST_USED_DATE_ONLY" +%s 2>/dev/null)
                    fi
                    
                    if [ -n "$LAST_USED_TIMESTAMP" ] && [ "$LAST_USED_TIMESTAMP" -lt "$CUTOFF_TIMESTAMP" ]; then
                        IS_UNUSED=true
                        DISPLAY_DATE="最終使用: $LAST_USED_INFO"
                    fi
                fi
                
                if [ "$IS_UNUSED" = true ]; then
                    if [ "$USER_HAS_UNUSED" = false ]; then
                        echo "  ユーザー: $USER"
                        USER_HAS_UNUSED=true
                        UNUSED_FOUND=true
                    fi
                    echo "    $KEY_ID - $STATUS - $DISPLAY_DATE"
                fi
            done <<< "$KEYS"
        fi
    done
    
    if [ "$UNUSED_FOUND" = false ]; then
        echo "  なし"
    fi
else
    echo "  なし"
fi
echo ""

echo -e "${BLUE}=== リストアップ完了 ===${NC}"
echo ""
echo -e "${YELLOW}注意: 上記のリソースを削除する前に、必ずバックアップを取得し、${NC}"
echo -e "${YELLOW}削除しても問題ないことを確認してください。${NC}"

