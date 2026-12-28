# ログ収集とAIによる調査

productionのアプリログをFluent Bitで収集し、VictoriaLogsに保存する。ブラウザとAI（MCP）から検索できる。既存アプリのPod定義や出力先の変更は不要。

- [手順書](#手順書)
- [構成](#構成)
- [収集の仕様と制約](#収集の仕様と制約)
- [容量](#容量)
- [ログ検索](#ログ検索)
- [MCP接続](#mcp接続)
- [設定変更](#設定変更)
- [監視](#監視)

## 手順書

手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| 導入 | [アプリケーション導入](https://github.com/kuroweb/infra/blob/master/docs/setup/applications.md#8-ログ基盤を導入する) |
| 状態とPVC使用量の確認 | [ログ基盤の確認](https://github.com/kuroweb/infra/blob/master/docs/operations/logging-check.md) |
| 収集の停止と再開 | [ログ収集の停止と再開](https://github.com/kuroweb/infra/blob/master/docs/operations/logging-stop.md) |

## 構成

```mermaid
graph LR
  subgraph prod["price-monitoring-production"]
    app["アプリPod<br/>stdout / stderr"]
  end

  subgraph curio["curio-production"]
    curioapp["アプリとDBのPod<br/>stdout / stderr"]
  end

  subgraph logging["logging"]
    fb["Fluent Bit<br/>DaemonSet（worker）"]
    vl["VictoriaLogs<br/>1 replica"]
    pvc[("Longhorn PVC<br/>20 GiB")]
  end

  subgraph ailogs["ai-logs-viewer"]
    mcp["mcp-victorialogs"]
  end

  ingress["Ingress<br/>HTTPS<br/>/select のみ"]
  mcpingress["Ingress<br/>HTTPS<br/>/mcp のみ"]
  browser["ブラウザ"]
  ai["AIクライアント"]

  app -- "/var/log/containers" --> fb
  curioapp -- "/var/log/containers" --> fb
  fb -- "HTTP :9428" --> vl
  vl --> pvc
  browser --> ingress --> vl
  ai --> mcpingress --> mcp -- "HTTP :9428" --> vl
```

| 項目 | 設定 |
| --- | --- |
| Namespace | `logging` |
| VictoriaLogs | 公式chart `0.13.13` / `v1.54.0`、1 replica |
| Fluent Bit | 公式chart `0.58.3` / `5.1.3`、workerごとのDaemonSet |
| 収集元 | `price-monitoring-production` と `curio-production` のコンテナ標準出力・標準エラー |
| 除外 | `price-monitoring-production` のbackend-db、backend-redis、auth-provider-db、auth-provider-redisのPod全体（一時診断コンテナも含む） |
| 保存 | Longhorn PVC 20 GiB、7日保持、容量による削除閾値14 GiB |
| 接続 | HTTPS Ingress（内部ネットワークのみ・認証なし）。クラスタ内はClusterIP |

## 収集の仕様と制約

| 項目 | 挙動 |
| --- | --- |
| 収集開始時 | 既存ファイルは末尾から読む。導入前のログは遡及収集しない |
| 再起動時 | 各ノードの `/var/lib/fluent-bit` に保存した読み取り位置から再開する |
| 送信バッファ | 各ノードの `/var/lib/fluent-bit` に最大約1 GiB |
| 分割された行 | CRI形式で分割された行は結合する |
| 複数行の例外 | Railsなどが行ごとに出力したスタックトレースは別レコードになる。Pod名・時刻・request_idで前後を確認する |
| 長い行 | 256 KiBを超える行はスキップする |

ノード消失、バッファ上限超過、収集前のログローテーションではログが欠落し得る。

## 容量

容量による削除は日単位で行われ、直近2日分は保持されるため、14 GiBを超えることがある。Longhornの3複製分とスナップショットの容量も別途確認する。

## ログ検索

### ブラウザ

[VictoriaLogs](https://victoria-logs.kuroweb.net/select/vmui/) を開く。DNSと接続経路は、Longhornなどと同じIngress（10.15.100.220）を使う。

`victoria-logs.kuroweb.net` はプライベートIPに解決され、内部ネットワークからのみ到達できる。認証は設けていない。

TLS証明書は既存の `tls-cluster-issuer` で発行する。Ingressで公開する範囲は次のとおり。

| パス | 用途 | 公開 |
| --- | --- | --- |
| `/select` | 内蔵UI・検索API | する |
| `/insert` | 取り込み | しない |
| その他 | 削除・管理API | しない |

### LogsQL

```text
env:="production" _time:30m
k8s_namespace_name:="price-monitoring-production" k8s_container_name:="backend" _time:30m
k8s_container_name:="backend" _time:30m error
_time:30m | stats by (k8s_container_name) count()
k8s_namespace_name:="curio-production" _time:30m error
```

| フィールド | 内容 |
| --- | --- |
| `_msg` | アプリのログ本文 |
| `k8s_namespace_name` | Namespace |
| `k8s_container_name` | コンテナ名 |
| `k8s_pod_name` | Pod名 |
| `k8s_host` | ノード名 |
| `env` | 環境（`production`） |

request_idで調べるときは、そのIDを本文から全文検索し、同じPod・近い時刻のログに絞り込む。ログ本文は加工せずに保存しており、アプリが出力したJSONもフィールドに分解しない。本文に秘密情報がある場合は、アプリ側で出力しないようにするか、収集前にマスクする処理を追加する。

## MCP接続

AIクライアントからは、クラスタ内で動くMCPサーバー `ai-logs-viewer` を使って検索する。使い方、ログの扱いの注意は [AIによる過去のログの検索](ai-logs-viewer.md) を参照。

## 設定変更

設定はApplicationに埋め込んだHelm valuesで管理するため、変更時はApplicationを更新する。Argo CD配下のConfigMapやStatefulSetを直接変更しても、selfHealで元に戻る。

Argo CDはpruneが無効のため、Applicationやファイルを削除しても配下のリソースは消えない。

## 監視

| 対象 | メトリクス |
| --- | --- |
| Fluent Bit | Podの2020番 `/api/v1/metrics/prometheus` |
| VictoriaLogs | 9428番 `/metrics` |

監視の対象は、収集の停止、送信エラー、PVC使用量。通知先への自動アラートは未設定。
