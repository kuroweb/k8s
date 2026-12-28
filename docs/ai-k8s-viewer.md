# AIによるproductionの参照

手元のClaude Codeから、productionのPodやリリースの状態をMCPで参照する。クラスタ内で [kubernetes-mcp-server](https://github.com/containers/kubernetes-mcp-server) を動かす。マニフェストは [manifests/ai-k8s-viewer](../manifests/ai-k8s-viewer) にある。

Podの状態や直前のログはこのMCP、過去のログの検索は [ai-logs-viewer](ai-logs-viewer.md)、DBの中身は [ai-db-viewer](ai-db-viewer.md) を使う。

- [できること](#できること)
- [導入](#導入)
- [動作確認](#動作確認)
- [削除手順](#削除手順)

## できること

| namespace | 参照できるもの |
| --- | --- |
| `price-monitoring-production`、`curio-production` | Pod、Podのログ、Event、Service、EndpointSlice、Ingress、PVC、Deployment、ReplicaSet、Job、CronJob |
| `argocd` | Application `price-monitoring-production` と `curio-production` の同期状態 |

変更の操作、Secret、ほかのnamespaceは、ServiceAccountの権限で拒否する。

接続はHTTPS Ingress（内部ネットワークのみ・認証なし）。認証がないため、内部ネットワーク上の端末からは誰でも上の範囲を読める。

## 導入

1. master-1でApplicationを作る

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/applications/ai-k8s-viewer.yaml
   ```

2. MacでClaude Codeに登録する

   ```sh
   claude mcp add --scope user --transport http ai-k8s-viewer https://ai-k8s-viewer.kuroweb.net/mcp
   ```

## 動作確認

1. master-1で、Applicationが `Synced` / `Healthy`、Certificateが `READY: True` になっている

   ```sh
   kubectl get application ai-k8s-viewer -n argocd
   kubectl get pods,certificate -n ai-k8s-viewer
   ```

2. Macで、`ai-k8s-viewer` が `Connected` になる

   ```sh
   claude mcp list
   ```

3. Claude Codeに「curioのproductionのPodと、Argo CDの同期状態を見て」と頼み、結果が返る

## 削除手順

1. Macで登録を消す

   ```sh
   claude mcp remove --scope user ai-k8s-viewer
   ```

2. master-1でApplicationとリソースを消す

   ```sh
   kubectl delete application ai-k8s-viewer -n argocd
   kubectl delete namespace ai-k8s-viewer
   for ns in price-monitoring-production curio-production argocd; do
     kubectl delete role,rolebinding ai-k8s-viewer -n "$ns"
   done
   ```
