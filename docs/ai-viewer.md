# AIによるproductionの参照

手元のClaude Codeから、productionのPodやリリースの状態をMCPで参照する。クラスタ内で [kubernetes-mcp-server](https://github.com/containers/kubernetes-mcp-server) を動かす。マニフェストは [manifests/ai-viewer](../manifests/ai-viewer) にある。

過去のログの検索は [VictoriaLogs](logging.md#mcp接続)、Podの状態や直前のログはこのMCPを使う。

- [できること](#できること)
- [導入](#導入)
- [動作確認](#動作確認)
- [やめ方](#やめ方)

## できること

| namespace | 参照できるもの |
| --- | --- |
| `price-monitoring-production`、`curio-production` | Pod、Podのログ、Event、Service、EndpointSlice、Ingress、PVC、Deployment、ReplicaSet、Job、CronJob |
| `argocd` | Application `price-monitoring-production` と `curio-production` の同期状態 |

変更の操作、Secret、ほかのnamespaceは、ServiceAccountの権限で拒否する。

## 導入

1. Macでパスワードを決め、Secretに入れる値を表示する

   ```sh
   password=$(openssl rand -hex 32)
   printf 'ai-viewer:%s\n' "$(printf %s "$password" | openssl passwd -apr1 -stdin)"
   ```

2. master-1でnamespaceを作る

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/ai-viewer/namespace.yaml
   ```

3. k8s-secretに次のSecretを置き、`ai-viewer` に反映する。Secretが無い間は、すべてのリクエストが503になる

   | Secret | キー | 内容 |
   | --- | --- | --- |
   | `ai-viewer-basic-auth` | `auth` | 1で表示した行 |

4. master-1でApplicationを作る

   ```sh
   kubectl apply -f manifests/applications/ai-viewer.yaml
   ```

5. 1と同じシェルで、Claude Codeに登録する

   ```sh
   claude mcp add --scope user --transport http ai-viewer https://ai-viewer.kuroweb.net/mcp \
     --header "Authorization: Basic $(printf %s "ai-viewer:$password" | base64 | tr -d '\n')"
   ```

パスワードを変えるときは、1、3、5をやり直す。登録済みの設定は、先に `claude mcp remove --scope user ai-viewer` で消す。

## 動作確認

1. master-1で、Applicationが `Synced` / `Healthy`、Certificateが `READY: True` になっている

   ```sh
   kubectl get application ai-viewer -n argocd
   kubectl get pods,certificate -n ai-viewer
   ```

2. Macで、認証なしのリクエストが401になり、`ai-viewer` が `Connected` になる

   ```sh
   curl -s -o /dev/null -w '%{http_code}\n' -X POST https://ai-viewer.kuroweb.net/mcp
   claude mcp list
   ```

3. Claude Codeに「curioのproductionのPodと、Argo CDの同期状態を見て」と頼み、結果が返る

## やめ方

1. Macで登録を消す

   ```sh
   claude mcp remove --scope user ai-viewer
   ```

2. master-1でApplicationとリソースを消す

   ```sh
   kubectl delete application ai-viewer -n argocd
   kubectl delete namespace ai-viewer
   for ns in price-monitoring-production curio-production argocd; do
     kubectl delete role,rolebinding ai-viewer -n "$ns"
   done
   ```
