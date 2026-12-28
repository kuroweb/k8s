# AIによる本番DBの参照

手元のClaude Codeから、price-monitoringとcurioの本番DBをMCPで読む。クラスタ内で [DBHub](https://github.com/bytebase/dbhub) を動かす。マニフェストは [manifests/ai-db-viewer](../manifests/ai-db-viewer) にある。

DBの中身はこのMCP、Podやリリースの状態は [ai-k8s-viewer](ai-k8s-viewer.md)、過去のログの検索は [ai-logs-viewer](ai-logs-viewer.md) を使う。

- [手順書](#手順書)
- [できること](#できること)
- [このリポジトリから消す箇所](#このリポジトリから消す箇所)

## 手順書

手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| 導入、動作確認 | [AI 用の MCP サーバー構築](https://github.com/kuroweb/infra/blob/master/docs/setup/ai-viewers.md) |
| 削除 | [AI 用の MCP サーバーの削除](https://github.com/kuroweb/infra/blob/master/docs/operations/ai-viewers-remove.md) |

## できること

| DB | 接続先 | ツール |
| --- | --- | --- |
| price-monitoringの `backend_production`（MySQL 8.0） | `backend-db-service.price-monitoring-production.svc:3306` | `execute_sql_price_monitoring`、`search_objects_price_monitoring` |
| curioの `curio_production`（PostgreSQL 18） | `db-service.curio-production.svc:5432` | `execute_sql_curio`、`search_objects_curio` |

`execute_sql_*` はSELECTなど、データを読むSQLを実行し、`search_objects_*` はテーブルや列を調べる。クエリは10秒、結果は1,000行で打ち切る。

書き込みとDDLは、DBHubの `readonly` と、DBのユーザー `ai_db_viewer` の権限の両方で拒否する。auth-providerのDBには、パスワードのハッシュとOAuthのトークンが入っているため、接続しない。

`ai_db_viewer` のパスワードは、Secret `ai-db-viewer-secret` の `PRICE_MONITORING_DB_PASSWORD` と `CURIO_DB_PASSWORD` に置く。

接続はHTTPS Ingress（内部ネットワークのみ・認証なし）。公開するパスは `/mcp` だけ。認証がないため、内部ネットワーク上の端末からは誰でも2つのDBの全テーブルを読める。読んだ内容はAIモデルの提供元へ送信される。

## このリポジトリから消す箇所

ai-db-viewerを削除するときは、`manifests/ai-db-viewer`、`manifests/applications/ai-db-viewer.yaml`、[network-policy.yaml](../manifests/curio/production/network-policy.yaml) の `ai-db-viewer` への許可、この文書、READMEと [curio.md](curio.md) の案内を消す。
