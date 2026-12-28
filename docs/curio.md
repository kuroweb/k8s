# curio の運用

curioのproductionを、Argo CDのApplication `curio-production` で動かす。マニフェストは [manifests/curio](../manifests/curio) にある。

- [構成](#構成)
- [初回の導入](#初回の導入)
- [リリース](#リリース)
- [リリースが失敗したとき](#リリースが失敗したとき)
- [設定を変えるときの注意](#設定を変えるときの注意)

## 構成

```mermaid
graph LR
  browser["ブラウザ"] --> access["Cloudflare Access"] --> cloudflared["cloudflared"] --> ingress["Ingress<br/>HTTPS"]
  subgraph ns["curio-production"]
    frontend["frontend"]
    api["api"]
    worker["worker"]
    migrate["backend-migrate<br/>リリースごとのJob"]
    db[("db<br/>PostgreSQL 18")]
  end
  ingress -- "/" --> frontend
  ingress -- "/api" --> api
  api --> db
  worker --> db
  migrate --> db
```

| 項目 | 設定 |
| --- | --- |
| URL | https://curio.kuroweb.net （Cloudflare Accessのログインが要る。curio自体の認証はなく、内部ネットワークからIngressへ直接つなぐとログインなしで使える。[外部からの利用](cloudflared.md)） |
| イメージ | `curio-backend-production`（api、worker、backend-migrate）と `curio-frontend-production`。タグはcurioのコミットのSHA |
| DB | `postgres:18.7-trixie` のDeployment 1台。Longhorn PVC 10 GiB。毎日3:00にクラスタ外へバックアップする（[本番DBのバックアップ](db-backup.md)） |
| DBへの接続 | NetworkPolicyでapi、worker、backend-migrateのPodと、AIが本番DBを読む `ai-db-viewer` のPod（[AIによる本番DBの参照](ai-db-viewer.md)）だけに限る |
| Service | すべてClusterIP。外からはIngressだけを通る |

## 初回の導入

**実行場所**: 指定のないものはmaster-1

1. namespaceを作る

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/curio/production/namespace.yaml
   ```

2. k8s-secretに次のSecretを置き、`curio-production` に反映する

   | Secret | キー | 内容 |
   | --- | --- | --- |
   | `backend-secret` | `SECRET_KEY_BASE` | Railsの秘密鍵。`openssl rand -hex 64` で作る |
   | `backend-secret` | `DB_PASSWORD` | DBのパスワード。`openssl rand -hex 32` で作る。接続先のURLに埋め込むので、英数字だけにする |
   | `worker-secret` | `DYNAMIC_PROXY_LIST_URL` | プロキシの一覧のURL |
   | `worker-secret` | `CLAUDE_CODE_OAUTH_TOKEN` | 任意。「今日」の紙面を組むClaude Codeのトークン。`claude setup-token` で発行する。有効期間は1年。なければ「今日」は新着順になる |

3. curioのCDを動かし、イメージのpushとタグの更新が終わるのを待つ。確認: `manifests/curio/production/kustomization.yaml` の `newTag` が2つともSHAになっている
4. Applicationを作る

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/applications/curio-production.yaml
   kubectl apply -f manifests/applications/fluent-bit.yaml
   ```

5. 確認

   ```sh
   kubectl get application curio-production -n argocd
   kubectl get pods,jobs,certificate -n curio-production
   ```

   Applicationが `Synced` / `Healthy`、Jobが `Complete`、Certificateが `READY: True` になり、https://curio.kuroweb.net で画面の操作ができる

## リリース

curioのCDが `manifests/curio` で次を実行し、Argo CDが反映する。

```sh
make update-images ENV=production tag_suffix=<curioのコミットのSHA>
make commit
make push
```

1. DB（wave 0）がReadyになるのを待つ
2. `backend-migrate-<SHA>` のJob（wave 1）がマイグレーションを適用する。前のリリースのJobは消える
3. Jobが成功したら、api、worker、frontend（wave 2）を更新する

マイグレーションの後も、更新が終わるまで古いapiとworkerが動く。列や表の削除は、使わなくなった次のリリース以降に行う。

## リリースが失敗したとき

Jobが失敗すると、api、worker、frontendは前のイメージのまま動き続ける。Argo CDはJobを作り直して5回まで再試行し、その間は新しいコミットを反映しない。

1. 原因を見る

   ```sh
   kubectl get jobs -n curio-production
   kubectl logs -n curio-production -l server=backend-migrate --tail=100
   ```

2. curioを直してリリースし直す。再試行の終わりを待たないときは、Argo CDの画面で実行中のSyncを `Terminate` する
3. 一時的な障害で失敗しただけなら、Argo CDの画面で `Sync` し直す。同じタグのままJobが作り直される

## 設定を変えるときの注意

- Secretの値を足すか変えても、動いているPodの環境変数は変わらない。反映した後に、使っているDeploymentを再起動する。`worker-secret` なら `kubectl rollout restart deployment/worker-deployment -n curio-production` を実行する
- `DB_PASSWORD` をSecretで変えても、作成済みのDBのパスワードは変わらない。先にDBで `ALTER USER` を実行する
- Applicationは `prune: true` なので、マニフェストから消したリソースはクラスタからも消える。namespace、DB、PVC、NetworkPolicyは `Prune=false` で残す
- Applicationを削除すると、管理下のリソースも消える。namespaceとPVCは `Delete=false` で残るので、DBのデータは消えない。どちらも手で消さない
- PostgreSQLのメジャー版を上げるときは、データの移行が要る。イメージのタグだけを変えない
