# AI用kubectlの運用手順

手元のMacのAI（Claude Code）に、権限を絞ったServiceAccount `ai-kubectl` のkubeconfigで `kubectl` を使わせる。master-1へのSSHは渡さない。

- [権限](#権限)
- [接続の事前確認](#接続の事前確認)
- [kubeconfigの作成](#kubeconfigの作成)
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

## 接続の事前確認

1. master-1でAPIサーバーのアドレスを調べる

   ```sh
   kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}{"\n"}'
   ```

2. MacからAPIサーバー（通常6443番）に届くことを確かめる

   ```sh
   nc -vz -G 5 <APIサーバーのホスト> 6443
   ```

届かない場合は、以降の手順に進まず次を確認する。

- ホスト名（`master-1` など）は、Macの `/etc/hosts` かDNSで解決できる必要がある。`~/.ssh/config` のホスト名は `kubectl` では使えない
- kubeconfigのアドレスを別のものに変える場合は、APIサーバーの証明書に含まれるアドレスを使う。TLS検証は無効にしない

## kubeconfigの作成

管理者が行う。ServiceAccountがArgo CDで反映された後に実行する。トークンとkubeconfigはリポジトリに入れない。

1. master-1で、期限付きトークン（例は8時間）を埋め込んだ専用のkubeconfigを作る

   ```sh
   (
     set -eu
     umask 077
     ns=price-monitoring-production
     out="$HOME/ai-kubectl.kubeconfig"
     server=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
     ca=$(kubectl config view --minify --raw --flatten -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
     token=$(kubectl -n "$ns" create token ai-kubectl --duration=8h)
     cat > "$out" <<EOF
   apiVersion: v1
   kind: Config
   clusters:
     - name: k8s
       cluster:
         server: $server
         certificate-authority-data: $ca
   users:
     - name: ai-kubectl
       user:
         token: $token
   contexts:
     - name: ai-kubectl
       context:
         cluster: k8s
         namespace: $ns
         user: ai-kubectl
   current-context: ai-kubectl
   EOF
   )
   ```

2. Macで、既定の `~/.kube/config` とは別のファイルとして受け取り、master-1側を消す

   ```sh
   mkdir -p ~/.kube
   scp -p master-1:ai-kubectl.kubeconfig ~/.kube/ai-kubectl.kubeconfig
   chmod 600 ~/.kube/ai-kubectl.kubeconfig
   ssh master-1 rm ai-kubectl.kubeconfig
   ```

期限が切れたら同じ手順で作り直す。

## 権限の確認

Macで実行する。

```sh
export KUBECONFIG="$HOME/.kube/ai-kubectl.kubeconfig"
```

すべて `yes` になること:

```sh
kubectl auth can-i list pods
kubectl auth can-i get pods --subresource=log
kubectl auth can-i list events
kubectl auth can-i list deployments.apps
kubectl auth can-i list cronjobs.batch
kubectl auth can-i delete pods
```

すべて `no` になること:

```sh
kubectl auth can-i get secrets
kubectl auth can-i list secrets
kubectl auth can-i get pods --subresource=exec
kubectl auth can-i create pods --subresource=exec
kubectl auth can-i patch deployments.apps
kubectl auth can-i deletecollection pods
kubectl auth can-i list pods -n price-monitoring-integration
kubectl auth can-i list pods -A
```

`pods/exec` と書くと `exec` という名前のPodとして判定されるため、`--subresource` で指定する。

## AIに使わせる際の注意

`KUBECONFIG` を上記のファイルに設定した端末でAIを起動する。

- Podの削除は毎回人が確認する。`kubectl delete` を自動承認の対象にしない
- DBやRedisのPodも消せる。`kubectl delete pod --all` は1件ずつ削除するため、`deletecollection` がなくても通る
- 管理者権限のSSH鍵やkubeconfigをAIが使えると、この制限を迂回できる。AIから使えない状態にしておく
- 取得したログは、外部のモデル提供元へ送信され得る

## やめ方

Argo CDは `prune: false` のため、マニフェストから消すだけではリソースが残る。`selfHeal` で再作成されないよう、先にマニフェストから消す。

1. `ai-kubectl.yaml` と、`kustomization.yaml` の登録を削除してmasterに反映する
2. 管理者の権限でリソースを削除する。ServiceAccountを消すと、発行済みのトークンも無効になる

   ```sh
   kubectl -n price-monitoring-production delete rolebinding,role,serviceaccount ai-kubectl
   ```

3. Macの `~/.kube/ai-kubectl.kubeconfig` を削除する
