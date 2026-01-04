# AWSアカウント整理ガイド

このディレクトリには、AWSアカウントの整理を行うためのスクリプトとガイドが含まれています。

## 目次

1. [AWS CLIのインストール](#aws-cliのインストール)
2. [AWS CLIの設定](#aws-cliの設定)
3. [現在の状況確認](#現在の状況確認)
4. [不要なリソースの削除](#不要なリソースの削除)

## AWS CLIのインストール

### macOS (Homebrewを使用)

```bash
brew install awscli
```

### インストール確認

```bash
aws --version
```

## AWS CLIの設定

### 初回設定

```bash
aws configure
```

以下の情報を入力します：
- AWS Access Key ID
- AWS Secret Access Key
- Default region name (例: ap-northeast-1)
- Default output format (例: json)

### プロファイルの確認

```bash
aws configure list-profiles
```

### 特定のプロファイルを使用する場合

```bash
export AWS_PROFILE=your-profile-name
```

## 現在の状況確認

### 全リソースの確認

```bash
./scripts/check-aws-resources.sh
```

このスクリプトは以下の情報を確認します：
- EC2インスタンス
- EBSボリューム
- スナップショット
- S3バケット
- Lambda関数
- RDSインスタンス
- VPC
- セキュリティグループ
- IAMユーザー
- その他の主要なリソース

### コスト確認

```bash
./scripts/check-aws-costs.sh
```

## 不要なリソースの削除

**警告**: リソースの削除は慎重に行ってください。削除前に必ずバックアップを取得してください。

### 削除前の確認

```bash
./scripts/list-resources-for-cleanup.sh
```

### リソースの削除

```bash
./scripts/cleanup-aws-resources.sh
```

このスクリプトは対話形式で、削除するリソースを選択できます。

## S3バケットの確認と削除

### S3バケットの一覧と詳細確認

すべてのS3バケットの概要を確認:

```bash
./scripts/check-s3-buckets.sh
```

特定のバケットの詳細を確認:

```bash
./scripts/inspect-s3-bucket.sh <バケット名>
```

このスクリプトは以下を表示します:
- オブジェクト数と合計サイズ
- バージョニング設定
- 最近のオブジェクト一覧
- バケットの設定情報

### S3バケットの削除

**警告**: バケットを削除すると、すべてのオブジェクトが永久に削除されます。取り消しはできません。

```bash
./scripts/delete-s3-bucket.sh <バケット名>
```

削除前に確認を求められます。確認なしで削除する場合:

```bash
./scripts/delete-s3-bucket.sh <バケット名> --force
```

**注意事項**:
- バージョニングが有効な場合、すべてのバージョンと削除マーカーも削除されます
- バケットが空でない場合、まずすべてのオブジェクトが削除されます
- 削除には時間がかかる場合があります（大量のオブジェクトがある場合）

## セキュリティのベストプラクティス

1. **最小権限の原則**: IAMユーザーには必要最小限の権限のみを付与
2. **アクセスキーのローテーション**: 定期的にアクセスキーを更新
3. **MFAの有効化**: 可能な限り多要素認証を有効化
4. **未使用のリソースの削除**: 定期的に未使用のリソースを確認・削除
5. **コスト監視**: AWS Cost Explorerでコストを定期的に確認

## トラブルシューティング

### 権限エラーが発生する場合

必要なIAMポリシーを確認してください：
- `ReadOnlyAccess` (確認用)
- 各サービスに対する適切な権限 (削除用)

### リージョンの確認

複数のリージョンにリソースがある場合、各リージョンで確認が必要です：

```bash
aws ec2 describe-regions --query 'Regions[].RegionName' --output text
```

