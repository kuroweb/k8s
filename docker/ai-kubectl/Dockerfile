FROM registry.k8s.io/kubectl:v1.35.12 AS kubectl

FROM alpine:3.25
COPY --from=kubectl /bin/kubectl /usr/local/bin/kubectl
# named volume は初回作成時にこのディレクトリの所有者を引き継ぐため、非 root で書けるようにしておく
RUN install -d -o 65532 -g 65532 -m 700 /kubeconfig
ENV KUBECONFIG=/kubeconfig/config
USER 65532:65532
CMD ["sleep", "infinity"]
