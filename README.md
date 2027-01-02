# k8s

自宅k8sサーバのマニフェスト管理用リポジトリ

- [Setup](#setup)
- [IP allocation (MetalLB)](#ip-allocation-metallb)
- [Secrets](#secrets)

## Setup

構成と手順は、infraリポジトリの [構築手順](https://github.com/kuroweb/infra/blob/master/docs/setup/index.md) と [運用手順](https://github.com/kuroweb/infra/blob/master/docs/operations/index.md) にある。

マニフェストの設定を変えるときの注意は、次の文書にある。

- `manifests/ai-db-viewer`: [AIによる本番DBの参照](docs/ai-db-viewer.md)
- `manifests/ai-k8s-viewer`: [AIによるproductionの参照](docs/ai-k8s-viewer.md)
- `manifests/ai-pr-reviewer`: [AIによるPRのレビュー](docs/ai-pr-reviewer.md)
- `manifests/cloudflared`、ingress-nginxのIPとService名: [外部からの利用](docs/cloudflared.md)
- `manifests/curio`: [curioの運用](docs/curio.md)
- `manifests/longhorn-system`、Longhornの版、本番DBのイメージとPVC: [本番DBのバックアップ](docs/db-backup.md)
- `manifests/ai-logs-viewer`、Fluent Bit、VictoriaLogs: [ログ収集とAIによる調査](docs/logging.md)
- `manifests/price-monitoring`: [price-monitoringの運用](docs/price-monitoring.md)

## IP allocation (MetalLB)

- プール: `10.15.100.200-10.15.100.250` (evpnNt01), `10.15.200.200-10.15.200.250` (evpnNt02)
- 本表は実機の LoadBalancer Service の割当（2026-10-18 時点）。新規 Service で LoadBalancer を張る場合は未使用 IP を選ぶこと。
- 確認コマンド: `kubectl get svc -A | grep LoadBalancer`

| IP | Namespace | Service / 用途 |
| -- | -- | -- |
| 10.15.100.201 | longhorn-system | Longhorn UI（longhorn-frontend） |
| 10.15.100.205 | price-monitoring-integration | backend-batch-1-service |
| 10.15.100.206 | price-monitoring-integration | backend-batch-2-service |
| 10.15.100.207 | portainer | Portainer |
| 10.15.100.208 | argocd | Argo CD（argocd-server） |
| 10.15.100.209 | price-monitoring-production | backend-batch-1-service |
| 10.15.100.210 | price-monitoring-production | backend-service |
| 10.15.100.212 | price-monitoring-production | backend-db-service |
| 10.15.100.213 | price-monitoring-production | backend-redis-service |
| 10.15.100.214 | price-monitoring-production | backend-batch-2-service |
| 10.15.100.215 | price-monitoring-production | backend-playwright-service |
| 10.15.100.216 | price-monitoring-production | backend-batch-3-service |
| 10.15.100.217 | price-monitoring-production | frontend-service |
| 10.15.100.220 | ingress-nginx | Ingress Controller（本番・integration 共通） |
| 10.15.100.222 | price-monitoring-integration | backend-db-service |
| 10.15.100.223 | price-monitoring-integration | backend-redis-service |
| 10.15.100.225 | price-monitoring-integration | backend-playwright-service |
| 10.15.100.227 | price-monitoring-integration | frontend-service |
| 10.15.100.228 | price-monitoring-integration | backend-service |
| 10.15.100.230 | price-monitoring-production | auth-provider-service |
| 10.15.100.231 | price-monitoring-production | auth-provider-db-service |
| 10.15.100.234 | price-monitoring-integration | auth-provider-service |
| 10.15.100.235 | price-monitoring-integration | auth-provider-db-service |
| 10.15.100.236 | price-monitoring-integration | auth-provider-redis-service |
| 10.15.200.200 | price-monitoring-integration | backend-batch-3-service |
| 10.15.200.201 | price-monitoring-production | auth-provider-redis-service |

## Secrets

- プライベートリポジトリで管理する方針のため、本リポジトリには追加しないこと
