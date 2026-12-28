# 外部からの利用（Cloudflare Tunnel と Access）

curioとprice-monitoring（auth-providerを含む）を、オーナーだけがTailscaleなしで外部から使うための `cloudflared`（[manifests/cloudflared](../manifests/cloudflared)）の文書。構成と手順は、infraリポジトリの [Cloudflare Tunnel 構築](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md) にある。

## 設定を変えるときの注意

- [config.yaml](../manifests/cloudflared/config.yaml) の `originRequest.access`（AccessのJWTの検証）を外さない。curioと、price-monitoringのAPIと `/sidekiq` にはアプリ側の認証がなく、Accessが唯一の認証になる。JWTの検証があるため、Accessの設定が外れても素通しにはならない
- `config.yaml` の `originRequest.matchSNItoHost` を消さない。ingress-nginxへはHTTPSで接続し、`matchSNItoHost` で要求のHostをSNIにして、IngressのLet's Encryptの証明書を検証する
- ingress-nginxのIPを変えるときは、次も直す
  - [backend.yaml](../manifests/price-monitoring/overlays/production/patches/backend.yaml) の `hostAliases`。`backend` はログインなどのときに、Podの中から `https://auth-provider.kuroweb.net` を呼ぶ。公開DNSのとおりCloudflareへ送るとAccessに止められるため、ingress-nginxのIPへ直接送っている
  - CloudflareのAレコードと、IPを書いているinfraの手順書（[Cloudflare Tunnel 構築の補足](https://github.com/kuroweb/infra/blob/master/docs/setup/cloudflare-tunnel.md#補足)）
- ingress-nginxのService名かnamespaceを変えるときは、`config.yaml` の `service`（cloudflaredが要求を送る先）も直す
