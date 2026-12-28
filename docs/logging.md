# ログ収集とAIによる調査

productionのログを集めるFluent Bit（[fluent-bit.yaml](../manifests/applications/fluent-bit.yaml)）、保存するVictoriaLogs（[victoria-logs.yaml](../manifests/applications/victoria-logs.yaml)）、AIから検索するMCPサーバー（[manifests/ai-logs-viewer](../manifests/ai-logs-viewer)）の文書。構成と手順は、infraリポジトリの [本番ログの検索](https://github.com/kuroweb/infra/blob/master/docs/operations/logging-search.md) にある。

## 設定を変えるときの注意

- 認証がなく、内部ネットワーク上の端末から誰でも、収集した全ログを読める
- `victoria-logs.yaml` のIngressで公開するパスを `/select`（検索）から広げない。`/insert`（取り込み）と、削除・管理のAPIを、認証なしで開くことになる
- ai-logs-viewerの [ingress.yaml](../manifests/ai-logs-viewer/ingress.yaml) で公開するパスを `/mcp` から広げない。こちらも認証がなく、公開したパスは内部ネットワーク上の端末から誰でも使える
- `victoria-logs.yaml` の `retentionDiskSpaceUsage`（14 GiB）を、PVCの容量（20 GiB）に近づけない。容量による削除は日単位で行われ、直近2日分は保持されるため、14 GiBを超えることがある
- Fluent BitとVictoriaLogsの設定は、Applicationに埋め込んだHelm valuesで管理する。マージしただけでは反映されないので、master-1で `kubectl apply` する。Argo CD配下のConfigMapやStatefulSetを直接変更しても、selfHealで元に戻る
- Fluent BitとVictoriaLogsのApplicationは `prune: false` なので、Applicationやファイルを削除しても配下のリソースは消えない
