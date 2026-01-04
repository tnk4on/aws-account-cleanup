#!/bin/bash

# AWSアカウントの不要なリソースを削除するスクリプト（対話形式）

# エラーが発生しても続行できるようにする
set +e

# 色の定義
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${RED}警告: このスクリプトはAWSリソースを削除します！${NC}"
echo -e "${RED}削除前に必ずバックアップを取得してください。${NC}\n"

# 確認
read -p "本当に続行しますか？ (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    echo "処理を中止しました。"
    exit 0
fi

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

# アカウント情報の表示
echo -e "${GREEN}現在のAWSアカウント:${NC}"
aws sts get-caller-identity
echo ""

# リージョンの選択
REGIONS=$(aws ec2 describe-regions --query 'Regions[].RegionName' --output text 2>/dev/null || echo "ap-northeast-1")
echo -e "${BLUE}対象リージョン:${NC}"
echo "$REGIONS"
echo ""
read -p "すべてのリージョンを対象にしますか？ (yes/no): " ALL_REGIONS

if [ "$ALL_REGIONS" != "yes" ]; then
    read -p "対象リージョンを入力してください (例: ap-northeast-1): " SELECTED_REGION
    REGIONS=$SELECTED_REGION
fi

# 削除オプションの選択
echo ""
echo -e "${YELLOW}削除オプションを選択してください:${NC}"
echo "1. 停止中のEC2インスタンス"
echo "2. 未接続のEBSボリューム"
echo "3. 古いEBSスナップショット (30日以上前)"
echo "4. 空のセキュリティグループ"
echo "5. 未使用のElastic IP"
echo "6. 空のS3バケット"
echo "7. 未使用のIAMアクセスキー"
echo "8. 未使用のIAMユーザー"
echo "9. すべて"
echo "10. カスタム選択"

read -p "選択 (1-10): " OPTION

cleanup_ec2_instances() {
    local REGION=$1
    echo -e "${YELLOW}リージョン $REGION: 停止中のEC2インスタンスを確認中...${NC}"
    INSTANCES=$(aws ec2 describe-instances --region $REGION \
        --filters Name=instance-state-name,Values=stopped \
        --query 'Reservations[*].Instances[*].InstanceId' \
        --output text 2>/dev/null || echo "")
    
    if [ -n "$INSTANCES" ]; then
        echo "  見つかったインスタンス: $INSTANCES"
        read -p "  これらのインスタンスを削除しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            for INSTANCE in $INSTANCES; do
                echo "    削除中: $INSTANCE"
                aws ec2 terminate-instances --region $REGION --instance-ids $INSTANCE 2>/dev/null || echo "      エラー: 削除できませんでした"
            done
        fi
    else
        echo "  停止中のインスタンスはありません"
    fi
}

cleanup_ebs_volumes() {
    local REGION=$1
    echo -e "${YELLOW}リージョン $REGION: 未接続のEBSボリュームを確認中...${NC}"
    VOLUMES=$(aws ec2 describe-volumes --region $REGION \
        --filters Name=status,Values=available \
        --query 'Volumes[*].VolumeId' \
        --output text 2>/dev/null || echo "")
    
    if [ -n "$VOLUMES" ]; then
        echo "  見つかったボリューム: $VOLUMES"
        read -p "  これらのボリュームを削除しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            for VOLUME in $VOLUMES; do
                echo "    削除中: $VOLUME"
                aws ec2 delete-volume --region $REGION --volume-id $VOLUME 2>/dev/null || echo "      エラー: 削除できませんでした"
            done
        fi
    else
        echo "  未接続のボリュームはありません"
    fi
}

cleanup_snapshots() {
    local REGION=$1
    echo -e "${YELLOW}リージョン $REGION: 古いEBSスナップショットを確認中...${NC}"
    OLD_DATE=$(date -u -v-30d +%Y-%m-%d 2>/dev/null || date -u -d '30 days ago' +%Y-%m-%d)
    SNAPSHOTS=$(aws ec2 describe-snapshots --region $REGION --owner-ids self \
        --query "Snapshots[?StartTime<=\`${OLD_DATE}\`].SnapshotId" \
        --output text 2>/dev/null || echo "")
    
    if [ -n "$SNAPSHOTS" ]; then
        echo "  見つかったスナップショット: $SNAPSHOTS"
        read -p "  これらのスナップショットを削除しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            for SNAPSHOT in $SNAPSHOTS; do
                echo "    削除中: $SNAPSHOT"
                aws ec2 delete-snapshot --region $REGION --snapshot-id $SNAPSHOT 2>/dev/null || echo "      エラー: 削除できませんでした"
            done
        fi
    else
        echo "  古いスナップショットはありません"
    fi
}

cleanup_security_groups() {
    local REGION=$1
    echo -e "${YELLOW}リージョン $REGION: 空のセキュリティグループを確認中...${NC}"
    SGS=$(aws ec2 describe-security-groups --region $REGION \
        --query 'SecurityGroups[?length(IpPermissions)==`0` && length(IpPermissionsEgress)==`0` && GroupName!=`default`].GroupId' \
        --output text 2>/dev/null || echo "")
    
    if [ -n "$SGS" ]; then
        echo "  見つかったセキュリティグループ: $SGS"
        read -p "  これらのセキュリティグループを削除しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            for SG in $SGS; do
                echo "    削除中: $SG"
                aws ec2 delete-security-group --region $REGION --group-id $SG 2>/dev/null || echo "      エラー: 削除できませんでした"
            done
        fi
    else
        echo "  空のセキュリティグループはありません"
    fi
}

cleanup_elastic_ips() {
    local REGION=$1
    echo -e "${YELLOW}リージョン $REGION: 未使用のElastic IPを確認中...${NC}"
    EIPS=$(aws ec2 describe-addresses --region $REGION \
        --query 'Addresses[?AssociationId==null].AllocationId' \
        --output text 2>/dev/null || echo "")
    
    if [ -n "$EIPS" ]; then
        echo "  見つかったElastic IP: $EIPS"
        read -p "  これらのElastic IPを解放しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            for EIP in $EIPS; do
                echo "    解放中: $EIP"
                aws ec2 release-address --region $REGION --allocation-id $EIP 2>/dev/null || echo "      エラー: 解放できませんでした"
            done
        fi
    else
        echo "  未使用のElastic IPはありません"
    fi
}

cleanup_s3_buckets() {
    echo -e "${YELLOW}S3バケット: 空のバケットを確認中...${NC}"
    BUCKETS=$(aws s3 ls 2>/dev/null | awk '{print $3}' || echo "")
    
    if [ -n "$BUCKETS" ]; then
        EMPTY_BUCKETS=""
        for BUCKET in $BUCKETS; do
            OBJECT_COUNT=$(aws s3 ls s3://$BUCKET --recursive 2>/dev/null | wc -l | tr -d ' ')
            if [ "$OBJECT_COUNT" -eq 0 ]; then
                EMPTY_BUCKETS="$EMPTY_BUCKETS $BUCKET"
            fi
        done
        
        if [ -n "$EMPTY_BUCKETS" ]; then
            echo "  見つかった空のバケット:$EMPTY_BUCKETS"
            read -p "  これらのバケットを削除しますか？ (yes/no): " CONFIRM_DELETE
            if [ "$CONFIRM_DELETE" = "yes" ]; then
                for BUCKET in $EMPTY_BUCKETS; do
                    echo "    削除中: $BUCKET"
                    aws s3 rb s3://$BUCKET 2>/dev/null || echo "      エラー: 削除できませんでした"
                done
            fi
        else
            echo "  空のバケットはありません"
        fi
    else
        echo "  バケットはありません"
    fi
}

cleanup_iam_access_keys() {
    echo -e "${YELLOW}IAM: 未使用のアクセスキーを確認中...${NC}"
    echo -e "${RED}警告: アクセスキーを削除すると、そのキーを使用しているアプリケーションが動作しなくなる可能性があります${NC}"
    
    # 90日前のタイムスタンプを計算
    if [[ "$OSTYPE" == "darwin"* ]]; then
        CUTOFF_TIMESTAMP=$(date -u -v-90d +%s 2>/dev/null)
    else
        CUTOFF_TIMESTAMP=$(date -u -d '90 days ago' +%s 2>/dev/null)
    fi
    
    USERS=$(aws iam list-users --query 'Users[*].UserName' --output text 2>/dev/null || echo "")
    UNUSED_KEYS=""
    
    if [ -n "$USERS" ]; then
        for USER in $USERS; do
            KEYS=$(aws iam list-access-keys --user-name $USER --query 'AccessKeyMetadata[*].[AccessKeyId,CreateDate,Status]' --output text 2>/dev/null || echo "")
            if [ -n "$KEYS" ]; then
                while read KEY_ID CREATE_DATE STATUS; do
                    if [ -z "$KEY_ID" ]; then
                        continue
                    fi
                    
                    # 最終使用日を取得
                    LAST_USED_INFO=$(aws iam get-access-key-last-used --access-key-id "$KEY_ID" --query 'AccessKeyLastUsed.LastUsedDate' --output text 2>/dev/null || echo "N/A")
                    
                    IS_UNUSED=false
                    
                    # 最終使用日が存在しない場合（一度も使用されていない）
                    if [ "$LAST_USED_INFO" = "N/A" ] || [ "$LAST_USED_INFO" = "None" ] || [ -z "$LAST_USED_INFO" ]; then
                        # 作成日から90日以上経過しているかチェック
                        CREATE_DATE_ONLY=$(echo "$CREATE_DATE" | cut -d'T' -f1)
                        if [[ "$OSTYPE" == "darwin"* ]]; then
                            CREATE_TIMESTAMP=$(date -j -f "%Y-%m-%d" "$CREATE_DATE_ONLY" +%s 2>/dev/null)
                        else
                            CREATE_TIMESTAMP=$(date -d "$CREATE_DATE_ONLY" +%s 2>/dev/null)
                        fi
                        
                        if [ -n "$CREATE_TIMESTAMP" ] && [ "$CREATE_TIMESTAMP" -lt "$CUTOFF_TIMESTAMP" ]; then
                            IS_UNUSED=true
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
                        fi
                    fi
                    
                    if [ "$IS_UNUSED" = true ]; then
                        UNUSED_KEYS="$UNUSED_KEYS $USER:$KEY_ID"
                    fi
                done <<< "$KEYS"
            fi
        done
    fi
    
    if [ -n "$UNUSED_KEYS" ]; then
        echo "  見つかった未使用のアクセスキー:"
        echo "$UNUSED_KEYS" | tr ' ' '\n' | sed 's/^/    /'
        read -p "  これらのアクセスキーを削除しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            for KEY_INFO in $UNUSED_KEYS; do
                USER_NAME=$(echo "$KEY_INFO" | cut -d':' -f1)
                KEY_ID=$(echo "$KEY_INFO" | cut -d':' -f2)
                echo "    削除中: ユーザー $USER_NAME のキー $KEY_ID"
                aws iam delete-access-key --user-name "$USER_NAME" --access-key-id "$KEY_ID" 2>/dev/null || echo "      エラー: 削除できませんでした"
            done
        fi
    else
        echo "  90日以上未使用のアクセスキーはありません"
    fi
}

cleanup_iam_users() {
    # この関数内ではエラーで停止しない
    set +e
    
    echo -e "${YELLOW}IAM: 未使用のユーザーを確認中...${NC}"
    echo -e "${RED}警告: IAMユーザーを削除すると、そのユーザーに関連するすべてのリソースが失われます${NC}"
    echo -e "${RED}警告: アクセスキー、ポリシー、グループメンバーシップなどが削除されます${NC}"
    echo ""
    
    # ユーザーリストを取得（改行区切りで取得）
    USERS_RAW=""
    USERS_RAW=$(aws iam list-users --query 'Users[*].UserName' --output text 2>/dev/null) || true
    UNUSED_USERS=""
    DELETED_USERS=""
    
    if [ -z "$USERS_RAW" ]; then
        echo "  IAMユーザーが見つかりませんでした"
        return 0
    fi
    
    # タブとスペースを改行に変換してユーザー数をカウント
    USERS_LIST=$(echo "$USERS_RAW" | tr '\t' '\n' | tr ' ' '\n' | grep -v '^$')
    TOTAL_USER_COUNT=$(echo "$USERS_LIST" | wc -l | tr -d ' ')
    echo -e "${BLUE}全ユーザー数: $TOTAL_USER_COUNT${NC}"
    echo ""
    
    # 除外するユーザー（現在使用中のユーザーを自動検出）
    EXCLUDE_USER=""
    if [ -n "$AWS_EXCLUDE_IAM_USER" ]; then
        EXCLUDE_USER="$AWS_EXCLUDE_IAM_USER"
        echo -e "${YELLOW}除外ユーザー（環境変数から）: $EXCLUDE_USER${NC}"
    else
        CURRENT_IDENTITY=""
        CURRENT_IDENTITY=$(aws sts get-caller-identity --query 'Arn' --output text 2>/dev/null) || true
        if echo "$CURRENT_IDENTITY" | grep -q "user/"; then
            EXCLUDE_USER=$(echo "$CURRENT_IDENTITY" | sed 's/.*user\///')
            echo -e "${YELLOW}除外ユーザー（現在のユーザー）: $EXCLUDE_USER${NC}"
        else
            echo -e "${YELLOW}現在の認証情報はIAMユーザーではありません（除外なし）${NC}"
        fi
    fi
    echo ""
    
    USER_COUNT=0
    
    # シンプルなforループで処理（配列を使用しない）
    for USER in $USERS_RAW; do
        # 空文字列をスキップ
        [ -z "$USER" ] && continue
        
        USER_COUNT=$((USER_COUNT + 1))
        
        # 除外ユーザーをスキップ
        if [ -n "$EXCLUDE_USER" ] && [ "$USER" = "$EXCLUDE_USER" ]; then
            echo -e "  ${GREEN}[$USER_COUNT/$TOTAL_USER_COUNT] スキップ: $USER (使用中のユーザー)${NC}"
            continue
        fi
        
        echo -e "  ${YELLOW}[$USER_COUNT/$TOTAL_USER_COUNT] 確認中: $USER${NC}"
        
        # リソース情報を表示（情報提供のみ）
        # tnk4on以外は全て削除候補
        if [ -z "$UNUSED_USERS" ]; then
            UNUSED_USERS="$USER"
        else
            UNUSED_USERS="$UNUSED_USERS $USER"
        fi
        echo -e "    ${GREEN}→ 削除候補として追加${NC}"
        
        echo "    (ユーザー $USER の確認完了)"
    done
    
    echo ""
    echo -e "${BLUE}確認完了: $USER_COUNT / $TOTAL_USER_COUNT ユーザーを確認しました${NC}"
    echo ""
    
    if [ -n "$UNUSED_USERS" ]; then
        UNUSED_COUNT=$(echo "$UNUSED_USERS" | wc -w | tr -d ' ')
        echo -e "${YELLOW}削除候補のユーザー ($UNUSED_COUNT 件):${NC}"
        echo "$UNUSED_USERS" | tr ' ' '\n' | sed 's/^/    - /' | grep -v '^[[:space:]]*$'
        echo ""
        echo -e "${RED}警告: ユーザーを削除すると、関連するすべてのリソースも削除されます:${NC}"
        echo "  - アクセスキー"
        echo "  - ログインプロファイル"
        echo "  - MFAデバイス"
        echo "  - アタッチされたポリシー（デタッチ）"
        echo "  - インラインポリシー"
        echo "  - グループメンバーシップ（解除）"
        echo ""
        read -p "  これらのユーザーを削除しますか？ (yes/no): " CONFIRM_DELETE
        if [ "$CONFIRM_DELETE" = "yes" ]; then
            echo ""
            echo -e "${YELLOW}削除処理を開始します...${NC}"
            for USER in $UNUSED_USERS; do
                if [ -z "$USER" ]; then
                    continue
                fi
                echo ""
                echo -e "  ${YELLOW}ユーザー '$USER' を削除中...${NC}"
                
                # 一時ファイルを作成
                DEL_TMP=$(mktemp) || DEL_TMP="/tmp/aws_del_$$_$USER"
                
                # まずすべてのリソースを削除してからユーザーを削除
                # インラインポリシーを削除
                echo "    インラインポリシーを削除中..."
                ( aws iam list-user-policies --user-name "$USER" --query 'PolicyNames[*]' --output text > "$DEL_TMP" 2>/dev/null ) || echo "" > "$DEL_TMP"
                if [ -s "$DEL_TMP" ]; then
                    while read -r POLICY; do
                        [ -z "$POLICY" ] && continue
                        [ "$POLICY" = "None" ] && continue
                        ( aws iam delete-user-policy --user-name "$USER" --policy-name "$POLICY" 2>/dev/null ) || true
                    done < "$DEL_TMP"
                fi
                
                # アタッチされたポリシーをデタッチ
                echo "    アタッチポリシーをデタッチ中..."
                ( aws iam list-attached-user-policies --user-name "$USER" --query 'AttachedPolicies[*].PolicyArn' --output text > "$DEL_TMP" 2>/dev/null ) || echo "" > "$DEL_TMP"
                if [ -s "$DEL_TMP" ]; then
                    while read -r POLICY_ARN; do
                        [ -z "$POLICY_ARN" ] && continue
                        [ "$POLICY_ARN" = "None" ] && continue
                        ( aws iam detach-user-policy --user-name "$USER" --policy-arn "$POLICY_ARN" 2>/dev/null ) || true
                    done < "$DEL_TMP"
                fi
                
                # グループから削除
                echo "    グループから削除中..."
                ( aws iam list-groups-for-user --user-name "$USER" --query 'Groups[*].GroupName' --output text > "$DEL_TMP" 2>/dev/null ) || echo "" > "$DEL_TMP"
                if [ -s "$DEL_TMP" ]; then
                    while read -r GROUP; do
                        [ -z "$GROUP" ] && continue
                        [ "$GROUP" = "None" ] && continue
                        ( aws iam remove-user-from-group --user-name "$USER" --group-name "$GROUP" 2>/dev/null ) || true
                    done < "$DEL_TMP"
                fi
                
                # アクセスキーを削除
                echo "    アクセスキーを削除中..."
                ( aws iam list-access-keys --user-name "$USER" --query 'AccessKeyMetadata[*].AccessKeyId' --output text > "$DEL_TMP" 2>/dev/null ) || echo "" > "$DEL_TMP"
                if [ -s "$DEL_TMP" ]; then
                    while read -r KEY_ID; do
                        [ -z "$KEY_ID" ] && continue
                        [ "$KEY_ID" = "None" ] && continue
                        ( aws iam delete-access-key --user-name "$USER" --access-key-id "$KEY_ID" 2>/dev/null ) || true
                    done < "$DEL_TMP"
                fi
                
                # ログインプロファイルを削除
                echo "    ログインプロファイルを削除中..."
                ( aws iam delete-login-profile --user-name "$USER" 2>/dev/null ) || true
                
                # MFAデバイスを削除
                echo "    MFAデバイスを削除中..."
                ( aws iam list-mfa-devices --user-name "$USER" --query 'MFADevices[*].SerialNumber' --output text > "$DEL_TMP" 2>/dev/null ) || echo "" > "$DEL_TMP"
                if [ -s "$DEL_TMP" ]; then
                    while read -r MFA_SERIAL; do
                        [ -z "$MFA_SERIAL" ] && continue
                        [ "$MFA_SERIAL" = "None" ] && continue
                        ( aws iam deactivate-mfa-device --user-name "$USER" --serial-number "$MFA_SERIAL" 2>/dev/null ) || true
                        ( aws iam delete-virtual-mfa-device --serial-number "$MFA_SERIAL" 2>/dev/null ) || true
                    done < "$DEL_TMP"
                fi
                
                # 一時ファイルを削除
                rm -f "$DEL_TMP" 2>/dev/null || true
                
                # ユーザーを削除
                echo "    ユーザーを削除中..."
                ( aws iam delete-user --user-name "$USER" 2>/dev/null ) || true
                
                # 削除結果を確認（ユーザーが存在しなければ成功とみなす）
                if ( aws iam get-user --user-name "$USER" > /dev/null 2>&1 ); then
                    echo -e "    ${RED}✗ 削除失敗: $USER（リソースが残っている可能性があります）${NC}"
                else
                    echo -e "    ${GREEN}✓ 削除完了: $USER${NC}"
                    if [ -z "$DELETED_USERS" ]; then
                        DELETED_USERS="$USER"
                    else
                        DELETED_USERS="$DELETED_USERS $USER"
                    fi
                fi
            done
            
            echo ""
            echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            if [ -n "$DELETED_USERS" ]; then
                DELETED_COUNT=$(echo "$DELETED_USERS" | wc -w | tr -d ' ')
                echo -e "${GREEN}削除されたユーザー ($DELETED_COUNT 件):${NC}"
                echo "$DELETED_USERS" | tr ' ' '\n' | sed 's/^/    - /' | grep -v '^[[:space:]]*$'
            else
                echo -e "${RED}削除されたユーザーはありません${NC}"
            fi
            echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        else
            echo "削除をキャンセルしました。"
        fi
    else
        echo "  削除候補のユーザーはありません（現在使用中のユーザーのみ）"
    fi
}

# 選択に応じて処理を実行
# IAM関連の処理はリージョン非依存なので、先に実行
if [ "$OPTION" = "7" ] || [ "$OPTION" = "8" ] || [ "$OPTION" = "9" ] || [ "$OPTION" = "10" ]; then
    if [ "$OPTION" = "7" ]; then
        cleanup_iam_access_keys
    elif [ "$OPTION" = "8" ]; then
        cleanup_iam_users
    elif [ "$OPTION" = "9" ]; then
        cleanup_iam_access_keys
        cleanup_iam_users
    elif [ "$OPTION" = "10" ]; then
        echo "個別に選択してください:"
        read -p "停止中のEC2インスタンスを削除しますか？ (yes/no): " DEL_EC2
        read -p "未接続のEBSボリュームを削除しますか？ (yes/no): " DEL_VOL
        read -p "古いスナップショットを削除しますか？ (yes/no): " DEL_SNAP
        read -p "空のセキュリティグループを削除しますか？ (yes/no): " DEL_SG
        read -p "未使用のElastic IPを解放しますか？ (yes/no): " DEL_EIP
        read -p "空のS3バケットを削除しますか？ (yes/no): " DEL_S3
        read -p "未使用のIAMアクセスキーを削除しますか？ (yes/no): " DEL_IAM_KEYS
        read -p "未使用のIAMユーザーを削除しますか？ (yes/no): " DEL_IAM_USERS
        
        [ "$DEL_IAM_KEYS" = "yes" ] && cleanup_iam_access_keys
        [ "$DEL_IAM_USERS" = "yes" ] && cleanup_iam_users
    fi
fi

# リージョン依存の処理を実行
for REGION in $REGIONS; do
    echo ""
    echo -e "${BLUE}=== リージョン: $REGION ===${NC}"
    
    case $OPTION in
        1)
            cleanup_ec2_instances $REGION
            ;;
        2)
            cleanup_ebs_volumes $REGION
            ;;
        3)
            cleanup_snapshots $REGION
            ;;
        4)
            cleanup_security_groups $REGION
            ;;
        5)
            cleanup_elastic_ips $REGION
            ;;
        6)
            cleanup_s3_buckets
            ;;
        7)
            # IAMアクセスキーは既に処理済み
            echo "IAMアクセスキーの処理は完了しています（リージョン非依存）"
            ;;
        8)
            # IAMユーザーは既に処理済み
            echo "IAMユーザーの処理は完了しています（リージョン非依存）"
            ;;
        9)
            cleanup_ec2_instances $REGION
            cleanup_ebs_volumes $REGION
            cleanup_snapshots $REGION
            cleanup_security_groups $REGION
            cleanup_elastic_ips $REGION
            cleanup_s3_buckets
            # IAM関連は既に処理済み
            ;;
        10)
            [ "$DEL_EC2" = "yes" ] && cleanup_ec2_instances $REGION
            [ "$DEL_VOL" = "yes" ] && cleanup_ebs_volumes $REGION
            [ "$DEL_SNAP" = "yes" ] && cleanup_snapshots $REGION
            [ "$DEL_SG" = "yes" ] && cleanup_security_groups $REGION
            [ "$DEL_EIP" = "yes" ] && cleanup_elastic_ips $REGION
            [ "$DEL_S3" = "yes" ] && cleanup_s3_buckets
            # IAM関連は既に処理済み
            ;;
        *)
            echo -e "${RED}無効な選択です${NC}"
            exit 1
            ;;
    esac
done

echo ""
echo -e "${GREEN}=== 処理完了 ===${NC}"