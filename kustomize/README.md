# kustomize

Kustomize manifests deployed via ArgoCD.

## ArgoCD Application Registry

All Application manifests live in `argocd/applications/` and are aggregated via its `kustomization.yaml`. The `argocd-applications` Application syncs this directory. Adding a component means creating its kustomize directory plus an Application YAML and adding it to this kustomization.

Every Application points at `targetRevision: main` of this repository. A change reaches the cluster only after the merge to `main`.

Each Application uses ServerSideApply with auto-prune and self-heal. The exception is `argocd-applications` itself, which has no `automated` sync policy. Observability components belong to the `observability` AppProject, the rest to `default`.

## Component Layout

Most components split into directories, and each directory is registered as its own Application:

```text
<component>/
├── core/     # Upstream installation resources (CRDs, operators, remote manifests)
├── config/   # Post-install configuration (CRs, policies, HTTPRoutes)
└── scrape/   # VictoriaMetrics scrape configuration (VMServiceScrape, VMPodScrape)
```

A component only carries the directories it needs. Exceptions to this layout:

- `victoria-metrics` adds `alert/` and `rules/`
- `grafana` and `os-image-repo` are flat, with a single `kustomization.yaml` at the component root
- `kubevirt/examples` is not registered as an Application

Upstream software is installed in one of two ways:

- Kustomize: `core/` references upstream manifests by remote URL with a pinned version, plus local patches
- Helm: the Application itself sets `chart` and `targetRevision`, with values inlined in `helm.values`. The component has no `core/` directory, so check the Application YAML before looking for one. envoy-gateway, kagent, node-exporter, otel-collector and tempo use this

No kustomization uses `helmCharts`.

## Secrets

Some components require manual setup before the ArgoCD Application is synced, e.g. secrets containing sensitive values. These Secrets are created by hand with `kubectl` and are not in this repository.

| Component | Document |
| ----------- | ---------- |
| victoria-metrics | [victoria-metrics/README.md](victoria-metrics/README.md) |
| grafana | [grafana/README.md](grafana/README.md) |
| kagent | [kagent/README.md](kagent/README.md) |
