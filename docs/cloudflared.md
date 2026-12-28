# 外部からの利用（Cloudflare Tunnel と Access）

curioとprice-monitoring（auth-providerを含む）を、オーナーだけがTailscaleなしで外部から使えるようにする。クラスタ内の `cloudflared` がCloudflareへ外向きに接続し、Cloudflare Accessを通った要求だけをingress-nginxへ渡す。マニフェストは [manifests/cloudflared](../manifests/cloudflared) にある。

- [構成](#構成)
- [Accessの設定値](#accessの設定値)
- [切り戻し](#切り戻し)
- [障害時に直接つなぐ](#障害時に直接つなぐ)
- [ホスト名を足すとき](#ホスト名を足すとき)

## 構成

```mermaid
flowchart LR
  owner["オーナーの端末"] -- HTTPS --> edge["Cloudflare<br/>DNS・Access"]
  subgraph home["自宅k8s"]
    cfd["cloudflared<br/>AccessのJWTを検証"] -- HTTPS --> nginx["ingress-nginx<br/>10.15.100.220"]
    nginx --> apps["curio<br/>price-monitoring<br/>auth-provider"]
    backend["price-monitoringの<br/>backend"] -- "OIDC（hostAliases）" --> nginx
  end
  cfd -- 外向きの接続 --> edge
```

| 項目 | 設定 |
| --- | --- |
| 外部から使えるホスト名 | `curio.kuroweb.net`、`price-monitoring.kuroweb.net`、`auth-provider.kuroweb.net` |
| DNS | 上の3つはトンネルへのCNAME（プロキシあり）。ほかの `*.kuroweb.net` はワイルドカードのAレコードで `10.15.100.220` を返す。`*.price-monitoring` と `*.auth-provider` のAレコードは、integrationの名前を引くために要る |
| トンネル | `homelab`。UUIDと転送先は [config.yaml](../manifests/cloudflared/config.yaml) |
| 認証情報 | k8s-secretの `cloudflared-secret`（キーは `credentials.json`）。Applicationは `cloudflared-secret` |
| backendからauth-providerへの通信 | Accessに止められないよう、[backend.yaml](../manifests/price-monitoring/overlays/production/patches/backend.yaml) の `hostAliases` で `10.15.100.220` へ直接送る |

自宅LANとTailscaleの端末も、この3つはCloudflareを経由し、Accessのログインが要る。

curioとprice-monitoringのAPI、`/sidekiq` にはアプリ側の認証がなく、Accessが唯一の認証になる。`cloudflared` もJWTを検証するため、Accessの設定が外れたときは素通しにならず、要求が拒否される。

ingress-nginxのIPやService名を変えるときは、`config.yaml` の転送先と `hostAliases` も直す。

## Accessの設定値

Cloudflare Zero Trustのアプリケーション `homelab-apps` 1つに、3つのホスト名をまとめる。

| 項目 | 値 |
| --- | --- |
| 種類 | Self-hosted |
| ホスト名 | 上の3つ。パスは空 |
| ポリシー | `Allow` を1つだけ。Includeは `Emails` にオーナーのメールアドレス。`Bypass` は作らない |
| ログイン方法 | One-time PINだけ |
| セッションの期間 | アプリケーションとグローバルの両方を1週間 |
| Cookie | `HttpOnly` をオン。`SameSite` は既定のまま |

アプリケーションを作り直すとAUDが変わる。`config.yaml` の `audTag` も直す。

端末を手放すときは、その端末で https://curio.kuroweb.net/cdn-cgi/access/logout を開く。

画面を開いたまま期限が切れると、curioには「サーバーに接続できません」と出る。再読み込みするとログインに進む。

## 切り戻し

CloudflareのDNSで、該当するホスト名のCNAMEを消す。ワイルドカードのAレコードが効き、5分ほどで内部からの直接の経路に戻る。外部からは使えなくなる。

| 症状 | 戻す範囲 |
| --- | --- |
| curioだけおかしい | `curio` のCNAME |
| price-monitoringにログインできない | `price-monitoring` と `auth-provider` のCNAMEを両方 |
| Accessを誤って開けた疑いがある | `config.yaml` から3つの `hostname` の規則を消してpushする |

- Accessのアプリケーションは、CNAMEより先に消さない
- `hostAliases` と、`*.price-monitoring`、`*.auth-provider` のAレコードは残してよい

## 障害時に直接つなぐ

Cloudflareか自宅の回線が止まると、自宅LANからも3つの名前では開けない。自宅LANかTailscaleにつながる端末の `hosts` に次を書くと、Cloudflareを通らずに開ける。復旧したら消す。

```text
10.15.100.220 curio.kuroweb.net price-monitoring.kuroweb.net auth-provider.kuroweb.net
```

## ホスト名を足すとき

次の順に変える。CNAMEを先に作ると、Accessなしで公開される時間ができる。

1. Accessのアプリケーション `homelab-apps` にホスト名を足す
2. [config.yaml](../manifests/cloudflared/config.yaml) の `ingress` に、`http_status:404` より前に規則を足す
3. クラスタ内のPodがそのホスト名を呼ぶなら、呼ぶ側のDeploymentに `hostAliases` を足す
4. その下の階層の名前（`integration.price-monitoring` など）を使っているなら、`*.<ホスト名>` のAレコードを `10.15.100.220`（DNS only）で足す
5. CloudflareのDNSに、`<トンネルのUUID>.cfargotunnel.com` へのCNAMEをプロキシありで足す

足せるのは `kuroweb.net` の1階層下の名前だけ。それより深い名前は、Cloudflareの無料の証明書が対応しない。
