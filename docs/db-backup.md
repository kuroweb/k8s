# 本番DBのバックアップ

本番DBのLonghornボリュームを、毎日pve-2のSSDへNFSでバックアップする。取れていないときはDiscordに知らせる。

pve-2側の構築は [バックアップ構築](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md)、復元は [本番DBの復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) を参照。

- [構成](#構成)
- [導入](#導入)
- [失敗の通知](#失敗の通知)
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

1. k8s-secretに次のSecretを置き、`longhorn-system` に反映する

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

   `ok` と表示される。3:00より前に動かすと、バックアップがないという通知がDiscordに届くので、通知の確認に使える

## 失敗の通知

`db-backup-check` は、対象のPVCごとに直近のバックアップが24時間以内にあるかを確かめ、なければ通知する。問題がない日は何も送らない。

| 起きたこと | 通知 |
| --- | --- |
| バックアップが失敗した | 届く。Longhornのエラーを添える |
| バックアップが取られなかった（ジョブが動かない、PVCのラベルが外れた、ボリュームがデタッチされている） | 届く |
| NFSに接続できない | 届く。3:00に失敗し、6:00にも接続できなければその旨を添える |
| クラスタの停止、`db-backup-check` 自体の停止、クラスタからDiscordへの通信の失敗 | 届かない |
| バックアップ先のデータの破損 | 届かない。復元の練習で確かめる |

RecurringJobのJobは、ボリュームのバックアップが失敗しても `Complete` になる。成否はJobではなく `backups.longhorn.io` の `STATE` で見る。

## 設定を変えるときの注意

- 対象のPVCを増やすときは、PVCに3つのラベル（`source`、`default`、`db-backup`）を付け、[db-backup-check.yaml](../manifests/longhorn-system/db-backup-check.yaml) の `PVCS` にも足す
- `default` のラベルを外すと、スナップショットとtrimの対象から外れる
- `price-monitoring` のラベルは `overlays/production` のパッチに付ける。`base` に付けるとintegrationも対象になる
