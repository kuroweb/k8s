#!/bin/sh
set -eu

ns=price-monitoring-production
server=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
ca=$(kubectl config view --minify --raw --flatten -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
token=$(kubectl -n "$ns" create token ai-kubectl --duration=8h)

cat <<EOF
apiVersion: v1
kind: Config
clusters:
  - name: k8s
    cluster:
      server: $server
      certificate-authority-data: $ca
users:
  - name: ai-kubectl
    user:
      token: $token
contexts:
  - name: ai-kubectl
    context:
      cluster: k8s
      namespace: $ns
      user: ai-kubectl
current-context: ai-kubectl
EOF
