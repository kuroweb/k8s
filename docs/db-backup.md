# 本番DBのバックアップ

本番DBのLonghornボリュームを、毎日pve-2のSSDへNFSでバックアップする設定（[manifests/longhorn-system](../manifests/longhorn-system)）の文書。構成と手順は、infraリポジトリの [バックアップ構築](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md) にある。

## 設定を変えるときの注意

- 対象のPVCを増やすときは、PVCに3つのラベル（`source`、`default`、`db-backup`）を付け、[db-backup-check.yaml](../manifests/longhorn-system/db-backup-check.yaml) の `PVCS` にも足す。ラベルがないとバックアップが取られず、`PVCS` にないと取れたかを確認されない。infraの [バックアップ構築](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md) と [本番 DB の復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) も直す
- `default` のラベルを外すと、スナップショットとtrimの対象から外れる
- `price-monitoring` のラベルは `overlays/production` のパッチに付ける。`base` に付けるとintegrationも対象になる
- DBのイメージや容量を変えるときは、infraの [本番 DB の復元](https://github.com/kuroweb/infra/blob/master/docs/operations/db-restore.md) の構成の表も直す。復元に使う値が書いてある
- [backup-nfs-policy.yaml](../manifests/longhorn-system/backup-nfs-policy.yaml) は、Podから192.168.0.60の2049番（NFS）への通信を止める。NFS側では送信元を区別できないため、クラスタ側で止めている。通すのは `longhorn-manager`（一覧と削除）と `instance-manager`（バックアップと復元）だけで、この2つを除外から外すとバックアップが止まる。止まらない例外は [NFS の共有の弱点](https://github.com/kuroweb/infra/blob/master/docs/setup/backup.md#nfs-の共有の弱点) にある
- `backup-nfs-policy.yaml` の `enableDefaultDeny` を消すと、対象のPodの外向きの通信がすべて止まる
- Longhornを上げるときは、`longhorn-manager` の `app` と `instance-manager` の `longhorn.io/component` のラベルが変わっていないか確かめる。変わるとバックアップが止まる
- `longhorn-config` は `prune: false` なので、マニフェストを消してもポリシーは残る。masterから消した後に `kubectl delete ciliumclusterwidenetworkpolicy deny-backup-nfs` を実行する
