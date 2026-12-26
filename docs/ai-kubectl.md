# AI用kubectlの運用手順

手元のMacのAI（Claude Code）に、権限を絞ったServiceAccount `ai-kubectl` で `kubectl` を使わせる。master-1へのSSHは渡さない。

kubectl、kubeconfig、`master-1` の名前解決は接続用コンテナの中に置く。Macに必要なのはDockerだけで、Macの設定は変えない。

- [権限](#権限)
- [コンテナの起動](#コンテナの起動)
- [到達確認](#到達確認)
- [kubeconfigの投入と更新](#kubeconfigの投入と更新)
- [権限の確認](#権限の確認)
- [AIに使わせる際の注意](#aiに使わせる際の注意)
- [やめ方](#やめ方)

## 権限

対象は `price-monitoring-production` だけ。定義は [ai-kubectl.yaml](../manifests/price-monitoring/overlays/production/ai-kubectl.yaml)。

| 操作 | 対象 |
| --- | --- |
| 閲覧 | Pod、Service、Event、Deployment、ReplicaSet、Job、CronJob |
| ログ取得 | Pod |
| 削除（再起動の代わり） | Pod |

## コンテナの起動

このリポジトリの直下で実行する。定義は [docker/ai-kubectl](../docker/ai-kubectl)。

```sh
docker compose -f docker/ai-kubectl/compose.yaml up -d --build
```

起動後は、どのディレクトリからでも次の形で呼べる。

```sh
docker exec ai-kubectl kubectl <引数>
```

## 到達確認

コンテナからAPIサーバーに届くことを確かめる。

```sh
docker exec ai-kubectl nc -vz -w 5 master-1 6443
```

届かない場合は、以降の手順に進まず接続経路を見直す。master-1のIPが変わったときは `compose.yaml` の `extra_hosts` を直す。

## kubeconfigの投入と更新

ServiceAccountがArgo CDで反映された後に、管理者がこのリポジトリの直下で実行する。master-1で8時間有効なトークンを発行し、kubeconfigを標準入力でコンテナに渡す。

```sh
ssh -p 22222 user@10.15.100.10 sh -s < docker/ai-kubectl/issue-kubeconfig.sh \
  | docker exec -i ai-kubectl sh -c 'umask 077; cat > "$KUBECONFIG.new" && [ -s "$KUBECONFIG.new" ] && mv "$KUBECONFIG.new" "$KUBECONFIG"'
```

- kubeconfigはnamed volumeにだけ保存する。Macのファイルやリポジトリに置かない
- 期限が切れると `You must be logged in to the server` で失敗する。同じコマンドで更新する。発行に失敗した場合は、元のkubeconfigが残る

## 権限の確認

すべて `yes` になること:

```sh
docker exec ai-kubectl kubectl auth can-i list pods
docker exec ai-kubectl kubectl auth can-i get pods --subresource=log
docker exec ai-kubectl kubectl auth can-i list events
docker exec ai-kubectl kubectl auth can-i list deployments.apps
docker exec ai-kubectl kubectl auth can-i list cronjobs.batch
docker exec ai-kubectl kubectl auth can-i delete pods
```

すべて `no` になること:

```sh
docker exec ai-kubectl kubectl auth can-i get secrets
docker exec ai-kubectl kubectl auth can-i list secrets
docker exec ai-kubectl kubectl auth can-i get pods --subresource=exec
docker exec ai-kubectl kubectl auth can-i create pods --subresource=exec
docker exec ai-kubectl kubectl auth can-i patch deployments.apps
docker exec ai-kubectl kubectl auth can-i deletecollection pods
docker exec ai-kubectl kubectl auth can-i list pods -n price-monitoring-integration
docker exec ai-kubectl kubectl auth can-i list pods -A
```

`pods/exec` と書くと `exec` という名前のPodとして判定されるため、`--subresource` で指定する。

## AIに使わせる際の注意

AIには `docker exec ai-kubectl kubectl <引数>` を使うように伝える。

- 操作を制限しているのはRBACで、コンテナは環境を分けるためのもの。dockerを使えるAIは、コンテナの中のkubeconfigも読める
- Podの削除は毎回人が確認する。`docker exec ai-kubectl kubectl` をまとめて自動承認すると、削除も承認される
- DBやRedisのPodも消せる。`kubectl delete pod --all` は1件ずつ削除するため、`deletecollection` がなくても通る
- 管理者権限のSSH鍵やkubeconfigをAIが使えると、この制限を迂回できる。AIから使えない状態にしておく
- 取得したログは、外部のモデル提供元へ送信され得る

## やめ方

一時的に止めるだけなら、手順1だけでよい。

1. Macのコンテナとイメージ、kubeconfigの入ったvolumeを削除する

   ```sh
   docker compose -f docker/ai-kubectl/compose.yaml down --volumes --rmi local
   ```

2. `ai-kubectl.yaml` と、`kustomization.yaml` の登録を削除してmasterに反映する。Argo CDの `selfHeal` で再作成されないよう、手順3より先に行う
3. Argo CDは `prune: false` でリソースが残るため、管理者の権限で削除する。ServiceAccountを消すと、発行済みのトークンも無効になる

   ```sh
   kubectl -n price-monitoring-production delete rolebinding,role,serviceaccount ai-kubectl
   ```
