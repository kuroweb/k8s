# 外部からの利用（Cloudflare Tunnel と Access）

curioとprice-monitoring（auth-providerを含む）を、オーナーだけがTailscaleなしで外部から使えるようにする。クラスタ内の `cloudflared` がCloudflareへ外向きに接続し、Cloudflare Accessを通った要求だけをingress-nginxへ渡す。マニフェストは [manifests/cloudflared](../manifests/cloudflared) にある。

- [手順書](#手順書)
- [構成](#構成)
- [設定を変えるときの注意](#設定を変えるときの注意)

## 手順書

手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| 構築、Accessの設定値の確認 | [Cloudflare Tunnel 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md) |
| 切り戻し、障害時の直接接続、入口を閉じる | [Cloudflare Tunnel の障害対応](https://github.com/kuroweb/infra/blob/master/docs/operations/cloudflare-tunnel-recovery.md) |
| ホスト名を足す | [Cloudflare Tunnel へのホスト名の追加](https://github.com/kuroweb/infra/blob/master/docs/operations/cloudflare-tunnel-add-hostname.md) |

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
| トンネルと転送先 | [config.yaml](../manifests/cloudflared/config.yaml)。トンネル `homelab` に届いた要求のうち、`curio`、`price-monitoring`、`auth-provider` の `.kuroweb.net` だけをingress-nginxへ送り、ほかは404を返す |
| ingress-nginxへの接続 | HTTPS。`matchSNItoHost` で要求のHostをSNIにし、IngressのLet's Encryptの証明書を検証する |
| JWTの検証 | `originRequest.access`。Accessのチーム `kuroweb` が、アプリケーション `homelab-apps`（`audTag`）向けに出したJWTがない要求を拒否する |
| 認証情報 | `cloudflared-secret` の `credentials.json`。k8s-secretリポジトリに置き、Application `cloudflared-secret` で反映する |
| backendからauth-providerへの通信 | [backend.yaml](../manifests/price-monitoring/overlays/production/patches/backend.yaml) の `hostAliases` で `10.15.100.220` へ直接送る |

curioと、price-monitoringのAPIと `/sidekiq` にはアプリ側の認証がなく、Accessが唯一の認証になる。JWTの検証があるため、Accessの設定が外れても素通しにはならない。

内部ネットワークの端末は、ingress-nginx（10.15.100.220）や、price-monitoringとauth-providerのLoadBalancerのIPへ直接つなぐと、Accessを通らない。

`backend` はログインなどのときに、Podの中から `https://auth-provider.kuroweb.net` を呼ぶ。公開DNSのとおりCloudflareへ送るとAccessに止められるため、`hostAliases` が要る。

## 設定を変えるときの注意

- ingress-nginxのIPを変えるときは、`backend.yaml` の `hostAliases` も直す
- ingress-nginxのService名かnamespaceを変えるときは、`config.yaml` の `service` も直す
- Accessのアプリケーションを作り直すとAUDが変わる。`config.yaml` の `audTag` を直すまで、すべての要求が拒否される
