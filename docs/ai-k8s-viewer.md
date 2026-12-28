# AIによるproductionの参照

AIからproductionのPodやリリースの状態を参照するMCPサーバー（[manifests/ai-k8s-viewer](../manifests/ai-k8s-viewer)）の文書。構成と手順は、infraリポジトリの [AI 用の MCP サーバー構築](https://github.com/kuroweb/infra/blob/master/docs/setup/ai-viewers.md#ai-k8s-viewer) にある。

## 設定を変えるときの注意

- [rbac.yaml](../manifests/ai-k8s-viewer/rbac.yaml) に、変更の操作、Secret、ほかのnamespaceの権限を足さない。認証がなく、`rbac.yaml` で許した範囲は、内部ネットワーク上の端末から誰でも使える。今は `price-monitoring-production` と `curio-production` の参照と、`argocd` にあるこの2つのApplicationの参照だけを許している
