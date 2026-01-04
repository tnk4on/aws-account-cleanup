# AWS Config とは

## 概要

AWS Config は、AWSリソースの設定変更を記録・監視するサービスです。コンプライアンス要件に基づいてリソースの設定を評価し、設定変更の履歴を追跡できます。

## 主な機能

1. **設定の記録**: AWSリソースの設定変更を自動的に記録
2. **コンプライアンス評価**: カスタムルールに基づいてリソースの設定を評価
3. **変更履歴**: リソースの設定変更履歴を追跡
4. **通知**: 設定変更やコンプライアンス違反を通知

## 課金の仕組み

AWS Config は以下の項目で課金されます：

1. **Configuration Items (設定項目) の記録**
   - リージョンごとに、記録された設定項目の数に応じて課金
   - 最初の100,000件/月: 無料
   - 100,001件以上: $0.003/件

2. **Config Rules (設定ルール) の評価**
   - カスタムルールやマネージドルールの評価回数に応じて課金
   - 最初の250,000件/月: 無料
   - 250,001件以上: $0.001/評価

3. **Conformance Packs (準拠パック)**
   - 準拠パックの評価回数に応じて課金

## 課金が発生する主な原因

1. **多くのリソースを監視している**: EC2インスタンス、S3バケット、セキュリティグループなど、多くのリソースを監視している場合
2. **頻繁な設定変更**: リソースの設定が頻繁に変更される場合
3. **Config Rules の評価**: 多くのルールが設定され、頻繁に評価されている場合

## 確認方法

### 1. AWS Config が有効かどうか確認

```bash
aws configservice describe-configuration-recorders
```

### 2. 記録されているリソースの種類を確認

```bash
aws configservice describe-configuration-recorder-status
```

### 3. Config Rules を確認

```bash
aws configservice describe-config-rules
```

### 4. コストを確認

```bash
./scripts/check-aws-costs.sh
```

## 無効化方法

AWS Config が不要な場合（開発環境や個人アカウントなど）、以下の手順で無効化できます：

### 手順1: Config Rules を削除

```bash
# すべてのConfig Rulesをリストアップ
aws configservice describe-config-rules --query 'ConfigRules[*].ConfigRuleName' --output text

# 各ルールを削除（ルール名を指定）
aws configservice delete-config-rule --config-rule-name <ルール名>
```

### 手順2: Configuration Recorder を停止

```bash
# Configuration Recorderを停止
aws configservice stop-configuration-recorder --configuration-recorder-name default
```

### 手順3: Delivery Channel を削除

```bash
# Delivery Channelを削除
aws configservice delete-delivery-channel --delivery-channel-name default
```

### 手順4: Configuration Recorder を削除

```bash
# Configuration Recorderを削除
aws configservice delete-configuration-recorder --configuration-recorder-name default
```

## 注意事項

⚠️ **AWS Config を無効化する前に確認すべきこと**:

1. **コンプライアンス要件**: 組織やプロジェクトでコンプライアンス要件がある場合、無効化できない可能性があります
2. **セキュリティ監査**: セキュリティ監査のために設定変更履歴が必要な場合
3. **運用要件**: 運用チームが設定変更を追跡する必要がある場合

## コスト削減の代替案

完全に無効化できない場合のコスト削減方法：

1. **監視対象リソースを限定**: 必要なリソースタイプのみを監視
2. **Config Rules の数を減らす**: 不要なルールを削除
3. **評価頻度を調整**: ルールの評価頻度を下げる

## 参考リンク

- [AWS Config の料金](https://aws.amazon.com/jp/config/pricing/)
- [AWS Config のドキュメント](https://docs.aws.amazon.com/config/)







