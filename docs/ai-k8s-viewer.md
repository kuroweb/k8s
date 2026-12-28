# AIによるproductionの参照

手元のClaude Codeから、productionのPodやリリースの状態をMCPで参照する。クラスタ内で [kubernetes-mcp-server](https://github.com/containers/kubernetes-mcp-server) を動かす。マニフェストは [manifests/ai-k8s-viewer](../manifests/ai-k8s-viewer) にある。

Podの状態や直前のログはこのMCP、過去のログの検索は [ai-logs-viewer](ai-logs-viewer.md)、DBの中身は [ai-db-viewer](ai-db-viewer.md) を使う。

- [手順書](#手順書)
- [できること](#できること)

## 手順書

手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| 導入、動作確認 | [AI 用の MCP サーバー構築](https://github.com/kuroweb/infra/blob/master/docs/setup/ai-viewers.md) |
| 削除 | [AI 用の MCP サーバーの削除](https://github.com/kuroweb/infra/blob/master/docs/operations/ai-viewers-remove.md) |

## できること

| namespace | 参照できるもの |
| --- | --- |
| `price-monitoring-production`、`curio-production` | Pod、Podのログ、Event、Service、EndpointSlice、Ingress、PVC、Deployment、ReplicaSet、Job、CronJob |
| `argocd` | Application `price-monitoring-production` と `curio-production` の同期状態 |

変更の操作、Secret、ほかのnamespaceは、ServiceAccountの権限で拒否する。

接続はHTTPS Ingress（内部ネットワークのみ・認証なし）。認証がないため、内部ネットワーク上の端末からは誰でも上の範囲を読める。
