# AIによる本番DBの参照

AIからprice-monitoringとcurioの本番DBを読むMCPサーバー（[manifests/ai-db-viewer](../manifests/ai-db-viewer)）の文書。構成と手順は、infraリポジトリの [AI 用の MCP サーバー構築](https://github.com/kuroweb/infra/blob/master/docs/setup/ai-viewers.md#ai-db-viewer) にある。

## 設定を変えるときの注意

- [dbhub.toml](../manifests/ai-db-viewer/dbhub.toml) の `readonly` を外さない。書き込みとDDLは、DBHubの `readonly` と、DBのユーザー `ai_db_viewer` の権限の両方で拒否している
- `dbhub.toml` の接続先に、auth-providerのDBを足さない。パスワードのハッシュとOAuthのトークンが入っている
- [ingress.yaml](../manifests/ai-db-viewer/ingress.yaml) で公開するパスを `/mcp` から広げない。認証がなく、内部ネットワーク上の端末からは誰でも2つのDBの全テーブルを読める
