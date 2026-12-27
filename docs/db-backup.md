# 本番DBのバックアップ

本番DBのLonghornボリュームを、毎日pve-2のSSDへNFSでバックアップする。結果は毎朝Discordに知らせる。

pve-2側の構築は [バックアップ構築](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md)、復元は [本番DBの復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) を参照。

- [構成](#構成)
- [導入](#導入)
- [結果の通知](#結果の通知)
- [設定を変えるときの注意](#設定を変えるときの注意)

## 構成

| 項目 | 設定 |
| --- | --- |
| 対象 | `price-monitoring-production` の `backend-db-storage` と `auth-provider-db-storage`、`curio-production` の `db-storage` |
| バックアップ先 | `nfs://192.168.0.60:/srv/backup-ssd/longhorn`。[longhorn.yaml](../manifests/applications/longhorn.yaml) の `defaultBackupStore` で指定する |
| 取得 | RecurringJob `db-backup`。毎日3:00、30世代。7回に1回は全ブロックを書き直す |
| 確認と通知 | CronJob `db-backup-check`。毎日6:00 |

## 導入

pve-2のNFSにworkerから接続できるようになってから行う。

1. k8s-secretに次のSecretを置き、master-1でk8s-secretの `manifests/applications/longhorn-config.yaml` を `kubectl apply -f` する。適用は初回だけで、以後はApplication `longhorn-config-secret` が反映する

   | Secret | キー | 内容 |
   | --- | --- | --- |
   | `discord-secret` | `DISCORD_WEBHOOK_URL` | 通知先のチャンネルのWebhookのURL |

2. マニフェストをmasterにマージする。RecurringJob、CronJob、PVCのラベルはArgo CDが反映する
3. master-1で、バックアップ先を反映する。Application自体はArgo CDの管理外のため、手で適用する

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/applications/longhorn.yaml
   ```

4. 確認

   ```sh
   kubectl -n longhorn-system get backuptargets.longhorn.io default
   kubectl -n longhorn-system get volumes.longhorn.io -l recurring-job-group.longhorn.io/db-backup=enabled,recurring-job-group.longhorn.io/default=enabled
   ```

   バックアップ先の `AVAILABLE` が `true` で、ボリュームが3つ表示される

5. 翌日の3:00を過ぎたら、CronJobを手で動かして確認する

   ```sh
   kubectl -n longhorn-system create job --from=cronjob/db-backup-check db-backup-check-manual
   kubectl -n longhorn-system logs -f job/db-backup-check-manual
   kubectl -n longhorn-system delete job db-backup-check-manual
   ```

   Discordに `✅` で始まる通知が届く

## 結果の通知

`db-backup-check` は、対象のPVCごとに直近のバックアップが24時間以内にあるかを確かめ、毎日6:00に結果を1通送る。

| 先頭 | 意味 |
| --- | --- |
| `✅` | 3つとも取れている。PVCごとの取得時刻を1行で示す |
| `🚨` | 取れていないPVCがあるか、状態を確認できない。PVCごとに理由を示す |
| 通知が来ない | クラスタか `db-backup-check` が止まっているか、Discordに送れていない |

通知が来ないことを知らせる仕組みはない。来ていないことには人が気づき、クラスタと `db-backup-check` のJobを確かめる。

検知できる範囲は次のとおり。

| 起きたこと | 気づき方 |
| --- | --- |
| バックアップが失敗した | `🚨` が届く。Longhornのエラーを添える |
| バックアップが取られなかった（ジョブが動かない、PVCのラベルが外れた、ボリュームがデタッチされている） | `🚨` が届く |
| NFSに接続できない | `🚨` が届く。3:00に失敗し、6:00にも接続できなければその旨を添える |
| クラスタの停止、`db-backup-check` 自体の停止、Discordへの送信の失敗、Secretの誤り | 通知が来ないことに、人が気づく |
| バックアップ先のデータの破損 | 気づけない（`✅` が届く）。復元の練習で確かめる |

RecurringJobのJobは、ボリュームのバックアップが失敗しても `Complete` になる。成否はJobではなく `backups.longhorn.io` の `STATE` で見る。

## 設定を変えるときの注意

- 対象のPVCを増やすときは、PVCに3つのラベル（`source`、`default`、`db-backup`）を付け、[db-backup-check.yaml](../manifests/longhorn-system/db-backup-check.yaml) の `PVCS` にも足す
- `default` のラベルを外すと、スナップショットとtrimの対象から外れる
- `price-monitoring` のラベルは `overlays/production` のパッチに付ける。`base` に付けるとintegrationも対象になる
