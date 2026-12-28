# 外部からの利用（Cloudflare Tunnel と Access）

curioとprice-monitoring（auth-providerを含む）を、オーナーだけがTailscaleなしで外部から使えるようにする。クラスタ内の `cloudflared` がCloudflareへ外向きに接続し、Cloudflare Accessを通った要求だけをingress-nginxへ渡す。マニフェストは [manifests/cloudflared](../manifests/cloudflared) にある。

- [手順書](#手順書)
- [設定を変えるときの注意](#設定を変えるときの注意)

## 手順書

構成の説明と手順はinfraリポジトリに置く。

| すること | 手順書 |
| --- | --- |
| 構成の確認 | [Cloudflare Tunnel 構築の概要](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md#概要) |
| 構築、Accessの設定値の確認 | [Cloudflare Tunnel 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md) |
| 切り戻し、障害時の直接接続、入口を閉じる | [Cloudflare Tunnel の障害対応](https://github.com/kuroweb/infra/blob/master/docs/operations/cloudflare-tunnel-recovery.md) |
| ホスト名を足す | [Cloudflare Tunnel へのホスト名の追加](https://github.com/kuroweb/infra/blob/master/docs/operations/cloudflare-tunnel-add-hostname.md) |

## 設定を変えるときの注意

- [config.yaml](../manifests/cloudflared/config.yaml) の `originRequest.access`（AccessのJWTの検証）を外さない。curioと、price-monitoringのAPIと `/sidekiq` にはアプリ側の認証がなく、Accessが唯一の認証になる。JWTの検証があるため、Accessの設定が外れても素通しにはならない
- `config.yaml` の `originRequest.matchSNItoHost` を消さない。ingress-nginxへはHTTPSで接続し、`matchSNItoHost` で要求のHostをSNIにして、IngressのLet's Encryptの証明書を検証する
- ingress-nginxのIPを変えるときは、次も直す
  - [backend.yaml](../manifests/price-monitoring/overlays/production/patches/backend.yaml) の `hostAliases`。`backend` はログインなどのときに、Podの中から `https://auth-provider.kuroweb.net` を呼ぶ。公開DNSのとおりCloudflareへ送るとAccessに止められるため、ingress-nginxのIPへ直接送っている
  - CloudflareのAレコード（[Cloudflare Tunnel 構築の補足](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md#補足)）
  - IPを書いているinfraの手順書。[Cloudflare Tunnel 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md)、[Cloudflare Tunnel の障害対応](https://github.com/kuroweb/infra/blob/master/docs/operations/cloudflare-tunnel-recovery.md)、[Cloudflare Tunnel へのホスト名の追加](https://github.com/kuroweb/infra/blob/master/docs/operations/cloudflare-tunnel-add-hostname.md)、[アプリケーション導入](https://github.com/kuroweb/infra/blob/master/docs/setup/applications.md#2-ingress-nginx-を導入する)
- ingress-nginxのService名かnamespaceを変えるときは、`config.yaml` の `service`（cloudflaredが要求を送る先）も直す
- Accessのアプリケーション `homelab-apps` を作り直すとAUDが変わる。cloudflaredは `audTag` 向けのJWTがない要求を拒否するため、`config.yaml` の `audTag` を直すまで、すべての要求が拒否される
