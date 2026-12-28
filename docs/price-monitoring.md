# price-monitoring の運用

price-monitoringのproduction（[manifests/price-monitoring](../manifests/price-monitoring)）の文書。auth-providerも含む。構成と手順は、infraリポジトリの [price-monitoring 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/price-monitoring.md) にある。

## 設定を変えるときの注意

- `argocd.argoproj.io/sync-wave` の順番を崩さない。DBとRedis（指定なしの0）、マイグレーションのJob `backend-migrate`（1）、アプリ（2）の順に反映する。Jobが失敗すると、アプリは前のイメージのまま動き続ける。auth-providerのマイグレーションは2のDeployment `auth-provider-migrate-deployment` なので、auth-providerはその終了を待たずに更新される
- Application（[price-monitoring-production.yaml](../manifests/applications/price-monitoring-production.yaml)）は `prune: true` なので、マニフェストから消したリソースはクラスタからも消える。namespaceと、DBとRedisのDeployment、Service、PVCは `Prune=false` で残しているので、外さない
- Applicationを管理下のリソースごと削除しても、namespaceと4つのPVCは `Delete=false` で残る。`Delete=false` を外さず、namespaceとPVCを手で消さない。DBとRedisのDeploymentとServiceには `Delete=false` がないため、消えて止まる
- [auth-provider-db.yaml](../manifests/price-monitoring/overlays/production/patches/auth-provider-db.yaml) と [auth-provider-redis.yaml](../manifests/price-monitoring/overlays/production/patches/auth-provider-redis.yaml) の `volumeName` は、動いている本番では変えない、消さない。作成後のPVCでは変えられない項目なので、同期が失敗するおそれがある。`volumeName` の行だけを消して空の `spec:` を残すと、容量などを含むPVCの `spec` 全体がkustomizeの出力から消える
- DBとRedisのDeploymentの `strategy: Recreate` を変えない。PVCがReadWriteOnceなので、新旧のPodが別のノードに載ると、新しいPodがボリュームを使えずに起動できない
- DBの2つのDeploymentのreadinessProbeを外さない。外すと、MySQLの初期化が終わる前にマイグレーションのJobが動く。probeの `/healthcheck.sh` は `mysql/mysql-server` のイメージに入っているスクリプトなので、イメージを替えるときはprobeも直す。スクリプトがないとPodがReadyにならず、アプリがDBに接続できない
