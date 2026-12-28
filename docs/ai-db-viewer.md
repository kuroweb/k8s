# AIによる本番DBの参照

手元のClaude Codeから、price-monitoringとcurioの本番DBをMCPで読む。クラスタ内で [DBHub](https://github.com/bytebase/dbhub) を動かす。マニフェストは [manifests/ai-db-viewer](../manifests/ai-db-viewer) にある。

DBの中身はこのMCP、Podやリリースの状態は [ai-k8s-viewer](ai-k8s-viewer.md)、過去のログの検索は [ai-logs-viewer](ai-logs-viewer.md) を使う。

- [できること](#できること)
- [導入](#導入)
- [動作確認](#動作確認)
- [削除手順](#削除手順)

## できること

| DB | 接続先 | ツール |
| --- | --- | --- |
| price-monitoringの `backend_production`（MySQL 8.0） | `backend-db-service.price-monitoring-production.svc:3306` | `execute_sql_price_monitoring`、`search_objects_price_monitoring` |
| curioの `curio_production`（PostgreSQL 18） | `db-service.curio-production.svc:5432` | `execute_sql_curio`、`search_objects_curio` |

`execute_sql_*` はSELECTなど、データを読むSQLを実行し、`search_objects_*` はテーブルや列を調べる。クエリは10秒、結果は1,000行で打ち切る。

書き込みとDDLは、DBHubの `readonly` と、DBのユーザー `ai_db_viewer` の権限の両方で拒否する。auth-providerのDBには、パスワードのハッシュとOAuthのトークンが入っているため、接続しない。

接続はHTTPS Ingress（内部ネットワークのみ・認証なし）。公開するパスは `/mcp` だけ。認証がないため、内部ネットワーク上の端末からは誰でも2つのDBの全テーブルを読める。読んだ内容はAIモデルの提供元へ送信される。

## 導入

1. Macで、k8s-secretにSecretと、それを反映するApplicationを置く。パスワードはこのコマンドの中で生成し、画面には表示しない

   ```sh
   cd ~/environment/k8s-secret
   git pull
   mkdir -p manifests/ai-db-viewer
   cat > manifests/ai-db-viewer/kustomization.yaml <<'EOF'
   apiVersion: kustomize.config.k8s.io/v1beta1
   kind: Kustomization

   resources:
     - secret.yaml

   namespace: ai-db-viewer
   EOF
   cat > manifests/ai-db-viewer/secret.yaml <<EOF
   apiVersion: v1
   kind: Secret
   metadata:
     name: ai-db-viewer-secret
   type: Opaque
   stringData:
     PRICE_MONITORING_DB_PASSWORD: "$(openssl rand -hex 32)"
     CURIO_DB_PASSWORD: "$(openssl rand -hex 32)"
   EOF
   cat > manifests/applications/ai-db-viewer.yaml <<'EOF'
   apiVersion: argoproj.io/v1alpha1
   kind: Application
   metadata:
     name: ai-db-viewer-secret
     namespace: argocd
   spec:
     project: default
     source:
       repoURL: git@github.com:kuroweb/k8s-secret.git
       targetRevision: HEAD
       path: manifests/ai-db-viewer
     destination:
       server: https://kubernetes.default.svc
       namespace: ai-db-viewer
     syncPolicy:
       automated:
         prune: false
         selfHeal: true
   EOF
   git add manifests/ai-db-viewer manifests/applications/ai-db-viewer.yaml
   git commit -m "feat: ai-db-viewerのSecretを追加"
   git push
   ```

2. master-1でnamespaceを作り、Secretを反映する

   ```sh
   cd ~/environment/k8s
   git pull
   kubectl apply -f manifests/ai-db-viewer/namespace.yaml
   cd ~/environment/k8s-secret
   git pull
   kubectl apply -f manifests/applications/ai-db-viewer.yaml
   kubectl get secret ai-db-viewer-secret -n ai-db-viewer
   ```

   `ai-db-viewer-secret` の `DATA` が `2` になるまで待つ

3. master-1で、price-monitoringのDBに `ai_db_viewer` を作る

   ```sh
   PASSWORD=$(kubectl get secret ai-db-viewer-secret -n ai-db-viewer -o jsonpath='{.data.PRICE_MONITORING_DB_PASSWORD}' | base64 -d)
   kubectl exec -i -n price-monitoring-production deploy/backend-db-deployment -- \
     sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot' <<SQL
   CREATE USER 'ai_db_viewer'@'%' IDENTIFIED BY '${PASSWORD:?}';
   GRANT SELECT ON backend_production.* TO 'ai_db_viewer'@'%';
   SHOW GRANTS FOR 'ai_db_viewer'@'%';
   SQL
   unset PASSWORD
   ```

   `USAGE` と、`backend_production` への `SELECT` だけが表示される

4. master-1で、curioのDBに `ai_db_viewer` を作る

   ```sh
   PASSWORD=$(kubectl get secret ai-db-viewer-secret -n ai-db-viewer -o jsonpath='{.data.CURIO_DB_PASSWORD}' | base64 -d)
   kubectl exec -i -n curio-production deploy/db-deployment -- \
     psql -U curio -d curio_production -v ON_ERROR_STOP=1 -1 <<SQL
   -- 失敗したSQLはパスワードごとログに残り、VictoriaLogsに送られるため止める
   SET LOCAL log_min_error_statement = panic;
   CREATE ROLE ai_db_viewer LOGIN PASSWORD '${PASSWORD:?}';
   -- 既定では、どのユーザーも一時テーブルを作れる
   REVOKE TEMPORARY ON DATABASE curio_production FROM PUBLIC;
   GRANT SELECT ON ALL TABLES IN SCHEMA public TO ai_db_viewer;
   -- 後からマイグレーションで増えるテーブルも読めるようにする
   ALTER DEFAULT PRIVILEGES FOR ROLE curio IN SCHEMA public GRANT SELECT ON TABLES TO ai_db_viewer;
   SQL
   unset PASSWORD
   ```

   最後に `ALTER DEFAULT PRIVILEGES` が表示される。途中で失敗した場合、変更はすべて取り消される

5. master-1でApplicationを作る

   ```sh
   cd ~/environment/k8s
   kubectl apply -f manifests/applications/ai-db-viewer.yaml
   ```

6. MacでClaude Codeに登録する

   ```sh
   claude mcp add --scope user --transport http ai-db-viewer https://ai-db-viewer.kuroweb.net/mcp
   ```

## 動作確認

1. master-1で、Applicationが2つとも `Synced` / `Healthy`、Podが `Running`、Certificateが `READY: True` になっている

   ```sh
   kubectl get application ai-db-viewer ai-db-viewer-secret -n argocd
   kubectl get pods,certificate -n ai-db-viewer
   ```

2. Macで、`ai-db-viewer` が `Connected` になる

   ```sh
   claude mcp list
   ```

   DBへの接続はクエリを実行するときに行うため、DBに接続できない状態でも `Connected` になる

3. Claude Codeに「ai-db-viewerで、price-monitoringとcurioの本番DBのテーブル一覧と、それぞれ1テーブルの件数を見て」と頼むと、両方の結果が返る

## 削除手順

1. Macで登録を消す

   ```sh
   claude mcp remove --scope user ai-db-viewer
   ```

2. master-1でApplicationとリソースを消す

   ```sh
   kubectl delete application ai-db-viewer ai-db-viewer-secret -n argocd
   kubectl delete namespace ai-db-viewer
   ```

3. master-1で、両方のDBから `ai_db_viewer` を消す

   ```sh
   kubectl exec -i -n price-monitoring-production deploy/backend-db-deployment -- \
     sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot' <<'SQL'
   DROP USER 'ai_db_viewer'@'%';
   SQL
   kubectl exec -i -n curio-production deploy/db-deployment -- \
     psql -U curio -d curio_production -v ON_ERROR_STOP=1 -1 <<'SQL'
   DROP OWNED BY ai_db_viewer;
   DROP ROLE ai_db_viewer;
   GRANT TEMPORARY ON DATABASE curio_production TO PUBLIC;
   SQL
   ```

4. k8s-secretから `manifests/ai-db-viewer` と `manifests/applications/ai-db-viewer.yaml` を消す
5. このリポジトリから `manifests/ai-db-viewer`、`manifests/applications/ai-db-viewer.yaml`、[network-policy.yaml](../manifests/curio/production/network-policy.yaml) の `ai-db-viewer` への許可、この文書、READMEと [curio.md](curio.md) の案内を消す
