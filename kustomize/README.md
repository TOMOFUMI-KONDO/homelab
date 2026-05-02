# kustomize

Kustomize manifests deployed via ArgoCD.

## Secrets

Some components require Kubernetes Secrets that must be created manually before the ArgoCD Application is synced, because they contain sensitive values that cannot be committed to git.

| Component | Document |
|-----------|----------|
| victoria-metrics | [README.md](victoria-metrics/README.md) |
