# curio の運用

curioのproductionを、Argo CDのApplication `curio-production` で動かす。マニフェストは [manifests/curio](../manifests/curio) にある。

- [手順書](#手順書)
- [構成](#構成)
- [リリース](#リリース)
- [設定を変えるときの注意](#設定を変えるときの注意)

## 手順書

手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| 初回の導入 | [curio 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/curio.md) |
| リリースが失敗したときの復旧 | [curio のリリース失敗の復旧](https://github.com/kuroweb/infra/blob/master/docs/operations/curio-release-recovery.md) |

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

k8s-secretリポジトリに、次のSecretを置く。

| Secret | キー | 内容 |
| --- | --- | --- |
| `backend-secret` | `SECRET_KEY_BASE` | Railsの秘密鍵。`openssl rand -hex 64` で作る |
| `backend-secret` | `DB_PASSWORD` | DBのパスワード。`openssl rand -hex 32` で作る。接続先のURLに埋め込むので、英数字だけにする |
| `worker-secret` | `DYNAMIC_PROXY_LIST_URL` | プロキシの一覧のURL |
| `worker-secret` | `CLAUDE_CODE_OAUTH_TOKEN` | 任意。「今日」の紙面を組むClaude Codeのトークン。`claude setup-token` で発行する。有効期間は1年。なければ「今日」は新着順になる |

## リリース

curioのCDが `manifests/curio` で次を実行し、Argo CDが反映する。`make update-image` は、変わったイメージ（`curio-backend`、`curio-frontend`）にだけ実行する。CDを手で起動したときは両方に実行する。

```sh
make update-image ENV=production IMAGE=curio-<app> tag_suffix=<curioのコミットのSHA>
make commit
make push
```

1. DB（wave 0）がReadyになるのを待つ
2. `backend-migrate-<SHA>` のJob（wave 1）がマイグレーションを適用する。前のリリースのJobは消える
3. Jobが成功したら、api、worker、frontend（wave 2）を更新する

マイグレーションの後も、更新が終わるまで古いapiとworkerが動く。列や表の削除は、使わなくなった次のリリース以降に行う。

Jobが失敗すると、api、worker、frontendは前のイメージのまま動き続ける。Argo CDはJobを作り直して5回まで再試行し、その間は新しいコミットを反映しない。

## 設定を変えるときの注意

- Secretの値を足すか変えても、動いているPodの環境変数は変わらない。反映した後に、使っているDeploymentを再起動する。`worker-secret` なら `kubectl rollout restart deployment/worker-deployment -n curio-production` を実行する
- `DB_PASSWORD` をSecretで変えても、作成済みのDBのパスワードは変わらない。先にDBで `ALTER USER` を実行する
- Applicationは `prune: true` なので、マニフェストから消したリソースはクラスタからも消える。namespace、DB、PVC、NetworkPolicyは `Prune=false` で残す
- Applicationを削除すると、管理下のリソースも消える。namespaceとPVCは `Delete=false` で残るので、DBのデータは消えない。どちらも手で消さない
- PostgreSQLのメジャー版を上げるときは、データの移行が要る。イメージのタグだけを変えない
