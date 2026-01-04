# AWSアカウント整理 - クイックスタートガイド

## ステップ1: AWS CLIのインストール

### macOS (Homebrewを使用)

```bash
# Homebrewがインストールされていない場合
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# AWS CLIのインストール
brew install awscli
```

### インストール確認

```bash
aws --version
```

期待される出力例:
```
aws-cli/2.x.x Python/3.x.x Darwin/xx.x.x source/x86_64
```

## ステップ2: AWS認証情報の設定

### 初回設定

```bash
aws configure
```

以下の情報を順に入力します：

1. **AWS Access Key ID**: AWSマネジメントコンソールで取得したアクセスキーID
2. **AWS Secret Access Key**: 対応するシークレットアクセスキー
3. **Default region name**: デフォルトリージョン（例: `ap-northeast-1`）
4. **Default output format**: 出力形式（推奨: `json`）

### アクセスキーの取得方法

1. AWSマネジメントコンソールにログイン
2. 右上のユーザー名をクリック → 「セキュリティ認証情報」
3. 「アクセスキー」セクションで「アクセスキーを作成」
4. アクセスキーIDとシークレットアクセスキーをコピー（シークレットキーは後で確認できません）

### 複数のAWSアカウントを使用する場合

```bash
# プロファイルを作成
aws configure --profile profile-name

# プロファイルを使用
export AWS_PROFILE=profile-name

# または、コマンド実行時に指定
aws s3 ls --profile profile-name
```

## ステップ3: 現在の状況を確認

### アカウント情報の確認

```bash
aws sts get-caller-identity
```

### 全リソースの確認

```bash
cd aws-account-cleanup
./scripts/check-aws-resources.sh
```

このスクリプトは以下を確認します：
- EC2インスタンス（実行中・停止中）
- EBSボリューム（接続中・未接続）
- EBSスナップショット
- S3バケット
- Lambda関数
- RDSインスタンス
- VPCとセキュリティグループ
- IAMユーザーとロール
- CloudFormationスタック

### コストの確認

```bash
./scripts/check-aws-costs.sh
```

**注意**: コスト情報の取得には `ce:GetCostAndUsage` 権限が必要です。

## ステップ4: 削除候補のリソースを確認

```bash
./scripts/list-resources-for-cleanup.sh
```

このスクリプトは以下をリストアップします：
- 停止中のEC2インスタンス
- 未接続のEBSボリューム
- 古いEBSスナップショット（30日以上前）
- 空のセキュリティグループ
- 未使用のElastic IP
- 空のS3バケット
- 未使用のIAMアクセスキー

## ステップ5: 不要なリソースの削除

**⚠️ 警告: リソースの削除は慎重に行ってください！**

### 削除前の確認事項

1. ✅ バックアップが取得されているか
2. ✅ 削除しても問題ないリソースか
3. ✅ 必要なリソースを誤って削除しないか

### 対話形式での削除

```bash
./scripts/cleanup-aws-resources.sh
```

このスクリプトは：
- 削除前に確認を求めます
- リージョンを選択できます
- 削除するリソースタイプを選択できます
- 各リソースごとに個別に確認を求めます

### 削除オプション

1. **停止中のEC2インスタンス**: 完全に削除（terminate）
2. **未接続のEBSボリューム**: 削除
3. **古いEBSスナップショット**: 削除（30日以上前）
4. **空のセキュリティグループ**: 削除（デフォルト以外）
5. **未使用のElastic IP**: 解放
6. **空のS3バケット**: 削除
7. **すべて**: 上記すべてを実行
8. **カスタム選択**: 個別に選択

## トラブルシューティング

### AWS CLIが見つからない

```bash
# パスの確認
which aws

# Homebrewで再インストール
brew reinstall awscli
```

### 認証エラー

```bash
# 認証情報の確認
aws configure list

# 認証情報の再設定
aws configure
```

### 権限エラー

必要なIAMポリシーを確認してください：

- **読み取り専用**: `ReadOnlyAccess`
- **コスト確認**: `ce:GetCostAndUsage`, `ce:GetDimensionValues`
- **削除**: 各サービスに対する適切な削除権限

### リージョンエラー

複数のリージョンにリソースがある場合：

```bash
# 利用可能なリージョンの確認
aws ec2 describe-regions --query 'Regions[].RegionName' --output text

# 特定のリージョンで実行
aws ec2 describe-instances --region us-east-1
```

## 次のステップ

1. **定期的な確認**: 月に1回程度、リソースを確認
2. **コスト監視**: AWS Cost Explorerでコストを監視
3. **タグ付け**: リソースに適切なタグを付与して管理
4. **自動化**: AWS LambdaやEventBridgeで自動クリーンアップを設定

## 参考リンク

- [AWS CLI公式ドキュメント](https://docs.aws.amazon.com/cli/latest/userguide/)
- [AWS Cost Explorer](https://console.aws.amazon.com/cost-management/home)
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)







