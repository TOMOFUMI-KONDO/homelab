# kustomize

Kustomize manifests deployed via ArgoCD to two clusters: the bare-metal homelab and AWS EKS.

## Layout

```text
kustomize/
├── base/<component>/<dir>/          # Manifests shared by every cluster
└── overlays/
    ├── homelab/<component>/<dir>/   # Homelab-only components and patches
    └── eks/<component>/<dir>/       # EKS-only components and patches
```

### Component Layout

Most components split into directories, and each directory is registered as its own Application:

```text
<component>/
├── core/     # Upstream installation resources (CRDs, operators, remote manifests)
├── config/   # Post-install configuration (CRs, policies, HTTPRoutes)
└── scrape/   # VictoriaMetrics scrape configuration (VMServiceScrape, VMPodScrape)
```

Upstream software is installed in one of two ways:

- Kustomize: `core/` references upstream manifests by remote URL with a pinned version, plus local patches
- Helm: the Application itself sets `chart` and `targetRevision`, with values inlined in `helm.values`. The component has no `core/` directory, so check the Application YAML before looking for one

No kustomization uses `helmCharts`.

## ArgoCD Application Registry

Each cluster runs its own ArgoCD and syncs its own registry:

- `base/argocd/applications/`: Applications shared by both clusters. Their paths point at `base/`
- `overlays/<cluster>/argocd/applications/`: takes the base registry as a resource, adds the cluster-only Applications and patches `spec.source.path` of every Application that has an overlay

The `argocd-applications` Application syncs the registry of its own cluster. Adding a component means creating its kustomize directory plus an Application YAML and adding it to the right registry's `kustomization.yaml`. Keep Application names identical across clusters.

Every Application points at `targetRevision: main` of this repository. A change reaches the clusters only after the merge to `main`.

Each Application uses ServerSideApply with auto-prune and self-heal. The exception is `argocd-applications` itself, which has no `automated` sync policy. Observability components belong to the `observability` AppProject, the rest to `default`.

## Secrets

Some components require manual setup before the ArgoCD Application is synced, e.g. secrets containing sensitive values. These Secrets are created by hand with `kubectl` in every cluster and are not in this repository.

| Component | Document |
| ----------- | ---------- |
| cert-manager | [base/cert-manager/README.md](base/cert-manager/README.md) |
| victoria-metrics | [base/victoria-metrics/README.md](base/victoria-metrics/README.md) |
| grafana | [base/grafana/README.md](base/grafana/README.md) |
| kagent | [base/kagent/README.md](base/kagent/README.md) |
