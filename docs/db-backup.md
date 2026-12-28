# 本番DBのバックアップ

本番DBのLonghornボリュームを、毎日pve-2のSSDへNFSでバックアップする。結果は毎朝Discordに知らせる。

- [手順書](#手順書)
- [構成](#構成)
- [結果の通知](#結果の通知)
- [NFSへの通信の制限](#nfsへの通信の制限)
- [設定を変えるときの注意](#設定を変えるときの注意)

## 手順書

手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| pve-2側の構築、定期バックアップの導入 | [バックアップ構築](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md) |
| 復元 | [本番 DB の復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) |

## 構成

| 項目 | 設定 |
| --- | --- |
| 対象 | `price-monitoring-production` の `backend-db-storage` と `auth-provider-db-storage`、`curio-production` の `db-storage` |
| バックアップ先 | `nfs://192.168.0.60:/srv/backup-ssd/longhorn`。[longhorn.yaml](../manifests/applications/longhorn.yaml) の `defaultBackupStore` で指定する |
| 取得 | RecurringJob `db-backup`。毎日3:00、30世代。7回に1回は全ブロックを書き直す |
| 確認と通知 | CronJob `db-backup-check`。毎日6:00 |
| 通知先 | Secret `discord-secret` の `DISCORD_WEBHOOK_URL`。通知先のチャンネルのWebhookのURL。k8s-secretリポジトリに置く |
| 通信の制限 | CiliumClusterwideNetworkPolicy `deny-backup-nfs`。Longhorn以外のPodからNFSへの通信を止める |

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

## NFSへの通信の制限

VMとPodの通信は、pve-2からはどれもpve-1と同じ192.168.0.50に見えるため、NFS側では送信元を区別できない。[backup-nfs-policy.yaml](../manifests/longhorn-system/backup-nfs-policy.yaml) で、Podから192.168.0.60の2049番（TCPとUDP）への通信を止める。

| 通信元 | 2049番への通信 |
| --- | --- |
| `longhorn-manager`（一覧と削除）、`instance-manager`（バックアップと復元） | 届く |
| 上の2つ以外のPod | 止まる。止まらない例外は [NFS の共有の弱点](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md#nfs-の共有の弱点) を参照 |

- 止まるのは2049番だけで、ほかの通信には影響しない
- LonghornのSystem Restoreと、バックアップからのBacking Imageの復元は、別のPodがNFSに接続するため止まる。使うときはそのPodも除外に加える

## 設定を変えるときの注意

- 対象のPVCを増やすときは、PVCに3つのラベル（`source`、`default`、`db-backup`）を付け、[db-backup-check.yaml](../manifests/longhorn-system/db-backup-check.yaml) の `PVCS` にも足す。infraの [バックアップ構築](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md) の概要、9.、10. と、[本番 DB の復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) の構成の表も直す
- DBのイメージや容量を変えるときは、infraの [本番 DB の復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) の構成の表も直す
- [backup-nfs-policy.yaml](../manifests/longhorn-system/backup-nfs-policy.yaml) の `enableDefaultDeny` を消すと、対象のPodの外向きの通信がすべて止まる
- Longhornを上げるときは、`longhorn-manager` の `app` と `instance-manager` の `longhorn.io/component` のラベルが変わっていないか確かめる。変わるとバックアップが止まる
- `longhorn-config` は `prune: false` なので、マニフェストを消してもポリシーは残る。masterから消した後に `kubectl delete ciliumclusterwidenetworkpolicy deny-backup-nfs` を実行する
- `default` のラベルを外すと、スナップショットとtrimの対象から外れる
- `price-monitoring` のラベルは `overlays/production` のパッチに付ける。`base` に付けるとintegrationも対象になる
