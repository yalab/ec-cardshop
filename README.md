# ec-cardshop

トレーディングカードの EC サイトです。人がブラウザで買うことも、AI エージェントが API や MCP で買うこともできます。

- Ruby 4.0 / Rails 8.1 / PostgreSQL / Hotwire / Tailwind
- 本番環境: Google Cloud (Cloud Run + Cloud SQL + Cloud Storage)

## ドキュメント

| 文書 | 内容 |
|------|------|
| [docs/design.md](docs/design.md) | 何をどう作ったか、なぜそうしたか、まだ無いもの |
| [docs/ai-purchasing.md](docs/ai-purchasing.md) | AI エージェントからの購入 (API / MCP) |
| [docs/testing.md](docs/testing.md) | テストと mutation test |
| [docs/deployment.md](docs/deployment.md) | GCP へのデプロイ手順 |

## 開発環境

Ruby (`.ruby-version`)、Docker、libvips が必要です。

```sh
docker compose up -d                 # PostgreSQL (localhost:5433)
bin/setup --skip-server
ADMIN_EMAIL=admin@example.com ADMIN_PASSWORD='12文字以上のパスワード' bin/rails admin:create
bin/dev                              # http://localhost:3000
```

管理画面は `/admin` です。`bin/rails db:seed` でサンプルのカードが入ります。

## 確認

```sh
bin/rails test
bin/mutation      # スコアが 85% 未満なら失敗
bin/rubocop
bin/brakeman
```
