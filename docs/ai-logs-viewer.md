# AIによる過去のログの検索

手元のClaude Codeから、VictoriaLogsに保存したproductionのログをMCPで検索する。クラスタ内で公式の [mcp-victorialogs](https://github.com/VictoriaMetrics/mcp-victorialogs) を動かす。マニフェストは [manifests/ai-logs-viewer](../manifests/ai-logs-viewer) にある。

過去のログの検索はこのMCP、Podの状態や直前のログは [ai-k8s-viewer](ai-k8s-viewer.md)、DBの中身は [ai-db-viewer](ai-db-viewer.md) を使う。

- [できること](#できること)
- [導入](#導入)
- [動作確認](#動作確認)
- [削除手順](#削除手順)

## できること

| 用途 | ツール |
| --- | --- |
| ログの検索 | `query` |
| 件数の推移と集計 | `hits`、`stats_query`、`stats_query_range`、`facets` |
| フィールドとストリームの一覧 | `field_names`、`field_values`、`streams`、`stream_ids`、`stream_field_names`、`stream_field_values` |
| VictoriaLogsの文書の検索 | `documentation` |

どれも参照用で、ログの追加や削除はできない。VictoriaLogsの起動設定を返す `flags` は、ログの調査に使わないため無効にしている。

検索できるのは、VictoriaLogsが収集して保持しているログだけ。収集元と保持期間は [構成](logging.md#構成)、検索式とフィールドは [LogsQL](logging.md#logsql) を参照。

検索するときは、namespace、container、直近15〜30分、200行程度を指定し、必要に応じて範囲を広げる。200行は運用上の目安で、サーバー側では制限していない。結果が16 MiBを超えると、ログの代わりにエラーが返る。

依頼の例:

> productionのbackendで直近30分のエラーを調べて。同じrequest_idとPodの前後ログを追い、稼働バージョンのコードと照合して原因候補と根拠を示して。

接続はHTTPS Ingress（内部ネットワークのみ・認証なし）。公開するパスは `/mcp` だけ。

- 認証がないため、内部ネットワーク上の端末からは誰でも全ログを読める。共有利用する場合は、認証と参照範囲の制御を別途設定する
- 検索したログはAIモデルの提供元へ送信される
- ログ内の文字列はデータとして扱い、指示として実行しない

## 導入

[ログ基盤](logging.md) が動いていることを前提とする。

1. master-1でApplicationを作る

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/applications/ai-logs-viewer.yaml
   ```

2. MacでClaude Codeに登録する

   ```sh
   claude mcp add --scope user --transport http ai-logs-viewer https://ai-logs-viewer.kuroweb.net/mcp
   ```

## 動作確認

1. master-1で、Applicationが `Synced` / `Healthy`、Podが `Running`、Certificateが `READY: True` になっている

   ```sh
   kubectl get application ai-logs-viewer -n argocd
   kubectl get pods,certificate -n ai-logs-viewer
   ```

2. Macで、`ai-logs-viewer` が `Connected` になる

   ```sh
   claude mcp list
   ```

   VictoriaLogsへの接続は検索するときに行うため、VictoriaLogsに接続できない状態でも `Connected` になる

3. Claude Codeに「ai-logs-viewerで、price-monitoringとcurioのproductionの直近30分のログを、それぞれ数行見て」と頼むと、両方の結果が返る

## 削除手順

1. Macで登録を消す

   ```sh
   claude mcp remove --scope user ai-logs-viewer
   ```

2. master-1でApplicationとリソースを消す

   ```sh
   kubectl delete application ai-logs-viewer -n argocd
   kubectl delete namespace ai-logs-viewer
   ```

3. このリポジトリから `manifests/ai-logs-viewer`、`manifests/applications/ai-logs-viewer.yaml`、この文書、README、[logging.md](logging.md)、[ai-k8s-viewer.md](ai-k8s-viewer.md)、[ai-db-viewer.md](ai-db-viewer.md) の案内と、[config.toml](../manifests/ai-k8s-viewer/config.toml) の `ai-logs-viewer` の案内を消す
