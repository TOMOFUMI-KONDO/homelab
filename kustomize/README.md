# kustomize

Kustomize manifests deployed via ArgoCD.

## Secrets

Some components require manual setup before the ArgoCD Application is synced, e.g. secrets containing sensitive values.

| Component | Document |
|-----------|----------|
| victoria-metrics | [victoria-metrics/README.md](victoria-metrics/README.md) |
| grafana | [grafana/README.md](grafana/README.md) |
| kagent | [kagent/README.md](kagent/README.md) |
