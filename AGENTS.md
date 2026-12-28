# AGENTS.md

自宅k8sのマニフェストを管理する。Argo CDがmasterを読み、クラスタへ反映する。Secretの扱いは [README.md](README.md#secrets) に従う。

## 守ること

- マニフェストを変える前に、対応する `docs/` の文書の「設定を変えるときの注意」を読む。どの文書かは [README.md の Setup](README.md#setup) にある
- 構成、仕様、手順の文書は [infraリポジトリ](https://github.com/kuroweb/infra) にある。構成を変えたら、infraの文書も直す
- `manifests/applications` の変更は、マージしただけでは反映されない。このディレクトリを指すApplicationがないため、master-1で `kubectl apply -f manifests/applications/<名前>.yaml` を実行する
- LoadBalancerのIPを足したら、[README.md のIPの表](README.md#ip-allocation-metallb) も直す
