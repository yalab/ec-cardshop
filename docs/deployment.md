# GCP へのデプロイ

> この手順はまだ実際の GCP プロジェクトで実行していません。構成は検証 (`tofu validate`) と、本番イメージをローカルで動かすところまで確認しています。

## 作られるもの

Cloud Run (サービスとマイグレーション用ジョブ)、Cloud SQL (PostgreSQL 17)、Cloud Storage、Secret Manager、Artifact Registry、GitHub Actions 用の Workload Identity。

常時 1 台の Cloud Run と共有コアの Cloud SQL で、月額はおおよそ 1〜1.5 万円の見込みです。これは概算なので、[料金計算ツール](https://cloud.google.com/products/calculator) で確認してください。`db-f1-micro` には SLA がありません。

## 手順

必要なもの: 課金が有効な GCP プロジェクト、`gcloud`、Terraform 1.8 以上または OpenTofu。

```sh
gcloud auth application-default login
cd infra
cat > terraform.tfvars <<'VARS'
project_id        = "YOUR_PROJECT_ID"
github_repository = "OWNER/REPO"
VARS
terraform init

# 1. 先に Rails のマスターキー用のシークレットを作り、値を入れる
terraform apply -target=google_secret_manager_secret.master_key
gcloud secrets versions add ec-cardshop-rails-master-key --project YOUR_PROJECT_ID --data-file=../config/master.key

# 2. 残りを作る
terraform apply
```

`config/master.key` は Git に入っていません。安全な場所にも保管してください。

Terraform の state には DB のパスワードが含まれます。チームで使う場合は `versions.tf` の GCS backend を有効にしてください。

### GitHub の設定

Settings → Secrets and variables → Actions → Variables に次を登録します。値は `terraform output` で確認できます。

- `GCP_PROJECT_ID`
- `GCP_WORKLOAD_IDENTITY_PROVIDER`
- `GCP_DEPLOY_SERVICE_ACCOUNT`

Actions の **Deploy** を手動で実行します。イメージのビルド、マイグレーション、公開の順に進みます。

### 管理者の作成

パスワードをジョブの引数に残さないように、手元から Cloud SQL Auth Proxy 経由で作ります。

```sh
cloud-sql-proxy YOUR_PROJECT_ID:asia-northeast1:ec-cardshop-db --port 6543   # 別の端末で起動

read -s ADMIN_PASSWORD && export ADMIN_PASSWORD
DB_PASSWORD="$(gcloud secrets versions access latest --secret ec-cardshop-db-password --project YOUR_PROJECT_ID)" \
  RAILS_ENV=production DB_HOST=127.0.0.1 DB_PORT=6543 DB_USER=ec_cardshop \
  ACTIVE_STORAGE_SERVICE=local ADMIN_EMAIL=you@example.com bin/rails admin:create
```

### 独自ドメイン

`custom_domain` を設定して `terraform apply` し、ドメインの割り当て (ロードバランサーまたは Cloud Run のドメインマッピング) は別途行います。
