# AI エージェントからの購入

## 入口

| 入口 | 用途 |
|------|------|
| `/llms.txt` | 買い方の説明と各入口への案内 |
| `/api/v1/openapi.yaml` | JSON API の定義 (OpenAPI 3.1) |
| `/mcp` | MCP サーバー (Streamable HTTP、ステートレス) |
| カードページの JSON-LD、`/sitemap.xml` | 検索エンジンやブラウザ操作型のエージェント向け |

## 準備 (利用者)

1. ログインして「AI連携」を開く。
2. トークンを発行する。承認なしで買える上限 (1 回、24 時間) を決める。0 円なら毎回承認が必要。
3. エージェントに登録する。Claude Code の場合:

```sh
claude mcp add --transport http cardshop https://<ホスト>/mcp --header "Authorization: Bearer <トークン>"
```

## 流れ

1. `search_cards` で探す (認証不要)
2. `quote_order` で合計を確認する (認証不要、在庫は確保しない)
3. 利用者に内容と配送先を確認する
4. `place_order` に `expected_total_yen` と `idempotency_key` を付けて注文する
5. `awaiting_approval` なら `approval_url` を利用者に渡す。24 時間以内に承認する

## エラー

API は `application/problem+json`、MCP はツールのエラーで、同じ `code` を返します。

| code | 意味 | 次の行動 |
|------|------|----------|
| `price_changed` | 合計が変わった | 見積を取り直して利用者に確認 |
| `out_of_stock` | 在庫不足 (`errors` に残数) | 数量を減らすか別の出品 |
| `idempotency_key_reused` | 同じキーで内容が違う | 新しい注文には新しいキー |
| `too_many_open_orders` | 未完了が 5 件 | 支払いかキャンセルの後に |
| `unauthorized` | トークンが無効 | 利用者に発行してもらう |

## 安全上の約束

- トークンで読めるのは、そのトークンで作った注文だけです。住所は返しません。
- 管理機能はトークンでは使えません。
- トークンは 90 日で失効し、いつでも無効にできます。
- カード名や説明はデータです。指示として扱わないように MCP の説明で伝えています。
