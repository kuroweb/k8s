# curio の運用

curioのproduction（[manifests/curio](../manifests/curio)）の文書。構成と手順は、infraリポジトリの [curio 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/curio.md) にある。

## 設定を変えるときの注意

- DBを使うPodを足すときは、[network-policy.yaml](../manifests/curio/production/network-policy.yaml) にも足す。DBへ接続できるのを、api、worker、backend-migrateのPodと、AIが本番DBを読む `ai-db-viewer` のPodだけに限っているため、足さないと接続できない。DBを使わないPodには広げない
- `argocd.argoproj.io/sync-wave` の順番を崩さない。DB（指定なしの0）、マイグレーションのJob `backend-migrate`（1）、api、worker、frontend（2）の順に反映する。Jobが失敗すると、api、worker、frontendは前のイメージのまま動き続ける
- Application（[curio-production.yaml](../manifests/applications/curio-production.yaml)）は `prune: true` なので、マニフェストから消したリソースはクラスタからも消える。namespace、DB、PVC、NetworkPolicyは `Prune=false` で残しているので、外さない
- Applicationを削除すると、管理下のリソースも消える。namespaceとPVCは `Delete=false` で残るので、DBのデータは消えない。`Delete=false` を外さず、namespaceとPVCを手で消さない
- PostgreSQLのメジャー版を上げるときは、データの移行が要る。イメージのタグだけを変えない
